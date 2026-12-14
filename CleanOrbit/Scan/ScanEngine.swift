import Foundation
import Photos
import Vision

struct ScanReport: Sendable {
    var date = Date()
    var items: [String: MediaItem] = [:]
    var results: [CleanCategory: CategoryResult] = [:]
    var libraryBytes: Int64 = 0
    var photoCount = 0
    var videoCount = 0
    var skippedCloudOnly = 0

    /// Everything we suggest removing, counted once even if an item is in two categories.
    var reclaimableBytes: Int64 {
        var seen = Set<String>()
        var total: Int64 = 0
        for r in results.values where r.category != .livePhotos {
            for id in r.suggested where seen.insert(id).inserted { total += items[id]?.totalBytes ?? 0 }
        }
        // Live Photos save space by dropping their short video, not by removing the photo.
        for id in result(.livePhotos).itemIDs where !seen.contains(id) { total += items[id]?.pairedVideoBytes ?? 0 }
        return total
    }

    func result(_ c: CleanCategory) -> CategoryResult {
        results[c] ?? CategoryResult(category: c, groups: [], itemIDs: [], bytes: 0)
    }
}

/// Finds clean-up candidates. Everything runs on the device; nothing is uploaded.
final class ScanEngine: @unchecked Sendable {
    struct Tuning {
        var analysisSide: CGFloat = 384
        var similarGap: TimeInterval = 60
        var similarThreshold: Float = 0.55
        var maxWindow = 40
        var blurSharpness: Double = 45
        var largeVideoBytes: Int64 = 50_000_000
        var forwardScore: Double = 0.6
    }

    typealias Progress = @Sendable (_ fraction: Double, _ stage: String, _ foundBytes: Int64) -> Void

    let tuning: Tuning
    let cache: AnalysisCache

    init(tuning: Tuning = Tuning(), cache: AnalysisCache = AnalysisCache()) {
        self.tuning = tuning
        self.cache = cache
    }

