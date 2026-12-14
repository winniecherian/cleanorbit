import Foundation
import Photos
import AVFoundation
import UniformTypeIdentifiers

enum MediaToolError: LocalizedError {
    case notFound, exportFailed, notSmaller, noImageData

    var errorDescription: String? {
        switch self {
        case .notFound: return String(localized: "This item is no longer in your library.")
        case .exportFailed: return String(localized: "The video could not be compressed.")
        case .notSmaller: return String(localized: "This video is already small. Compressing would not save space.")
        case .noImageData: return String(localized: "The photo could not be read.")
        }
    }
}

/// Makes smaller copies. The new copy keeps the date, place and favourite flag;
/// the original goes to the Safe Bin so nothing is lost until the person empties it.
enum MediaTools {
    enum VideoQuality: String, CaseIterable, Identifiable {
        case high, balanced, small
        var id: String { rawValue }
        var title: String {
            switch self {
            case .high: return String(localized: "High quality")
            case .balanced: return String(localized: "Balanced")
            case .small: return String(localized: "Smallest")
            }
        }
        var preset: String {
            switch self {
            case .high: return AVAssetExportPresetHEVCHighestQuality
            case .balanced: return AVAssetExportPresetHEVC1920x1080
            case .small: return AVAssetExportPreset1280x720
            }
        }
    }

    struct Outcome { let newID: String?; let savedBytes: Int64 }

    static func compressVideo(id: String, quality: VideoQuality) async throws -> Outcome {
        guard let asset = PhotoLibrary.asset(for: id) else { throw MediaToolError.notFound }
        let original = MediaItem(asset: asset).bytes
        guard let av = await avAsset(for: asset) else { throw MediaToolError.exportFailed }

        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        guard let session = AVAssetExportSession(asset: av, presetName: quality.preset) else { throw MediaToolError.exportFailed }
        session.outputURL = out
        session.outputFileType = .mov
        session.shouldOptimizeForNetworkUse = true
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { cont.resume() }
        }
        guard session.status == .completed else { throw MediaToolError.exportFailed }
        let newSize = (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? NSNumber)?.int64Value ?? 0
        guard newSize > 0, original == 0 || Double(newSize) < Double(original) * 0.9 else {
            try? FileManager.default.removeItem(at: out)
            throw MediaToolError.notSmaller
        }
        let newID = try await PhotoLibrary.addCopy(of: asset, fileURL: out, type: .video)
        return Outcome(newID: newID, savedBytes: max(0, original - newSize))
    }

    /// Keeps the photo and drops the short video of a Live Photo.
    static func liveToStill(id: String) async throws -> Outcome {
        guard let asset = PhotoLibrary.asset(for: id) else { throw MediaToolError.notFound }
        let saved = MediaItem(asset: asset).pairedVideoBytes
        let (data, uti) = await imageData(for: asset)
        guard let data else { throw MediaToolError.noImageData }
        let ext = uti.flatMap { UTType($0)?.preferredFilenameExtension } ?? "heic"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
        try data.write(to: url)
        let newID = try await PhotoLibrary.addCopy(of: asset, fileURL: url, type: .photo)
        return Outcome(newID: newID, savedBytes: saved)
    }

    // MARK: Private

    private static func avAsset(for asset: PHAsset) async -> AVAsset? {
        await withCheckedContinuation { cont in
            let opts = PHVideoRequestOptions()
            opts.isNetworkAccessAllowed = true
            opts.version = .current
            opts.deliveryMode = .highQualityFormat
            PHImageManager.default().requestAVAsset(forVideo: asset, options: opts) { av, _, _ in
                cont.resume(returning: av)
            }
        }
    }

    private static func imageData(for asset: PHAsset) async -> (Data?, String?) {
        await withCheckedContinuation { cont in
            let opts = PHImageRequestOptions()
            opts.isNetworkAccessAllowed = true
            opts.version = .current
            opts.deliveryMode = .highQualityFormat
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: opts) { data, uti, _, _ in
                cont.resume(returning: (data, uti))
            }
        }
    }
}
