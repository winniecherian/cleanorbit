import SwiftUI
import WidgetKit

/// Swipe left to bin, right to keep, up to favourite.
struct SwipeView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var bin: SafeBin

    enum Source: String, CaseIterable, Identifiable {
        case random, oldest, onThisDay, screenshots, videos
        var id: String { rawValue }
        var title: String {
            switch self {
            case .random: return String(localized: "Random")
            case .oldest: return String(localized: "Oldest first")
            case .onThisDay: return String(localized: "On this day")
            case .screenshots: return String(localized: "Screenshots")
            case .videos: return String(localized: "Videos")
            }
        }
    }

    private enum Action { case bin(String), keep(String), favorite(String) }

    @State private var source: Source = .random
    @State private var deck: [String] = []
    @State private var offset: CGSize = .zero
    @State private var history: [Action] = []
    @State private var sessionCount = 0
    @State private var today = SharedStore.swipesToday
    @State private var streak = SharedStore.swipeStreakDays
    @AppStorage("swipe.reviewed") private var reviewedRaw = ""

    private var reviewed: Set<String> { Set(reviewedRaw.split(separator: "|").map(String.init)) }

    var body: some View {
        NavigationStack {
            ZStack {
                SpaceBackground()
                VStack(spacing: 16) {
                    dailyGoal
                    Picker("Source", selection: $source) {
                        ForEach(Source.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .tint(Theme.ink)

                    ZStack {
                        if deck.isEmpty {
                            Card {
                                VStack(spacing: 10) {
                                    Image(systemName: "sparkles").font(.system(size: 40)).foregroundStyle(Theme.accent)
                                    Text("All caught up").font(.headline)
                                    Text("Pick another source, or come back tomorrow.").font(.footnote).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        ForEach(Array(deck.prefix(3).enumerated().reversed()), id: \.element) { pair in
                            card(pair.element, isTop: pair.offset == 0)
                                .scaleEffect(1 - CGFloat(pair.offset) * 0.04)
                                .offset(y: CGFloat(pair.offset) * 10)
                        }
                    }
                    .frame(maxHeight: .infinity)

                    HStack(spacing: 22) {
                        circleButton("arrow.uturn.backward", Theme.muted) { undo() }.disabled(history.isEmpty)
                            .accessibilityLabel("Undo")
                        circleButton("trash.fill", .pink, big: true) { if let id = deck.first { commit(.bin(id)) } }
                            .accessibilityIdentifier("swipe.bin")
                            .accessibilityLabel("Move to Safe Bin")
                        circleButton("heart.fill", Theme.sun) { if let id = deck.first { commit(.favorite(id)) } }
                            .accessibilityLabel("Favourite")
                        circleButton("checkmark", Theme.accent, big: true) { if let id = deck.first { commit(.keep(id)) } }
                            .accessibilityIdentifier("swipe.keep")
                            .accessibilityLabel("Keep")
                    }
                    Text("\(sessionCount) reviewed · \(bin.count) in Safe Bin").font(.footnote).foregroundStyle(.secondary)
                }
                .padding(16)
            }
            .navigationTitle("Swipe")
            .onAppear { if deck.isEmpty { reload() } }
            .onChange(of: source) { _, _ in reload() }
        }
    }

    /// 1-minute daily habit: 20 photos a day, with a streak.
    private var dailyGoal: some View {
        let goal = SharedStore.dailySwipeGoal
        return HStack(spacing: 12) {
            ZStack {
                Circle().stroke(Theme.track, lineWidth: 5)
                Circle().trim(from: 0, to: min(1, Double(today) / Double(goal)))
                    .stroke(Theme.accentFill, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: today >= goal ? "checkmark" : "hand.draw").font(.caption.bold())
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(today >= goal ? String(localized: "Today's goal done") : String(localized: "\(min(today, goal)) of \(goal) today"))
                    .font(.subheadline.weight(.semibold))
                if streak > 1 {
                    Label("\(streak)-day streak", systemImage: "flame.fill").font(.caption).foregroundStyle(Theme.sun)
                } else {
                    Text("One minute a day keeps your library tidy").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .accessibilityElement(children: .combine)
    }

    private func card(_ id: String, isTop: Bool) -> some View {
        let item = model.report?.items[id]
        return GeometryReader { geo in
            Thumbnail(id: id, side: max(geo.size.width, geo.size.height), item: item)
                .frame(width: geo.size.width, height: geo.size.height)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let d = item?.creationDate { Text(d, format: .dateTime.day().month(.wide).year()).font(.headline) }
                        if let b = item?.totalBytes { Text(ByteFormat.string(b)).font(.caption) }
                    }
                    .padding(14)
                    .background(LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom))
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .overlay(alignment: .topLeading) { stamp(String(localized: "KEEP"), Theme.accent).opacity(isTop ? Double(max(0, offset.width / 120)) : 0) }
                .overlay(alignment: .topTrailing) { stamp(String(localized: "BIN"), .pink).opacity(isTop ? Double(max(0, -offset.width / 120)) : 0) }
        }
        .offset(isTop ? offset : .zero)
        .rotationEffect(.degrees(isTop ? Double(offset.width / 20) : 0))
        .gesture(drag(id), including: isTop ? .all : .subviews)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: offset)
    }

    private func stamp(_ text: String, _ color: Color) -> some View {
        Text(text).font(.title.weight(.heavy)).foregroundStyle(color)
            .padding(.horizontal, 12).padding(.vertical, 4)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(color, lineWidth: 3))
            .rotationEffect(.degrees(-12)).padding(24)
    }

    private func drag(_ id: String) -> some Gesture {
        DragGesture()
            .onChanged { offset = $0.translation }
            .onEnded { v in
                if v.translation.width > 110 { commit(.keep(id)) }
                else if v.translation.width < -110 { commit(.bin(id)) }
                else if v.translation.height < -140 { commit(.favorite(id)) }
                else { offset = .zero }
            }
    }

    private func circleButton(_ symbol: String, _ color: Color, big: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(big ? .title2.bold() : .title3.bold())
                .frame(width: big ? 66 : 52, height: big ? 66 : 52)
                .background(Theme.surface, in: Circle()).shadow(color: Theme.ink.opacity(0.10), radius: 6, y: 2)
                .foregroundStyle(color)
        }
        .buttonStyle(.plain)
    }

    private func commit(_ action: Action) {
        switch action {
        case .bin(let id): bin.add([id])
        case .keep(let id): markReviewed(id)
        case .favorite(let id):
            markReviewed(id)
            if !model.isDemo { Task { try? await PhotoLibrary.setFavorite(id: id, true) } }
        }
        history.append(action)
        sessionCount += 1
        offset = .zero
        if !deck.isEmpty { deck.removeFirst() }
        Haptics.tap()
        updateStreak()
        SharedStore.recordSwipe()
        today = SharedStore.swipesToday
        streak = SharedStore.swipeStreakDays
        if today == SharedStore.dailySwipeGoal { Haptics.success() }
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func undo() {
        guard let last = history.popLast() else { return }
        let id: String
        switch last {
        case .bin(let i): bin.restore([i]); id = i
        case .keep(let i): id = i; unmarkReviewed(i)
        case .favorite(let i): id = i; unmarkReviewed(i)
            if !model.isDemo { Task { try? await PhotoLibrary.setFavorite(id: i, false) } }
        }
        deck.insert(id, at: 0)
        sessionCount = max(0, sessionCount - 1)
        SharedStore.recordSwipe(-1)
        today = SharedStore.swipesToday
    }

    private func markReviewed(_ id: String) {
        var r = reviewed; r.insert(id)
        reviewedRaw = r.joined(separator: "|")
    }

    private func unmarkReviewed(_ id: String) {
        var r = reviewed; r.remove(id)
        reviewedRaw = r.joined(separator: "|")
    }

    private func reload() {
        guard let items = model.report?.items.values else { deck = []; return }
        let done = reviewed
        var pool = items.filter { !done.contains($0.id) && !bin.contains($0.id) && !$0.isFavorite }
        let cal = Calendar.current
        switch source {
        case .random: pool.shuffle()
        case .oldest: pool.sort { ($0.creationDate ?? .distantFuture) < ($1.creationDate ?? .distantFuture) }
        case .onThisDay:
            let today = cal.dateComponents([.month, .day], from: Date())
            pool = pool.filter { item in
                guard let d = item.creationDate else { return false }
                let c = cal.dateComponents([.month, .day, .year], from: d)
                return c.month == today.month && c.day == today.day && c.year != cal.component(.year, from: Date())
            }
        case .screenshots: pool = pool.filter(\.isScreenshot).sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
        case .videos: pool = pool.filter(\.isVideo).sorted { $0.bytes > $1.bytes }
        }
        deck = Array(pool.prefix(300).map(\.id))
        history = []
    }

    private func updateStreak() {
        let d = UserDefaults.standard
        let today = Calendar.current.startOfDay(for: Date())
        let last = d.object(forKey: "swipe.lastDay") as? Date
        if last == today { return }
        if let last, Calendar.current.dateComponents([.day], from: last, to: today).day == 1 {
            SharedStore.swipeStreakDays += 1
        } else {
            SharedStore.swipeStreakDays = 1
        }
        d.set(today, forKey: "swipe.lastDay")
    }
}