    func run(matcher: FaceMatcher, progress: @escaping Progress) async -> ScanReport {
        var report = ScanReport()
        progress(0.01, String(localized: "Reading your library…"), 0)
        let all = PhotoLibrary.fetchAllItems { p in progress(0.01 + p * 0.09, String(localized: "Reading your library…"), 0) }
        for item in all { report.items[item.id] = item }
        report.photoCount = all.filter { !$0.isVideo }.count
        report.videoCount = all.count - report.photoCount
        report.libraryBytes = all.reduce(0) { $0 + $1.totalBytes }

        // 1. Categories that need only metadata.
        let screenshots = all.filter { $0.isScreenshot && !$0.isFavorite }
        report.results[.screenshots] = flat(.screenshots, screenshots.map(\.id), report)

        let recordings = all.filter { $0.isScreenRecording && !$0.isFavorite }
        report.results[.screenRecordings] = flat(.screenRecordings, recordings.map(\.id), report)

        let bigVideos = all.filter { $0.isVideo && !$0.isScreenRecording && $0.bytes >= tuning.largeVideoBytes }
            .sorted { $0.bytes > $1.bytes }
        report.results[.largeVideos] = flat(.largeVideos, bigVideos.map(\.id), report)

        let live = all.filter { $0.isLivePhoto && $0.pairedVideoBytes > 0 }.sorted { $0.pairedVideoBytes > $1.pairedVideoBytes }
        report.results[.livePhotos] = CategoryResult(category: .livePhotos, groups: [], itemIDs: live.map(\.id),
                                                     bytes: live.reduce(0) { $0 + $1.pairedVideoBytes })
        let forwardVideos = all.filter {
            $0.isVideo && !$0.isScreenRecording && !$0.isFavorite &&
            Grouping.isForwardedVideo(filename: $0.originalFilename, hasLocation: $0.hasLocation,
                                      maxSide: max($0.pixelWidth, $0.pixelHeight), duration: $0.duration, bytes: $0.bytes)
        }.map(\.id)
        var found = report.reclaimableBytes

        // 2. Measure every photo (cached between scans).
        let photos = all.filter { !$0.isVideo }
        let assetsByID = Self.assets(for: photos.map(\.id))
        var measured = 0
        let total = max(1, photos.count)
        await forEachConcurrently(photos, width: 4) { item in
            let existing = self.cache[item.cacheKey]
            if var entry = existing, item.isScreenshot, entry.expiry == nil, let asset = assetsByID[item.id] {
                entry.expiry = await self.expiryCheck(item, asset)
                self.cache[item.cacheKey] = entry
                return
            }
            guard existing == nil, let asset = assetsByID[item.id] else { return }
            guard let image = await PhotoLibrary.analysisImage(for: asset, side: self.tuning.analysisSide),
                  let gray = GrayImage(image, maxSide: Int(self.tuning.analysisSide)),
                  let hash = ImageMetrics.dHash(image) else { return }
            var entry = AnalysisCache.Entry(hash: hash, sharpness: ImageMetrics.sharpness(gray: gray),
                                            brightness: ImageMetrics.brightness(gray: gray), textCoverage: nil)
            if self.mightBeForward(item) { entry.textCoverage = ImageMetrics.textCoverage(image) }
            if item.isScreenshot { entry.expiry = await self.expiryCheck(item, asset) }
            self.cache[item.cacheKey] = entry
        } onEach: {
            measured += 1
            if measured % 40 == 0 {
                progress(0.10 + 0.55 * Double(measured) / Double(total), String(localized: "Looking at your photos…"), found)
            }
        }
        report.skippedCloudOnly = photos.filter { cache[$0.cacheKey] == nil }.count

        // 3. Duplicates.
        let hashed = photos.compactMap { p -> (id: String, hash: UInt64, aspect: Double)? in
            guard let e = cache[p.cacheKey] else { return nil }
            return (p.id, e.hash, p.aspect)
        }
        var duplicateGroups: [MediaGroup] = []
        for ids in Grouping.duplicateGroups(hashed, maxDistance: 1) {
            duplicateGroups.append(group(ids, report: report))
        }
        let inDuplicates = Set(duplicateGroups.flatMap(\.removable))
        report.results[.duplicates] = grouped(.duplicates, duplicateGroups, report)
        found = report.reclaimableBytes

        // 4. Bursts.
        var burstGroups: [MediaGroup] = []
        let bursts = Dictionary(grouping: photos.filter { $0.burstIdentifier != nil }, by: { $0.burstIdentifier! })
        for (_, members) in bursts where members.count > 1 {
            burstGroups.append(group(members.map(\.id), report: report))
        }

        // 5. Similar shots: photos taken close together that look alike.
        progress(0.66, String(localized: "Finding similar shots…"), found)
        let candidates = photos
            .filter { !$0.isScreenshot && $0.burstIdentifier == nil && !inDuplicates.contains($0.id) && cache[$0.cacheKey] != nil }
            .sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
        let windows = Grouping.timeWindows(candidates, date: { $0.creationDate }, gap: tuning.similarGap)
        var similarGroups: [MediaGroup] = []
        for (i, window) in windows.enumerated() {
            for chunk in stride(from: 0, to: window.count, by: tuning.maxWindow).map({ Array(window[$0..<min($0 + tuning.maxWindow, window.count)]) }) {
                var prints: [VNFeaturePrintObservation?] = []
                var faces: [String: Double] = [:]
                for item in chunk {
                    if let a = assetsByID[item.id], let img = await PhotoLibrary.analysisImage(for: a, side: 299) {
                        prints.append(ImageMetrics.featurePrint(img))
                        if let q = ImageMetrics.faceQuality(img) { faces[item.id] = q }
                    } else { prints.append(nil) }
                }
                let clusters = Grouping.clusters(count: chunk.count, threshold: tuning.similarThreshold) { a, b in
                    guard let pa = prints[a], let pb = prints[b] else { return nil }
                    return ImageMetrics.distance(pa, pb)
                }
                for c in clusters {
                    let g = group(c.map { chunk[$0].id }, report: report, faces: faces)
                    similarGroups.append(g)
                    found += g.removable.reduce(0) { $0 + (report.items[$1]?.totalBytes ?? 0) }
                }
            }
            if i % 10 == 0 { progress(0.66 + 0.20 * Double(i) / Double(max(1, windows.count)), String(localized: "Finding similar shots…"), found) }
        }

        // 6. Blurry and forwards.
        let inGroups = Set(similarGroups.flatMap(\.itemIDs) + burstGroups.flatMap(\.itemIDs)).union(inDuplicates)
        var blurry: [String] = []
        var forwards: [String] = forwardVideos
        var expired: [String] = []
        for p in photos where p.isScreenshot && !p.isFavorite {
            if let kind = cache[p.cacheKey]?.expiry, !kind.isEmpty { expired.append(p.id) }
        }
        for p in photos where !p.isFavorite && !p.isScreenshot {
            guard let e = cache[p.cacheKey] else { continue }
            if !inGroups.contains(p.id), e.sharpness < tuning.blurSharpness, e.brightness > 25, e.brightness < 235 {
                blurry.append(p.id)
            }
            let score = Grouping.forwardScore(filename: p.originalFilename, hasLocation: p.hasLocation,
                                              isScreenshot: p.isScreenshot, maxSide: max(p.pixelWidth, p.pixelHeight),
                                              textCoverage: e.textCoverage ?? 0,
                                              isSquare: p.pixelWidth == p.pixelHeight)
            if score >= tuning.forwardScore { forwards.append(p.id) }
        }

        // 7. Protect People: drop suggestions that show a protected face.
        if !matcher.isEmpty {
            progress(0.88, String(localized: "Checking protected people…"), found)
            let toCheck = Set(similarGroups.flatMap(\.removable) + burstGroups.flatMap(\.removable) + blurry)
            var protected = Set<String>()
            for id in toCheck {
                guard let a = assetsByID[id], let img = await PhotoLibrary.analysisImage(for: a, side: 640) else { continue }
                if matcher.showsProtectedPerson(in: img) { protected.insert(id) }
            }
            blurry.removeAll { protected.contains($0) }
            similarGroups = similarGroups.compactMap { prune($0, removing: protected) }
            burstGroups = burstGroups.compactMap { prune($0, removing: protected) }
        }

        report.results[.similar] = grouped(.similar, similarGroups, report)
        report.results[.bursts] = grouped(.bursts, burstGroups, report)
        report.results[.blurry] = flat(.blurry, blurry, report)
        report.results[.forwards] = flat(.forwards, forwards, report)
        report.results[.expiredScreenshots] = flat(.expiredScreenshots, expired, report)
        // Expired screenshots are a subset of screenshots: keep them out of the plain list to avoid double counting.
        let expiredSet = Set(expired)
        report.results[.screenshots] = flat(.screenshots, screenshots.map(\.id).filter { !expiredSet.contains($0) }, report)

        cache.save(keeping: Set(photos.map(\.cacheKey)))
        progress(1, String(localized: "Done"), report.reclaimableBytes)
        report.date = Date()
        return report
    }

