import Foundation
import SwiftUI
import Photos
import WidgetKit

@MainActor
final class AppModel: ObservableObject {
    @Published var access: PHAuthorizationStatus = PhotoLibrary.status
    @Published var report: ScanReport?
    @Published var scanning = false
    @Published var scanProgress: Double = 0
    @Published var scanStage = ""
    @Published var scanFoundBytes: Int64 = 0
    @Published var homePath: [CleanCategory] = []
    @Published var lastFreedCount = 0
    @Published var message: String?
    @Published var showPaywall = false
    @Published var lastFreedBytes: Int64 = 0
    @Published var showFreedCard = false
    @Published var onboarded: Bool = UserDefaults.standard.bool(forKey: "onboarded") {
        didSet { UserDefaults.standard.set(onboarded, forKey: "onboarded") }
    }

    let bin = SafeBin()
    let purchases = Purchases()
    let people = ProtectedPeopleStore()
    var allowance = DailyAllowance()
    private let engine = ScanEngine()

    var isDemo: Bool { ProcessInfo.processInfo.arguments.contains("-uitest") }

    init() {
        MediaItem.screenPixels = UIScreen.main.nativeBounds.size
        if isDemo { onboarded = true; report = DemoData.report() }
    }

    /// Opens a category asked for by Siri / Shortcuts. Returns true when it navigated.
    @discardableResult
    func openPendingCategory() -> Bool {
        guard let raw = SharedStore.pendingCategory else { return false }
        SharedStore.pendingCategory = nil
        guard let c = CleanCategory(rawValue: raw) else { return false }
        homePath = [c]
        return true
    }

    // MARK: Access and scanning

    func requestAccess() async {
        access = await PhotoLibrary.requestAccess()
        if PhotoLibrary.hasAccess { await scan() }
    }

    func scanIfNeeded() async {
        guard !isDemo, PhotoLibrary.hasAccess, report == nil, !scanning else { return }
        await scan()
    }

    func scan() async {
        guard !isDemo, !scanning else { return }
        access = PhotoLibrary.status
        guard PhotoLibrary.hasAccess else { return }
        scanning = true
        scanProgress = 0
        scanStage = String(localized: "Starting…")
        scanFoundBytes = 0
        let matcher = people.matcher()
        let engine = self.engine
        let result = await Task.detached(priority: .userInitiated) {
            await engine.run(matcher: matcher) { fraction, stage, found in
                Task { @MainActor [weak self] in
                    self?.scanProgress = fraction
                    self?.scanStage = stage
                    self?.scanFoundBytes = found
                }
            }
        }.value
        report = result
        bin.prune(existing: Set(result.items.keys))
        SharedStore.reclaimableBytes = result.reclaimableBytes
        SharedStore.lastScanDate = result.date
        WidgetCenter.shared.reloadAllTimelines()
        scanning = false
    }

    // MARK: Bin

    func bytes(of ids: [String]) -> Int64 { ids.reduce(0) { $0 + (report?.items[$1]?.totalBytes ?? 0) } }

    func addToBin(_ ids: [String]) {
        bin.add(ids)
        Haptics.tap()
    }

    /// Deletes what is in the bin (iOS asks to confirm). Free plan: up to 50 a day.
    func emptyBin() async {
        var ids = bin.ids
        guard !ids.isEmpty else { return }
        if !purchases.isPro {
            let left = allowance.deletionsLeft
            if left == 0 { showPaywall = true; return }
            if ids.count > left { ids = Array(ids.prefix(left)) }
        }
        let freed = bytes(of: ids)
        do {
            if !isDemo { try await PhotoLibrary.delete(ids: ids) }
        } catch {
            if (error as NSError).code != PHPhotosError.Code.userCancelled.rawValue {
                message = error.localizedDescription
            }
            return
        }
        if !purchases.isPro { allowance.record("delete", count: ids.count) }
        bin.restore(ids)
        removeFromReport(Set(ids))
        recordFreed(freed, count: ids.count)
        if !purchases.isPro && !bin.ids.isEmpty {
            message = String(localized: "Free plan: 50 deletions a day. Go Pro for unlimited, or come back tomorrow.")
        }
    }

    func recordFreed(_ bytes: Int64, count: Int = 0) {
        guard bytes > 0 else { return }
        lastFreedBytes = bytes
        lastFreedCount = count
        SharedStore.totalFreedBytes += bytes
        showFreedCard = true
        WidgetCenter.shared.reloadAllTimelines()
        Haptics.success()
    }

    private func removeFromReport(_ gone: Set<String>) {
        guard var r = report else { return }
        for id in gone { r.items[id] = nil }
        for (c, var res) in r.results {
            res.itemIDs.removeAll { gone.contains($0) }
            res.groups = res.groups.compactMap { g in
                var g = g
                g.itemIDs.removeAll { gone.contains($0) }
                if gone.contains(g.keep) { g.keep = g.itemIDs.first ?? "" }
                return g.itemIDs.count > 1 ? g : nil
            }
            res.bytes = c.isGrouped
                ? res.groups.flatMap(\.removable).reduce(0) { $0 + (r.items[$1]?.totalBytes ?? 0) }
                : (c == .livePhotos ? res.itemIDs.reduce(0) { $0 + (r.items[$1]?.pairedVideoBytes ?? 0) }
                                    : res.itemIDs.reduce(0) { $0 + (r.items[$1]?.totalBytes ?? 0) })
            r.results[c] = res
        }
        report = r
        SharedStore.reclaimableBytes = r.reclaimableBytes
    }

    // MARK: Tools

    func canCompress() -> Bool {
        if purchases.isPro || allowance.compressionsLeft > 0 { return true }
        showPaywall = true
        return false
    }

    /// Compresses a video and puts the original in the bin.
    func compress(id: String, quality: MediaTools.VideoQuality) async -> Bool {
        guard canCompress() else { return false }
        do {
            let outcome = try await MediaTools.compressVideo(id: id, quality: quality)
            if !purchases.isPro { allowance.record("compress", count: 1) }
            bin.add([id])
            message = String(localized: "Saved a smaller copy. The original is in the Safe Bin — empty it to free \(ByteFormat.string(outcome.savedBytes)).")
            return true
        } catch {
            message = error.localizedDescription
            return false
        }
    }

    func convertLivePhotos(_ ids: [String]) async {
        var converted: [String] = []
        for id in ids {
            if !purchases.isPro && converted.count >= allowance.compressionsLeft { showPaywall = true; break }
            if (try? await MediaTools.liveToStill(id: id)) != nil { converted.append(id) }
        }
        if !purchases.isPro { allowance.record("compress", count: converted.count) }
        bin.add(converted)
        if !converted.isEmpty {
            message = String(localized: "Made \(converted.count) still photos. The Live versions are in the Safe Bin.")
        }
    }
}

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}
