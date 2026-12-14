import Foundation
import Photos
import CoreGraphics

/// A lightweight, Sendable snapshot of one photo or video in the library.
struct MediaItem: Identifiable, Hashable, Sendable {
    let id: String            // PHAsset.localIdentifier
    let creationDate: Date?
    let modificationDate: Date?
    let isVideo: Bool
    let isScreenshot: Bool
    let isScreenRecording: Bool
    let isLivePhoto: Bool
    let isFavorite: Bool
    let burstIdentifier: String?
    let pixelWidth: Int
    let pixelHeight: Int
    let duration: TimeInterval
    let hasLocation: Bool
    let originalFilename: String
    /// Size of the main resource in bytes (0 when unknown, e.g. iCloud-only without size info).
    let bytes: Int64
    /// Extra bytes from a Live Photo's paired video.
    let pairedVideoBytes: Int64

    var aspect: Double { pixelHeight == 0 ? 1 : Double(pixelWidth) / Double(pixelHeight) }
    var totalBytes: Int64 { bytes + pairedVideoBytes }
    var cacheKey: String { "\(id)|\(modificationDate?.timeIntervalSince1970 ?? 0)" }
}

extension MediaItem {
    init(asset: PHAsset) {
        let resources = PHAssetResource.assetResources(for: asset)
        var main: Int64 = 0
        var paired: Int64 = 0
        var name = ""
        for r in resources {
            let size = MediaItem.size(of: r)
            switch r.type {
            case .photo, .video, .fullSizePhoto, .fullSizeVideo:
                if main == 0 { main = size; name = r.originalFilename }
            case .pairedVideo, .fullSizePairedVideo:
                if paired == 0 { paired = size }
            default:
                break
            }
        }
        if name.isEmpty { name = resources.first?.originalFilename ?? "" }
        self.init(
            id: asset.localIdentifier,
            creationDate: asset.creationDate,
            modificationDate: asset.modificationDate,
            isVideo: asset.mediaType == .video,
            isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot),
            isScreenRecording: asset.mediaType == .video && MediaItem.looksLikeScreenRecording(asset: asset, filename: name, hasLocation: asset.location != nil),
            isLivePhoto: asset.mediaSubtypes.contains(.photoLive),
            isFavorite: asset.isFavorite,
            burstIdentifier: asset.burstIdentifier,
            pixelWidth: asset.pixelWidth,
            pixelHeight: asset.pixelHeight,
            duration: asset.duration,
            hasLocation: asset.location != nil,
            originalFilename: name,
            bytes: main,
            pairedVideoBytes: paired
        )
    }

    /// PhotoKit exposes the stored size through key-value coding only.
    static func size(of resource: PHAssetResource) -> Int64 {
        if let n = resource.value(forKey: "fileSize") as? NSNumber { return n.int64Value }
        if let n = resource.value(forKey: "fileSize") as? Int64 { return n }
        return 0
    }

    /// Native pixel size of this iPhone's screen, set at launch (screen recordings match it exactly).
    nonisolated(unsafe) static var screenPixels: CGSize = .zero

    static func looksLikeScreenRecording(asset: PHAsset, filename: String, hasLocation: Bool) -> Bool {
        // iOS names screen recordings "RPReplay_Final…".
        let lower = filename.lowercased()
        if lower.hasPrefix("rpreplay") || lower.contains("screenrecording") || lower.contains("screen recording") { return true }
        let w = asset.pixelWidth, h = asset.pixelHeight
        let sw = Int(screenPixels.width), sh = Int(screenPixels.height)
        guard sw > 0, !hasLocation else { return false }
        return (w == sw && h == sh) || (w == sh && h == sw)
    }
}
