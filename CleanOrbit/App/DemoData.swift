import Foundation

/// Sample results used only by UI tests and App Store screenshots (launch argument -uitest).
enum DemoData {
    static func isDemoID(_ id: String) -> Bool { id.hasPrefix("demo-") }

    static func report() -> ScanReport {
        var r = ScanReport()
        var n = 0
        func make(_ count: Int, bytes: Int64, video: Bool = false, screenshot: Bool = false, live: Bool = false) -> [String] {
            (0..<count).map { _ in
                n += 1
                let id = "demo-\(n)"
                r.items[id] = MediaItem(id: id, creationDate: Date().addingTimeInterval(-Double(n) * 3600), modificationDate: nil,
                                        isVideo: video, isScreenshot: screenshot, isScreenRecording: false, isLivePhoto: live,
                                        isFavorite: false, burstIdentifier: nil, pixelWidth: 3024, pixelHeight: 4032,
                                        duration: video ? 95 : 0, hasLocation: true, originalFilename: "IMG_\(n).HEIC",
                                        bytes: bytes, pairedVideoBytes: live ? 2_400_000 : 0)
                return id
            }
        }
        func groups(_ count: Int, size: Int) -> [MediaGroup] {
            (0..<count).map { _ in
                let ids = make(size, bytes: 3_100_000)
                return MediaGroup(id: ids.joined(separator: ","), itemIDs: ids, keep: ids[0])
            }
        }
        let dup = groups(18, size: 2), sim = groups(42, size: 4), burst = groups(6, size: 5)
        let flatSets: [(CleanCategory, [String])] = [
            (.blurry, make(96, bytes: 2_600_000)),
            (.screenshots, make(1_240, bytes: 700_000, screenshot: true)),
            (.expiredScreenshots, make(86, bytes: 650_000, screenshot: true)),
            (.forwards, make(812, bytes: 180_000)),
            (.largeVideos, make(23, bytes: 410_000_000, video: true)),
            (.screenRecordings, make(14, bytes: 90_000_000, video: true)),
            (.livePhotos, make(640, bytes: 2_800_000, live: true)),
        ]
        for (c, gs) in [(CleanCategory.duplicates, dup), (.similar, sim), (.bursts, burst)] {
            r.results[c] = CategoryResult(category: c, groups: gs, itemIDs: [],
                                          bytes: gs.flatMap(\.removable).reduce(0) { $0 + (r.items[$1]?.totalBytes ?? 0) })
        }
        for (c, ids) in flatSets {
            let bytes = c == .livePhotos ? ids.reduce(0) { $0 + (r.items[$1]?.pairedVideoBytes ?? 0) }
                                         : ids.reduce(0) { $0 + (r.items[$1]?.totalBytes ?? 0) }
            r.results[c] = CategoryResult(category: c, groups: [], itemIDs: ids, bytes: bytes)
        }
        r.photoCount = r.items.values.filter { !$0.isVideo }.count
        r.videoCount = r.items.count - r.photoCount
        r.libraryBytes = r.items.values.reduce(0) { $0 + $1.totalBytes } + 38_000_000_000
        return r
    }
}
