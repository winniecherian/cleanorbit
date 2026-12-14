import Foundation

enum CleanCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case duplicates, similar, blurry, screenshots, expiredScreenshots, forwards, largeVideos, screenRecordings, livePhotos, bursts

    var id: String { rawValue }

    var title: String {
        switch self {
        case .duplicates: return String(localized: "Duplicates")
        case .similar: return String(localized: "Similar Photos")
        case .blurry: return String(localized: "Blurry Photos")
        case .screenshots: return String(localized: "Screenshots")
        case .expiredScreenshots: return String(localized: "Expired Screenshots")
        case .forwards: return String(localized: "WhatsApp Forwards")
        case .largeVideos: return String(localized: "Large Videos")
        case .screenRecordings: return String(localized: "Screen Recordings")
        case .livePhotos: return String(localized: "Live Photos")
        case .bursts: return String(localized: "Bursts")
        }
    }

    var subtitle: String {
        switch self {
        case .duplicates: return String(localized: "Exact copies. One is kept.")
        case .similar: return String(localized: "Look-alike shots. We pick the best one.")
        case .blurry: return String(localized: "Out of focus or shaky.")
        case .screenshots: return String(localized: "Old screenshots you may not need.")
        case .expiredScreenshots: return String(localized: "OTPs, tickets and delivery updates for things already past.")
        case .forwards: return String(localized: "Good-morning cards, quotes, memes, stickers and forwarded videos.")
        case .largeVideos: return String(localized: "Biggest videos first. Compress or remove.")
        case .screenRecordings: return String(localized: "Screen recordings you made.")
        case .livePhotos: return String(localized: "Turn into still photos to save space.")
        case .bursts: return String(localized: "Keep the best shot of each burst.")
        }
    }

    var symbol: String {
        switch self {
        case .duplicates: return "square.on.square"
        case .similar: return "rectangle.stack"
        case .blurry: return "camera.metering.unknown"
        case .screenshots: return "iphone"
        case .expiredScreenshots: return "calendar.badge.clock"
        case .forwards: return "arrowshape.turn.up.right"
        case .largeVideos: return "film"
        case .screenRecordings: return "record.circle"
        case .livePhotos: return "livephoto"
        case .bursts: return "square.stack.3d.down.right"
        }
    }

    /// Categories shown as groups (keep one per group) rather than a flat list.
    var isGrouped: Bool { self == .duplicates || self == .similar || self == .bursts }

    /// Optional "older than" filter shown in the category screen, in days.
    var ageFilterDays: Int? {
        switch self {
        case .screenshots, .screenRecordings: return 30
        case .largeVideos: return 365
        default: return nil
        }
    }

    /// Categories where Protect People hides items that show a protected face.
    var usesFaceProtection: Bool { self == .similar || self == .blurry || self == .bursts }
}

/// A set of look-alike items; `keep` holds the suggested best shot.
struct MediaGroup: Identifiable, Hashable, Sendable {
    let id: String
    var itemIDs: [String]
    var keep: String

    var removable: [String] { itemIDs.filter { $0 != keep } }
}

struct CategoryResult: Identifiable, Sendable {
    let category: CleanCategory
    var groups: [MediaGroup]      // used when category.isGrouped
    var itemIDs: [String]         // flat list otherwise
    var bytes: Int64              // what you could free

    var id: String { category.rawValue }
    var count: Int { category.isGrouped ? groups.reduce(0) { $0 + $1.removable.count } : itemIDs.count }

    /// Items suggested for removal (never the best shot of a group).
    var suggested: [String] { category.isGrouped ? groups.flatMap(\.removable) : itemIDs }
}
