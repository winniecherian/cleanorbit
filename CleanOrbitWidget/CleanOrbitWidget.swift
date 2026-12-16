import WidgetKit
import SwiftUI

struct StorageEntry: TimelineEntry {
    let date: Date
    let total: Int64
    let free: Int64
    let reclaimable: Int64
    let freedSoFar: Int64
    var swipesToday = 0
    var streak = 0

    var usedFraction: Double { total > 0 ? Double(total - free) / Double(total) : 0 }

    static let sample = StorageEntry(date: .now, total: 128_000_000_000, free: 9_400_000_000,
                                     reclaimable: 14_200_000_000, freedSoFar: 6_100_000_000)
}

struct StorageProvider: TimelineProvider {
    func placeholder(in context: Context) -> StorageEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (StorageEntry) -> Void) {
        completion(context.isPreview ? .sample : current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StorageEntry>) -> Void) {
        completion(Timeline(entries: [current()], policy: .after(Date().addingTimeInterval(3 * 3600))))
    }

    private func current() -> StorageEntry {
        let s = DeviceStorage.capacity()
        return StorageEntry(date: .now, total: s.total, free: s.free,
                            reclaimable: SharedStore.reclaimableBytes, freedSoFar: SharedStore.totalFreedBytes,
                            swipesToday: SharedStore.swipesToday, streak: SharedStore.swipeStreakDays)
    }
}

private let cobalt = Color(red: 0.184, green: 0.357, blue: 1.0)
private let ink = Color(red: 0.078, green: 0.086, blue: 0.110)
private let muted = Color(red: 0.357, green: 0.380, blue: 0.439)
private let track = Color(red: 0.886, green: 0.902, blue: 0.937)

struct StorageWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StorageEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: entry.usedFraction) {
                Image(systemName: "sparkles")
            } currentValueLabel: {
                Text("\(Int(entry.usedFraction * 100))%")
            }
            .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("\(ByteFormat.short(entry.free)) free").font(.headline)
                if entry.reclaimable > 0 { Text("Free up \(ByteFormat.short(entry.reclaimable))").font(.caption) }
                Gauge(value: entry.usedFraction) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
            }
        case .systemMedium:
            HStack(spacing: 16) {
                ring.frame(width: 96, height: 96)
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(ByteFormat.short(entry.free)) free").font(.title3.bold()).foregroundStyle(ink)
                    if entry.reclaimable > 0 {
                        Label("Free up \(ByteFormat.short(entry.reclaimable))", systemImage: "sparkles").font(.subheadline).foregroundStyle(cobalt)
                    }
                    Link(destination: URL(string: "cleanorbit://swipe")!) {
                        HStack(spacing: 4) {
                            Image(systemName: entry.swipesToday >= SharedStore.dailySwipeGoal ? "checkmark.circle.fill" : "hand.draw")
                            Text(entry.swipesToday >= SharedStore.dailySwipeGoal
                                 ? String(localized: "Today's swipe done")
                                 : String(localized: "Swipe \(min(entry.swipesToday, SharedStore.dailySwipeGoal))/\(SharedStore.dailySwipeGoal) today"))
                            if entry.streak > 1 { Text("· \(entry.streak)🔥") }
                        }
                        .font(.caption).foregroundStyle(muted)
                    }
                }
                Spacer(minLength: 0)
            }
        default:
            VStack(spacing: 6) {
                ring.frame(width: 82, height: 82)
                Text("\(ByteFormat.short(entry.free)) free").font(.caption.bold()).foregroundStyle(ink)
            }
        }
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(track, lineWidth: 10)
            Circle().trim(from: 0, to: max(0.01, entry.usedFraction))
                .stroke(cobalt,
                        style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int(entry.usedFraction * 100))%").font(.headline.bold()).foregroundStyle(ink)
        }
    }
}

struct StorageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CleanOrbitStorage", provider: StorageProvider()) { entry in
            StorageWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color.white }
                .widgetURL(URL(string: "cleanorbit://home"))
        }
        .configurationDisplayName("Storage")
        .description("See free space and how much CleanOrbit can free up.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

@main
struct CleanOrbitWidgetBundle: WidgetBundle {
    var body: some Widget { StorageWidget() }
}
