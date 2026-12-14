import XCTest
@testable import CleanOrbit

final class GroupingTests: XCTestCase {
    func testTimeWindowsSplitOnGaps() {
        let base = Date(timeIntervalSince1970: 1_000_000)
        let dates = [0, 10, 20, 500, 505, 2000].map { base.addingTimeInterval(TimeInterval($0)) }
        let windows = Grouping.timeWindows(dates, date: { $0 }, gap: 60)
        XCTAssertEqual(windows.map(\.count), [3, 2])   // the lone last photo is not a window
    }

    func testClustersJoinCloseItems() {
        let values: [Float] = [0, 0.1, 0.2, 5, 5.1, 9]
        let c = Grouping.clusters(count: values.count, threshold: 0.5) { abs(values[$0] - values[$1]) }
        XCTAssertEqual(c, [[0, 1, 2], [3, 4]])
    }

    func testClustersSkipUnknownDistances() {
        let c = Grouping.clusters(count: 3, threshold: 1) { _, _ in nil }
        XCTAssertTrue(c.isEmpty)
    }

    func testHamming() {
        XCTAssertEqual(Grouping.hamming(0b1011, 0b0001), 2)
        XCTAssertEqual(Grouping.hamming(.max, 0), 64)
    }

    func testDuplicateGroupsNeedSameShape() {
        let entries: [(id: String, hash: UInt64, aspect: Double)] = [
            ("a", 0xFFFF_0000_0000_0001, 0.75),
            ("b", 0xFFFF_0000_0000_0001, 0.75),
            ("c", 0xFFFF_0000_0000_0001, 1.33),   // same hash, different shape
            ("d", 0x1234_0000_0000_0000, 0.75),
        ]
        let groups = Grouping.duplicateGroups(entries, maxDistance: 1)
        XCTAssertEqual(groups.map { Set($0) }, [Set(["a", "b"])])
    }

    func testBestPrefersFavouriteThenSharpnessThenSize() {
        XCTAssertEqual(Grouping.bestIndex(scores: [10, 50, 30], favorites: [false, false, true], bytes: [1, 1, 1]), 2)
        XCTAssertEqual(Grouping.bestIndex(scores: [10, 50, 30], favorites: [false, false, false], bytes: [1, 1, 1]), 1)
        XCTAssertEqual(Grouping.bestIndex(scores: [5, 5], favorites: [false, false], bytes: [10, 20]), 1)
    }

    func testForwardScore() {
        XCTAssertEqual(Grouping.forwardScore(filename: "IMG-20240101-WA0007.jpg", hasLocation: true, isScreenshot: false, maxSide: 4032, textCoverage: 0), 1)
        XCTAssertEqual(Grouping.forwardScore(filename: "IMG_1.PNG", hasLocation: false, isScreenshot: true, maxSide: 1600, textCoverage: 1), 0)
        XCTAssertGreaterThanOrEqual(Grouping.forwardScore(filename: "IMG_2.JPG", hasLocation: false, isScreenshot: false, maxSide: 1600, textCoverage: 0.2), 0.6)
        XCTAssertLessThan(Grouping.forwardScore(filename: "IMG_3.HEIC", hasLocation: true, isScreenshot: false, maxSide: 4032, textCoverage: 0.02), 0.6)
    }
}

