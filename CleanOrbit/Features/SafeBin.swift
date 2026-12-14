import Foundation

/// Items marked for removal wait here until the person empties the bin.
/// Emptying asks iOS to delete them, which moves them to Recently Deleted for 30 days.
@MainActor
final class SafeBin: ObservableObject {
    @Published private(set) var ids: [String] = []

    private let key = "safeBin.ids"

    init() { ids = UserDefaults.standard.stringArray(forKey: key) ?? [] }

    var count: Int { ids.count }
    func contains(_ id: String) -> Bool { ids.contains(id) }

    func add(_ newIDs: [String]) {
        var set = Set(ids)
        for id in newIDs where set.insert(id).inserted { ids.append(id) }
        save()
    }

    func restore(_ removeIDs: [String]) {
        let r = Set(removeIDs)
        ids.removeAll { r.contains($0) }
        save()
    }

    func toggle(_ id: String) { contains(id) ? restore([id]) : add([id]) }

    func clear() { ids = []; save() }

    /// Drops ids whose photos no longer exist (deleted elsewhere).
    func prune(existing: Set<String>) {
        let before = ids.count
        ids.removeAll { !existing.contains($0) }
        if ids.count != before { save() }
    }

    private func save() { UserDefaults.standard.set(ids, forKey: key) }
}

/// Free-plan daily allowances. Pro has no limits.
struct DailyAllowance {
    static let freeDeletionsPerDay = 50
    static let freeCompressionsPerDay = 2

    var defaults: UserDefaults = .standard
    var now: () -> Date = Date.init

    private var dayKey: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: now())
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    func used(_ kind: String) -> Int { defaults.integer(forKey: "allowance.\(kind).\(dayKey)") }

    func remaining(_ kind: String, limit: Int) -> Int { max(0, limit - used(kind)) }

    func record(_ kind: String, count: Int) {
        defaults.set(used(kind) + count, forKey: "allowance.\(kind).\(dayKey)")
    }

    var deletionsLeft: Int { remaining("delete", limit: Self.freeDeletionsPerDay) }
    var compressionsLeft: Int { remaining("compress", limit: Self.freeCompressionsPerDay) }
}
