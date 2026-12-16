import SwiftUI

/// The main screen: one number, one button, one calm list.
struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var bin: SafeBin
    @EnvironmentObject var purchases: Purchases
    @Binding var tab: Int
    @State private var storage = DeviceStorage.capacity()
    @State private var showSmartClean = false

    var body: some View {
        NavigationStack(path: $model.homePath) {
            ZStack {
                SpaceBackground()
                ScrollView {
                    VStack(spacing: 28) {
                        hero
                        if let r = model.report, !model.scanning { categoryList(r) }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 30)
                }
                .refreshable { await model.scan() }
            }
            .navigationTitle("CleanOrbit")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !purchases.isPro {
                        Button { model.showPaywall = true } label: { Image(systemName: "crown.fill") }
                            .tint(Theme.accent)
                            .accessibilityLabel("CleanOrbit Pro")
                    }
                }
            }
            .navigationDestination(for: CleanCategory.self) { CategoryDetailView(category: $0) }
            .sheet(isPresented: $showSmartClean) { SmartCleanView() }
            .onAppear { storage = DeviceStorage.capacity() }
        }
    }

    // MARK: Hero

    private var hero: some View {
        VStack(spacing: 22) {
            ZStack {
                let used = storage.total > 0 ? Double(storage.total - storage.free) / Double(storage.total) : 0
                let reclaim = storage.total > 0 ? Double(model.report?.reclaimableBytes ?? 0) / Double(storage.total) : 0
                StorageRing(usedFraction: used, reclaimFraction: min(used, reclaim), lineWidth: 18)
                    .frame(width: 236, height: 236)
                    .accessibilityElement()
                    .accessibilityLabel(Text("Storage \(Int((used * 100).rounded())) percent used"))
                VStack(spacing: 4) {
                    if model.scanning {
                        Text("\(Int(model.scanProgress * 100))%")
                            .font(.system(size: 46, weight: .bold, design: .rounded)).monospacedDigit()
                        if model.scanFoundBytes > 0 {
                            Text("Found \(ByteFormat.short(model.scanFoundBytes))")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
                                .contentTransition(.numericText())
                                .animation(.easeOut, value: model.scanFoundBytes)
                        }
                        Text(model.scanStage).font(.footnote).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center).frame(maxWidth: 160)
                    } else if let r = model.report {
                        Text("Free up").font(.subheadline).foregroundStyle(.secondary)
                        Text(ByteFormat.short(r.reclaimableBytes))
                            .font(.system(size: 46, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.accentFill)
                            .accessibilityIdentifier("home.reclaimable")
                    } else {
                        Text(ByteFormat.short(storage.free)).font(.system(size: 40, weight: .bold, design: .rounded))
                        Text("free").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.top, 10)

            Text("\(ByteFormat.short(storage.free)) free of \(ByteFormat.short(storage.total))")
                .font(.subheadline).foregroundStyle(.secondary)
            if let r = model.report, !model.scanning {
                Text(r.skippedCloudOnly > 0
                     ? String(localized: "\(r.photoCount) photos · \(r.videoCount) videos · \(r.skippedCloudOnly) only in iCloud")
                     : String(localized: "\(r.photoCount) photos · \(r.videoCount) videos · all on this iPhone"))
                    .font(.caption).foregroundStyle(.secondary)
            }

            if model.scanning {
                Text("Checking on your iPhone. Nothing is uploaded.").font(.footnote).foregroundStyle(.secondary)
            } else if let r = model.report, r.reclaimableBytes > 0 {
                PrimaryButton(title: String(localized: "Smart Clean"), symbol: "sparkles") { showSmartClean = true }
                    .accessibilityIdentifier("home.smartClean")
            } else if model.report != nil {
                Label("Your library is tidy", systemImage: "checkmark.seal.fill").foregroundStyle(Theme.accent)
            } else {
                PrimaryButton(title: String(localized: "Scan my photos"), symbol: "sparkles") { Task { await model.scan() } }
            }

            if SharedStore.totalFreedBytes > 0 && !model.scanning {
                Label("\(ByteFormat.short(SharedStore.totalFreedBytes)) freed so far", systemImage: "checkmark.seal.fill")
                    .font(.footnote.weight(.medium)).foregroundStyle(Theme.accent)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: List

    private func categoryList(_ r: ScanReport) -> some View {
        let rows = CleanCategory.allCases.map { r.result($0) }.filter { $0.count > 0 }.sorted { $0.bytes > $1.bytes }
        return VStack(alignment: .leading, spacing: 10) {
            if !rows.isEmpty {
                Text("Look closer").font(.headline).padding(.leading, 4)
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { pair in
                        NavigationLink(value: pair.element.category) { CategoryRow(result: pair.element) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("category.\(pair.element.category.rawValue)")
                        if pair.offset < rows.count - 1 { Divider().padding(.leading, 62) }
                    }
                }
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(color: Theme.ink.opacity(0.06), radius: 2, y: 1)
            }
            if bin.count > 0 {
                Button { tab = 2 } label: {
                    Label("\(bin.count) items waiting in the Safe Bin", systemImage: "trash")
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.leading, 4).padding(.top, 6)
            }
        }
    }
}

struct CategoryRow: View {
    let result: CategoryResult
    var title: String?
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: result.category.symbol)
                .font(.body.weight(.semibold))
                .frame(width: 34, height: 34)
                .background(Theme.color(for: result.category).opacity(0.22), in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(Theme.color(for: result.category))
            VStack(alignment: .leading, spacing: 2) {
                Text(title ?? result.category.title).font(.body.weight(.medium))
                Text("\(result.count) items").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(ByteFormat.short(result.bytes)).font(.subheadline.weight(.semibold)).monospacedDigit()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

/// One-tap clean: safe quick wins are pre-ticked; everything goes to the Safe Bin first.
struct SmartCleanView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<CleanCategory> = [.duplicates, .similar, .forwards, .blurry, .bursts, .expiredScreenshots]

    private let offered: [CleanCategory] = [.duplicates, .similar, .bursts, .expiredScreenshots, .forwards, .blurry, .screenshots, .screenRecordings]

    /// Screenshots and screen recordings are offered only when older than 30 days.
    private var rows: [CategoryResult] {
        guard let r = model.report else { return [] }
        return offered.map { c -> CategoryResult in
            var res = r.result(c)
            if let days = c.ageFilterDays {
                let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
                res.itemIDs = res.itemIDs.filter { (r.items[$0]?.creationDate ?? Date()) < cutoff }
                res.bytes = res.itemIDs.reduce(0) { $0 + (r.items[$1]?.totalBytes ?? 0) }
            }
            return res
        }.filter { $0.count > 0 }
    }

    private func rowTitle(_ c: CleanCategory) -> String? {
        switch c {
        case .screenshots: return String(localized: "Screenshots older than 30 days")
        case .screenRecordings: return String(localized: "Screen recordings older than 30 days")
        default: return nil
        }
    }

    private var ids: [String] { Array(Set(rows.filter { chosen.contains($0.category) }.flatMap(\.suggested))) }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                SpaceBackground()
                List {
                    Section {
                        ForEach(rows) { res in
                            Button {
                                if chosen.contains(res.category) { chosen.remove(res.category) } else { chosen.insert(res.category) }
                                Haptics.tap()
                            } label: {
                                HStack {
                                    CategoryRow(result: res, title: rowTitle(res.category)).padding(.horizontal, -14)
                                    Image(systemName: chosen.contains(res.category) ? "checkmark.circle.fill" : "circle")
                                        .font(.title3).foregroundStyle(chosen.contains(res.category) ? Theme.accent : .secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    } footer: {
                        Text("Best shots and favourites are always kept. Nothing is deleted until you empty the Safe Bin.")
                    }
                    Color.clear.frame(height: 90).listRowBackground(Color.clear)
                }
                .scrollContentBackground(.hidden)

                PrimaryButton(title: String(localized: "Move \(ids.count) to Safe Bin · \(ByteFormat.short(model.bytes(of: ids)))"),
                              symbol: "trash") {
                    model.addToBin(ids)
                    dismiss()
                }
                .disabled(ids.isEmpty)
                .opacity(ids.isEmpty ? 0.5 : 1)
                .padding(20)
            }
            .navigationTitle("Smart Clean")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Close") { dismiss() } } }
        }
        .presentationDetents([.large])
    }
}
