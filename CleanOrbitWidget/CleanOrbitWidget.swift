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

private let deep = Color(red: 0.06, green: 0.10, blue: 0.27)
private let violet = Color(red: 0.24, green: 0.13, blue: 0.52)
private let teal = Color(red: 0.20, green: 0.90, blue: 0.80)
private let sky = Color(red: 0.35, green: 0.70, blue: 1.00)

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
                    Text("\(ByteFormat.short(entry.free)) free").font(.title3.bold()).foregroundStyle(.white)
                    if entry.reclaimable > 0 {
                        Label("Free up \(ByteFormat.short(entry.reclaimable))", systemImage: "sparkles").font(.subheadline).foregroundStyle(teal)
                    }
                    Link(destination: URL(string: "cleanorbit://swipe")!) {
                        HStack(spacing: 4) {
                            Image(systemName: entry.swipesToday >= SharedStore.dailySwipeGoal ? "checkmark.circle.fill" : "hand.draw")
                            Text(entry.swipesToday >= SharedStore.dailySwipeGoal
                                 ? String(localized: "Today's swipe done")
                                 : String(localized: "Swipe \(min(entry.swipesToday, SharedStore.dailySwipeGoal))/\(SharedStore.dailySwipeGoal) today"))
                            if entry.streak > 1 { Text("· \(entry.streak)🔥") }
                        }
                        .font(.caption).foregroundStyle(.white.opacity(0.8))
                    }
                }
                Spacer(minLength: 0)
            }
        default:
            VStack(spacing: 6) {
                ring.frame(width: 82, height: 82)
                Text("\(ByteFormat.short(entry.free)) free").font(.caption.bold()).foregroundStyle(.white)
            }
        }
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.15), lineWidth: 10)
            Circle().trim(from: 0, to: max(0.01, entry.usedFraction))
                .stroke(LinearGradient(colors: [teal, sky], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int(entry.usedFraction * 100))%").font(.headline.bold()).foregroundStyle(.white)
        }
    }
}

struct StorageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CleanOrbitStorage", provider: StorageProvider()) { entry in
            StorageWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [deep, violet], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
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