final class SmartRulesTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)   // Jan 2027

    func testOldOTPIsExpiredButFreshOneIsNot() {
        let text = "Your OTP is 482913. Do not share it."
        XCTAssertEqual(Grouping.expiry(text: text, captured: now.addingTimeInterval(-5 * 86_400), now: now), .otp)
        XCTAssertNil(Grouping.expiry(text: text, captured: now.addingTimeInterval(-3600), now: now))
    }

    func testPastTicketIsExpiredFutureIsNot() {
        XCTAssertEqual(Grouping.expiry(text: "Boarding pass  Flight AI 540  Gate 12  Date 12 March 2025",
                                       captured: now.addingTimeInterval(-400 * 86_400), now: now), .ticket)
        XCTAssertNil(Grouping.expiry(text: "Boarding pass  Flight AI 540  Date 12 March 2030",
                                     captured: now, now: now))
        XCTAssertNil(Grouping.expiry(text: "Boarding pass with no printed date", captured: now.addingTimeInterval(-900 * 86_400), now: now))
    }

    func testReceiptsAreNeverExpired() {
        XCTAssertNil(Grouping.expiry(text: "Payment successful. Transaction ID 9981. OTP 1234. 1 Jan 2020",
                                     captured: now.addingTimeInterval(-900 * 86_400), now: now))
    }

    func testForwardedVideoAndSticker() {
        XCTAssertTrue(Grouping.isForwardedVideo(filename: "VID-20240101-WA0003.mp4", hasLocation: true, maxSide: 1920, duration: 30, bytes: 9_000_000))
        XCTAssertTrue(Grouping.isForwardedVideo(filename: "IMG_4411.MP4", hasLocation: false, maxSide: 848, duration: 40, bytes: 4_000_000))
        XCTAssertFalse(Grouping.isForwardedVideo(filename: "IMG_4412.MOV", hasLocation: true, maxSide: 3840, duration: 40, bytes: 90_000_000))
        XCTAssertGreaterThanOrEqual(Grouping.forwardScore(filename: "sticker.webp", hasLocation: false, isScreenshot: false,
                                                          maxSide: 512, textCoverage: 0, isSquare: true), 0.6)
    }

    func testBestShotPrefersOpenEyesWhenSharpnessIsClose() {
        let a = Grouping.bestShotScore(sharpness: 120, brightness: 130, faceQuality: 0.2)
        let b = Grouping.bestShotScore(sharpness: 110, brightness: 130, faceQuality: 0.8)
        XCTAssertGreaterThan(b, a)
        XCTAssertGreaterThan(Grouping.bestShotScore(sharpness: 200, brightness: 128, faceQuality: nil),
                             Grouping.bestShotScore(sharpness: 20, brightness: 128, faceQuality: nil))
    }
}

final class MetricsTests: XCTestCase {
    private func image(width: Int, height: Int, _ pixel: (Int, Int) -> UInt8) -> CGImage {
        var data = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height { for x in 0..<width { data[y * width + x] = pixel(x, y) } }
        let provider = CGDataProvider(data: Data(data) as CFData)!
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    func testSharpImageScoresHigherThanFlat() {
        let checker = image(width: 64, height: 64) { x, y in ((x / 2 + y / 2) % 2 == 0) ? 255 : 0 }
        let flat = image(width: 64, height: 64) { _, _ in 128 }
        let s1 = ImageMetrics.sharpness(gray: GrayImage(checker, maxSide: 64)!)
        let s2 = ImageMetrics.sharpness(gray: GrayImage(flat, maxSide: 64)!)
        XCTAssertGreaterThan(s1, 1000)
        XCTAssertEqual(s2, 0, accuracy: 0.001)
    }

    func testHashIsStableAndDiffers() {
        let a = image(width: 90, height: 80) { x, _ in UInt8(x * 2) }
        let b = image(width: 90, height: 80) { x, _ in UInt8(255 - x * 2) }
        XCTAssertEqual(ImageMetrics.dHash(a), ImageMetrics.dHash(a))
        XCTAssertNotEqual(ImageMetrics.dHash(a), ImageMetrics.dHash(b))
    }
}

final class AllowanceTests: XCTestCase {
    func testDailyAllowanceResetsEachDay() {
        let defaults = UserDefaults(suiteName: "allowance-test-\(UUID().uuidString)")!
        var day = Date(timeIntervalSince1970: 1_700_000_000)
        let a = DailyAllowance(defaults: defaults, now: { day })
        XCTAssertEqual(a.deletionsLeft, 50)
        a.record("delete", count: 45)
        XCTAssertEqual(a.deletionsLeft, 5)
        a.record("delete", count: 10)
        XCTAssertEqual(a.deletionsLeft, 0)
        day = day.addingTimeInterval(86_400)
        XCTAssertEqual(a.deletionsLeft, 50)
    }
}

final class FormatTests: XCTestCase {
    func testShortBytes() {
        XCTAssertEqual(ByteFormat.short(12_400_000_000), "12.4 GB")
        XCTAssertEqual(ByteFormat.short(250_000_000), "250 MB")
        XCTAssertEqual(ByteFormat.short(-5), "0 MB")
    }

    func testDemoReportIsConsistent() {
        let r = DemoData.report()
        XCTAssertGreaterThan(r.reclaimableBytes, 0)
        for res in r.results.values {
            for g in res.groups { XCTAssertTrue(g.itemIDs.contains(g.keep)); XCTAssertFalse(g.removable.contains(g.keep)) }
        }
    }
}
