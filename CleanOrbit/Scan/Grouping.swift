import Foundation

/// Pure helpers used by the scanner. No Photos or Vision here, so they are easy to unit-test.
enum Grouping {
    /// Splits items (sorted by date) into runs where neighbours are at most `gap` seconds apart.
    static func timeWindows<T>(_ items: [T], date: (T) -> Date?, gap: TimeInterval) -> [[T]] {
        var windows: [[T]] = []
        var current: [T] = []
        var last: Date?
        for item in items {
            guard let d = date(item) else { continue }
            if let l = last, abs(d.timeIntervalSince(l)) > gap {
                if current.count > 1 { windows.append(current) }
                current = []
            }
            current.append(item)
            last = d
        }
        if current.count > 1 { windows.append(current) }
        return windows
    }

    /// Single-linkage clustering: items closer than `threshold` end up in the same cluster.
    /// Returns clusters of indexes with at least two members.
    static func clusters(count: Int, threshold: Float, distance: (Int, Int) -> Float?) -> [[Int]] {
        guard count > 1 else { return [] }
        var parent = Array(0..<count)
        func find(_ x: Int) -> Int {
            var x = x
            while parent[x] != x { parent[x] = parent[parent[x]]; x = parent[x] }
            return x
        }
        for i in 0..<count {
            for j in (i + 1)..<count {
                if let d = distance(i, j), d < threshold {
                    let a = find(i), b = find(j)
                    if a != b { parent[b] = a }
                }
            }
        }
        var buckets: [Int: [Int]] = [:]
        for i in 0..<count { buckets[find(i), default: []].append(i) }
        return buckets.values.filter { $0.count > 1 }.map { $0.sorted() }.sorted { $0[0] < $1[0] }
    }

    static func hamming(_ a: UInt64, _ b: UInt64) -> Int { (a ^ b).nonzeroBitCount }

    /// Groups items whose 64-bit picture hashes match within `maxDistance` bits and whose shapes agree.
    static func duplicateGroups(_ entries: [(id: String, hash: UInt64, aspect: Double)], maxDistance: Int = 2) -> [[String]] {
        // Bucket by the top 16 bits first so this stays fast on big libraries,
        // then compare inside each bucket.
        var buckets: [UInt64: [Int]] = [:]
        for (i, e) in entries.enumerated() { buckets[e.hash >> 48, default: []].append(i) }
        var groups: [[String]] = []
        for idx in buckets.values where idx.count > 1 {
            let found = clusters(count: idx.count, threshold: Float(maxDistance) + 0.5) { a, b in
                let ea = entries[idx[a]], eb = entries[idx[b]]
                guard abs(ea.aspect - eb.aspect) < 0.02 else { return nil }
                return Float(hamming(ea.hash, eb.hash))
            }
            for c in found { groups.append(c.map { entries[idx[$0]].id }) }
        }
        return groups
    }

    /// Picks the item to keep: favourites first, then the highest score, then the largest file.
    static func bestIndex(scores: [Double], favorites: [Bool], bytes: [Int64]) -> Int {
        precondition(!scores.isEmpty)
        var best = 0
        for i in 1..<scores.count {
            if favorites[i] != favorites[best] { if favorites[i] { best = i }; continue }
            if abs(scores[i] - scores[best]) > 1e-9 { if scores[i] > scores[best] { best = i }; continue }
            if bytes[i] > bytes[best] { best = i }
        }
        return best
    }

    /// Simple "is this a messaging-app forward" score from cheap signals (0…1).
    static func forwardScore(filename: String, hasLocation: Bool, isScreenshot: Bool,
                             maxSide: Int, textCoverage: Double, isSquare: Bool = false) -> Double {
        if isScreenshot { return 0 }
        let name = filename.uppercased()
        if name.contains("-WA") || name.hasPrefix("WHATSAPP") { return 1 }
        var score = 0.0
        if !hasLocation { score += 0.2 }
        // WhatsApp stickers are 512×512 squares.
        if isSquare && maxSide == 512 && !hasLocation { score += 0.5 }
        let messagingSides: Set<Int> = [640, 720, 800, 960, 1024, 1080, 1152, 1280, 1440, 1600, 2048]
        if messagingSides.contains(maxSide) { score += 0.25 }
        score += min(0.6, textCoverage * 3)
        return min(1, score)
    }

    /// Forwarded videos: WhatsApp file names, or short, small, location-less clips in messaging sizes.
    static func isForwardedVideo(filename: String, hasLocation: Bool, maxSide: Int, duration: Double, bytes: Int64) -> Bool {
        let name = filename.uppercased()
        if name.contains("-WA") || name.hasPrefix("WHATSAPP") { return true }
        let sides: Set<Int> = [352, 480, 640, 848, 854, 960]
        return !hasLocation && sides.contains(maxSide) && duration < 180 && bytes < 25_000_000
    }

    /// Best-shot score 0…1: sharpness first, then face quality (eyes open, in focus), then exposure.
    static func bestShotScore(sharpness: Double, brightness: Double, faceQuality: Double?) -> Double {
        let sharp = sharpness / (sharpness + 100)
        let exposure = max(0, 1 - abs(brightness - 128) / 128)
        if let f = faceQuality { return sharp * 0.55 + f * 0.35 + exposure * 0.10 }
        return sharp * 0.85 + exposure * 0.15
    }

    // MARK: Expired screenshots

    enum ExpiryKind: String { case otp, ticket, delivery }

    private static let otpWords = ["one time password", "one-time password", "verification code", "security code", "login code"]
    private static let ticketWords = ["boarding pass", "boarding", "pnr", "flight", "gate", "e-ticket", "ticket", "train no", "coach",
                                      "berth", "showtime", "show time", "admit one", "booking id", "seat no", "departure"]
    private static let deliveryWords = ["out for delivery", "arriving today", "arriving tomorrow", "tracking id", "track order",
                                        "shipped", "order will be delivered"]
    // Proof of payment or anything legal is never suggested: people need these later.
    private static let keepWords = ["receipt", "invoice", "payment successful", "transaction id", "txn", "upi ref", "refund",
                                    "warranty", "policy", "aadhaar", "pan card", "passport", "licence", "license", "certificate"]

    /// Decides whether a screenshot is for something already over. Conservative on purpose.
    static func expiry(text raw: String, captured: Date, now: Date = Date()) -> ExpiryKind? {
        let text = raw.lowercased()
        if keepWords.contains(where: text.contains) { return nil }
        let age = now.timeIntervalSince(captured)
        let isOTP = otpWords.contains(where: text.contains) || text.range(of: "\\botp\\b", options: .regularExpression) != nil
        if isOTP && age > 2 * 86_400 { return .otp }
        let isTicket = ticketWords.contains(where: text.contains)
        let isDelivery = deliveryWords.contains(where: text.contains)
        guard isTicket || isDelivery else { return nil }
        if isDelivery && age > 30 * 86_400 { return .delivery }
        // Tickets need a printed date, and every date must be over at least a day ago.
        let dates = datesIn(raw)
        guard !dates.isEmpty, let latest = dates.max(), latest < now.addingTimeInterval(-86_400) else { return nil }
        return isTicket ? .ticket : .delivery
    }

    static func datesIn(_ text: String) -> [Date] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, options: [], range: range).compactMap(\.date)
    }
}
