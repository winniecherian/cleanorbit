import Foundation
import Photos
import UIKit
import CoreLocation

/// Everything CleanOrbit does with the Photos library goes through here.
enum PhotoLibrary {
    static var status: PHAuthorizationStatus { PHPhotoLibrary.authorizationStatus(for: .readWrite) }

    static var hasAccess: Bool { status == .authorized || status == .limited }

    @discardableResult
    static func requestAccess() async -> PHAuthorizationStatus {
        await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }

    /// All photos and videos, newest first. Hidden and shared-library-only items are skipped.
    static func fetchAllItems(progress: ((Double) -> Void)? = nil) -> [MediaItem] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.includeAllBurstAssets = true
        options.predicate = NSPredicate(format: "mediaType == %d || mediaType == %d",
                                        PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        let result = PHAsset.fetchAssets(with: options)
        var items: [MediaItem] = []
        items.reserveCapacity(result.count)
        let total = max(1, result.count)
        result.enumerateObjects { asset, index, _ in
            items.append(MediaItem(asset: asset))
            if index % 250 == 0 { progress?(Double(index) / Double(total)) }
        }
        return items
    }

    static func assets(for ids: [String]) -> [PHAsset] {
        guard !ids.isEmpty else { return [] }
        let result = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        var out: [PHAsset] = []
        result.enumerateObjects { a, _, _ in out.append(a) }
        return out
    }

    static func asset(for id: String) -> PHAsset? { assets(for: [id]).first }

    // MARK: Images

    /// A small CGImage for analysis. Uses local data only; returns nil for iCloud-only items that are not cached.
    static func analysisImage(for asset: PHAsset, side: CGFloat, allowNetwork: Bool = false) async -> CGImage? {
        await withCheckedContinuation { cont in
            let opts = PHImageRequestOptions()
            opts.deliveryMode = .fastFormat
            opts.resizeMode = .fast
            opts.isSynchronous = false
            opts.isNetworkAccessAllowed = allowNetwork
            opts.version = .current
            let once = OnceFlag()
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: side, height: side),
                                                  contentMode: .aspectFit, options: opts) { image, _ in
                // .fastFormat calls back exactly once.
                guard once.claim() else { return }
                cont.resume(returning: image?.cgImage)
            }
        }
    }

    /// A display image for grids and the swipe deck.
    @MainActor
    static func thumbnail(for id: String, side: CGFloat) async -> UIImage? {
        guard let asset = asset(for: id) else { return nil }
        return await withCheckedContinuation { cont in
            let opts = PHImageRequestOptions()
            opts.deliveryMode = .highQualityFormat
            opts.resizeMode = .exact
            opts.isNetworkAccessAllowed = true
            let scale = UIScreen.main.scale
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: side * scale, height: side * scale),
                                                  contentMode: .aspectFill, options: opts) { image, _ in
                cont.resume(returning: image)
            }
        }
    }

    // MARK: Changes

    /// Deletes items. iOS asks the person to confirm, then moves them to Recently Deleted (30 days).
    static func delete(ids: [String]) async throws {
        let assets = assets(for: ids)
        guard !assets.isEmpty else { return }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(assets as NSArray)
        }
    }

    static func setFavorite(id: String, _ favorite: Bool) async throws {
        guard let asset = asset(for: id) else { return }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest(for: asset).isFavorite = favorite
        }
    }

    /// Adds a new item made from a file, keeping the original's date, place and favourite flag.
    @discardableResult
    static func addCopy(of original: PHAsset, fileURL: URL, type: PHAssetResourceType) async throws -> String? {
        let box = IDBox()
        try await PHPhotoLibrary.shared().performChanges {
            let req = PHAssetCreationRequest.forAsset()
            let opts = PHAssetResourceCreationOptions()
            opts.shouldMoveFile = true
            req.addResource(with: type, fileURL: fileURL, options: opts)
            req.creationDate = original.creationDate
            req.location = original.location
            req.isFavorite = original.isFavorite
            box.value = req.placeholderForCreatedAsset?.localIdentifier
        }
        return box.value
    }
}

/// Thread-safe "only the first caller wins" flag for callbacks that may fire more than once.
final class OnceFlag: @unchecked Sendable {
    private var done = false
    private let lock = NSLock()
    func claim() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if done { return false }
        done = true
        return true
    }
}

final class IDBox: @unchecked Sendable { var value: String? }
