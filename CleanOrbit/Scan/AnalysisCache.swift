import Foundation

/// Remembers per-photo measurements so a second scan only looks at new or edited photos.
/// Stored on the device only (Application Support), never uploaded.
final class AnalysisCache: @unchecked Sendable {
    struct Entry: Codable {
        var hash: UInt64
        var sharpness: Double
        var brightness: Double
        var textCoverage: Double?
        var expiry: String?        // Grouping.ExpiryKind raw value, "" when checked and not expired
    }

    private var entries: [String: Entry] = [:]
    private let lock = NSLock()
    private let url: URL

    init(fileName: String = "analysis-cache-v1.json") {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent(fileName)
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([String: Entry].self, from: data) {
            entries = decoded
        }
    }

    subscript(key: String) -> Entry? {
        get { lock.lock(); defer { lock.unlock() }; return entries[key] }
        set { lock.lock(); entries[key] = newValue; lock.unlock() }
    }

    /// Drops entries for photos that no longer exist, then writes to disk.
    func save(keeping keys: Set<String>) {
        lock.lock()
        entries = entries.filter { keys.contains($0.key) }
        let snapshot = entries
        lock.unlock()
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func clear() {
        lock.lock(); entries = [:]; lock.unlock()
        try? FileManager.default.removeItem(at: url)
    }
}
