import SwiftUI

struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var bin: SafeBin
    @EnvironmentObject var purchases: Purchases
    @Binding var tab: Int
    @State private var storage = DeviceStorage.capacity()

    private let order: [CleanCategory] = [.duplicates, .similar, .forwards, .screenshots, .blurry, .largeVideos, .livePhotos, .bursts, .screenRecordings]

    var body: some View {
        NavigationStack {
            ZStack {
                SpaceBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        header
                        if model.scanning { scanCard } else if let r = model.report { summaryCard(r) }
                        if let r = model.report, !model.scanning {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                                ForEach(order) { c in
                                    NavigationLink(value: c) { CategoryTile(result: r.result(c)) }
                                        .buttonStyle(.plain)
                                        .accessibilityIdentifier("category.\(c.rawValue)")
                                }
                            }
                        }
                        toolsCard
                    }
                    .padding(16)
                }
                .refreshable { await model.scan() }
            }
            .navigationTitle("CleanOrbit")
            .navigationDestination(for: CleanCategory.self) { CategoryDetailView(category: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !purchases.isPro {
                        Button { model.showPaywall = true } label: {
                            Label("Pro", systemImage: "crown.fill").labelStyle(.titleAndIcon)
                        }
                        .tint(Theme.sun)
                    }
                }
            }
            .onAppear { storage = DeviceStorage.capacity() }
        }
    }

    private var header: some View {
        Card {
            HStack(spacing: 18) {
                let used = storage.total > 0 ? Double(storage.total - storage.free) / Double(storage.total) : 0
                let reclaim = storage.total > 0 ? Double(model.report?.reclaimableBytes ?? 0) / Double(storage.total) : 0
                ZStack {
                    StorageRing(usedFraction: used, reclaimFraction: min(used, reclaim))
                    VStack(spacing: 0) {
                        Text("\(Int((used * 100).rounded()))%").font(.title2.bold()).monospacedDigit()
                        Text("used").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 6) {
                    Text("iPhone storage").font(.headline)
                    Text("\(ByteFormat.string(storage.free)) free of \(ByteFormat.string(storage.total))")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let r = model.report {
                        Label("\(ByteFormat.string(r.libraryBytes)) in Photos", systemImage: "photo.on.rectangle")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if SharedStore.totalFreedBytes > 0 {
                        Label("\(ByteFormat.string(SharedStore.totalFreedBytes)) freed so far", systemImage: "checkmark.seal.fill")
                            .font(.footnote).foregroundStyle(Theme.teal)
                    }
                }
            }
        }
    }

    private var scanCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text(model.scanStage).font(.headline)
                ProgressView(value: model.scanProgress).tint(Theme.teal)
                Text("Checking on your iPhone. Nothing is uploaded.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("scan.progress")
    }

    private func summaryCard(_ r: ScanReport) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("You can free up").font(.subheadline).foregroundStyle(.secondary)
                Text(ByteFormat.string(r.reclaimableBytes))
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.orbit)
                    .accessibilityIdentifier("home.reclaimable")
                Text("\(r.photoCount) photos · \(r.videoCount) videos checked")
                    .font(.footnote).foregroundStyle(.secondary)
                if r.skippedCloudOnly > 0 {
                    Text("\(r.skippedCloudOnly) photos are only in iCloud and were skipped.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                HStack {
                    Button { Task { await model.scan() } } label: { Label("Scan again", systemImage: "arrow.clockwise") }
                    Spacer()
                    if bin.count > 0 {
                        Button { tab = 2 } label: { Label("\(bin.count) in Safe Bin", systemImage: "trash") }
                    }
                }
                .font(.subheadline.weight(.semibold))
            }
        }
    }

    private var toolsCard: some View {
        VStack(spacing: 12) {
            NavigationLink { ICloudSaverView() } label: {
                ToolRow(symbol: "icloud", title: String(localized: "iCloud Bill Saver"),
                        detail: String(localized: "See if you can move to a smaller iCloud plan"))
            }
            NavigationLink { ProtectPeopleView() } label: {
                ToolRow(symbol: "person.crop.circle.badge.checkmark", title: String(localized: "Protect People"),
                        detail: String(localized: "Never suggest photos of the people you love"))
            }
            NavigationLink { AppSpaceGuideView() } label: {
                ToolRow(symbol: "square.grid.3x3", title: String(localized: "App Space Guide"),
                        detail: String(localized: "Find which apps use the most space"))
            }
        }
        .buttonStyle(.plain)
    }
}

struct CategoryTile: View {
    let result: CategoryResult
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: result.category.symbol)
                    .font(.title3)
                    .frame(width: 38, height: 38)
                    .background(Theme.color(for: result.category).opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(Theme.color(for: result.category))
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
            Text(result.category.title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline) {
                Text("\(result.count)").font(.title3.bold()).monospacedDigit()
                Spacer()
                Text(ByteFormat.short(result.bytes)).font(.footnote.weight(.medium)).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.white.opacity(0.08)))
    }
}

struct ToolRow: View {
    let symbol: String
    let title: String
    let detail: String
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.title3).frame(width: 40, height: 40)
                .background(Theme.teal.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(Theme.teal)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