    // MARK: Helpers

    /// Reads a screenshot's text and checks whether it is for something already over ("" = not expired).
    private func expiryCheck(_ item: MediaItem, _ asset: PHAsset) async -> String {
        guard let img = await PhotoLibrary.analysisImage(for: asset, side: 900) else { return "" }
        let text = ImageMetrics.recognizedText(img)
        return Grouping.expiry(text: text, captured: item.creationDate ?? Date())?.rawValue ?? ""
    }

    private func mightBeForward(_ item: MediaItem) -> Bool {
        if item.isScreenshot || item.isLivePhoto || item.isVideo { return false }
        let name = item.originalFilename.uppercased()
        if name.contains("-WA") || name.hasPrefix("WHATSAPP") { return true }
        return !item.hasLocation
    }

    private func flat(_ c: CleanCategory, _ ids: [String], _ r: ScanReport) -> CategoryResult {
        CategoryResult(category: c, groups: [], itemIDs: ids, bytes: ids.reduce(0) { $0 + (r.items[$1]?.totalBytes ?? 0) })
    }

    private func grouped(_ c: CleanCategory, _ groups: [MediaGroup], _ r: ScanReport) -> CategoryResult {
        let sorted = groups.sorted { a, b in
            (r.items[a.keep]?.creationDate ?? .distantPast) > (r.items[b.keep]?.creationDate ?? .distantPast)
        }
        let bytes = sorted.flatMap(\.removable).reduce(0) { $0 + (r.items[$1]?.totalBytes ?? 0) }
        return CategoryResult(category: c, groups: sorted, itemIDs: [], bytes: bytes)
    }

    private func group(_ ids: [String], report: ScanReport, faces: [String: Double] = [:]) -> MediaGroup {
        let members = ids.compactMap { report.items[$0] }
        let scores = members.map { m -> Double in
            let e = cache[m.cacheKey]
            return Grouping.bestShotScore(sharpness: e?.sharpness ?? 0, brightness: e?.brightness ?? 128, faceQuality: faces[m.id])
        }
        let best = Grouping.bestIndex(scores: scores, favorites: members.map(\.isFavorite), bytes: members.map(\.bytes))
        return MediaGroup(id: ids.sorted().joined(separator: ","), itemIDs: members.map(\.id), keep: members[best].id)
    }

    private func prune(_ g: MediaGroup, removing protected: Set<String>) -> MediaGroup? {
        var g = g
        g.itemIDs.removeAll { $0 != g.keep && protected.contains($0) }
        return g.itemIDs.count > 1 ? g : nil
    }

    private static func assets(for ids: [String]) -> [String: PHAsset] {
        var out: [String: PHAsset] = [:]
        for a in PhotoLibrary.assets(for: ids) { out[a.localIdentifier] = a }
        return out
    }

    /// Runs `work` for each element with at most `width` running at once; `onEach` runs serially.
    private func forEachConcurrently<T: Sendable>(_ items: [T], width: Int,
                                                  _ work: @escaping @Sendable (T) async -> Void,
                                                  onEach: () -> Void) async {
        await withTaskGroup(of: Void.self) { group in
            var iterator = items.makeIterator()
            for _ in 0..<width {
                guard let next = iterator.next() else { break }
                group.addTask { await work(next) }
            }
            while await group.next() != nil {
                onEach()
                if let next = iterator.next() { group.addTask { await work(next) } }
            }
        }
    }
}
