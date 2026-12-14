import Foundation

/// Small values shared between the app and the widget through the App Group.
enum SharedStore {
    static let groupID: String = {
        (Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String) ?? "group.com.neuralorbitx.cleanorbit"
    }()

    static var defaults: UserDefaults { UserDefaults(suiteName: groupID) ?? .standard }

    private enum Key {
        static let totalFreed = "totalFreedBytes"
        static let reclaimable = "reclaimableBytes"
        static let lastScan = "lastScanDate"
        static let streak = "swipeStreakDays"
        static let swipeDay = "swipeDay"
        static let swipesToday = "swipesToday"
        static let pending = "pendingCategory"
    }

    static let dailySwipeGoal = 20

    private static var todayKey: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    /// Photos reviewed in Swipe today (resets at midnight).
    static var swipesToday: Int {
        defaults.string(forKey: Key.swipeDay) == todayKey ? defaults.integer(forKey: Key.swipesToday) : 0
    }

    static func recordSwipe(_ delta: Int = 1) {
        let n = max(0, swipesToday + delta)
        defaults.set(todayKey, forKey: Key.swipeDay)
        defaults.set(n, forKey: Key.swipesToday)
    }

    /// A category Siri asked to open (read once by the app).
    static var pendingCategory: String? {
        get { defaults.string(forKey: Key.pending) }
        set { defaults.set(newValue, forKey: Key.pending) }
    }

    static var totalFreedBytes: Int64 {
        get { Int64(defaults.double(forKey: Key.totalFreed)) }
        set { defaults.set(Double(newValue), forKey: Key.totalFreed) }
    }

    static var reclaimableBytes: Int64 {
        get { Int64(defaults.double(forKey: Key.reclaimable)) }
        set { defaults.set(Double(newValue), forKey: Key.reclaimable) }
    }

    static var lastScanDate: Date? {
        get { defaults.object(forKey: Key.lastScan) as? Date }
        set { defaults.set(newValue, forKey: Key.lastScan) }
    }

    static var swipeStreakDays: Int {
        get { defaults.integer(forKey: Key.streak) }
        set { defaults.set(newValue, forKey: Key.streak) }
    }
}

/// Real numbers for the device's storage. Never estimated or inflated.
enum DeviceStorage {
    static func capacity() -> (total: Int64, free: Int64) {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return (0, 0) }
        let total = Int64(values.volumeTotalCapacity ?? 0)
        let free = values.volumeAvailableCapacityForImportantUsage ?? 0
        return (total, free)
    }
}

enum ByteFormat {
    static func string(_ bytes: Int64) -> String {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        f.countStyle = .file
        return f.string(fromByteCount: max(0, bytes))
    }

    /// Short form for tight spaces like widgets ("12.4 GB").
    static func short(_ bytes: Int64) -> String {
        let gb = Double(max(0, bytes)) / 1_000_000_000
        if gb >= 100 { return String(format: "%.0f GB", gb) }
        if gb >= 1 { return String(format: "%.1f GB", gb) }
        let mb = Double(max(0, bytes)) / 1_000_000
        return String(format: "%.0f MB", mb)
    }
}
