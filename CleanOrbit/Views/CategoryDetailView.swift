import SwiftUI

struct CategoryDetailView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var bin: SafeBin
    let category: CleanCategory

    @State private var selected = Set<String>()
    @State private var keepOverride: [String: String] = [:]   // group id -> kept item
    @State private var prepared = false
    @State private var compressing: String?
    @State private var askQuality: String?
    @State private var converting = false
    @State private var olderOnly = false

    private var result: CategoryResult {
        var r = model.report?.result(category) ?? CategoryResult(category: category, groups: [], itemIDs: [], bytes: 0)
        if olderOnly, let days = category.ageFilterDays {
            let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
            r.itemIDs = r.itemIDs.filter { (model.report?.items[$0]?.creationDate ?? Date()) < cutoff }
        }
        return r
    }

    private var ageLabel: String {
        category.ageFilterDays == 365 ? String(localized: "Older than 1 year") : String(localized: "Older than 30 days")
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            SpaceBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(category.subtitle).font(.subheadline).foregroundStyle(.secondary)
                    if category.ageFilterDays != nil {
                        Picker("Show", selection: $olderOnly) {
                            Text("All").tag(false)
                            Text(ageLabel).tag(true)
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: olderOnly) { _, _ in
                            if !selected.isEmpty { selected = selected.intersection(Set(result.itemIDs)) }
                        }
                    }
                    if result.count == 0 && result.itemIDs.isEmpty {
                        empty
                    } else if category.isGrouped {
                        ForEach(result.groups) { g in groupCard(g) }
                    } else if category == .largeVideos {
                        ForEach(result.itemIDs, id: \.self) { videoRow($0) }
                    } else {
                        grid(result.itemIDs)
                    }
                }
                .padding(16)
                .padding(.bottom, 110)
            }
            if !result.itemIDs.isEmpty || !result.groups.isEmpty { actionBar }
        }
        .navigationTitle(category.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(selected.isEmpty ? String(localized: "Select All") : String(localized: "Select None")) {
                    selected = selected.isEmpty ? Set(allSuggested) : []
                }
            }
        }
        .onAppear {
            guard !prepared else { return }
            prepared = true
            // Pre-select suggestions, except for videos (compress first) and Live Photos (convert, not delete).
            if category != .largeVideos && category != .livePhotos {
                selected = Set(allSuggested.filter { !bin.contains($0) })
            }
        }
        .confirmationDialog("Compress video", isPresented: Binding(get: { askQuality != nil }, set: { if !$0 { askQuality = nil } }),
                            titleVisibility: .visible) {
            ForEach(MediaTools.VideoQuality.allCases) { q in
                Button(q.title) {
                    let id = askQuality
                    askQuality = nil
                    guard let id else { return }
                    compressing = id
                    Task { _ = await model.compress(id: id, quality: q); compressing = nil }
                }
            }
        } message: {
            Text("A smaller copy is saved with the same date and place. The original goes to the Safe Bin.")
        }
    }

    // MARK: Pieces

    private var allSuggested: [String] {
        if category.isGrouped {
            return result.groups.flatMap { g in g.itemIDs.filter { $0 != keep(for: g) } }
        }
        return result.itemIDs
    }

    private func keep(for g: MediaGroup) -> String { keepOverride[g.id] ?? g.keep }

    private var selectedBytes: Int64 { model.bytes(of: Array(selected)) }

    private var empty: some View {
        Card {
            VStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).foregroundStyle(Theme.accent)
                Text("Nothing to clean here").font(.headline)
                Text("Pull down on the main screen to scan again later.").font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func groupCard(_ g: MediaGroup) -> some View {
        Card(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                if let d = model.report?.items[g.keep]?.creationDate {
                    Text(d, format: .dateTime.day().month().year().hour().minute()).font(.caption).foregroundStyle(.secondary)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(g.itemIDs, id: \.self) { id in
                            let isKeep = id == keep(for: g)
                            Thumbnail(id: id, side: 104, item: model.report?.items[id])
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(alignment: .topLeading) {
                                    if isKeep {
                                        Label("Best", systemImage: "star.fill").font(.caption2.bold())
                                            .padding(.horizontal, 6).padding(.vertical, 3)
                                            .background(Theme.sun, in: Capsule()).foregroundStyle(.black).padding(5)
                                    }
                                }
                                .overlay(alignment: .bottomTrailing) { checkmark(on: selected.contains(id)) }
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(isKeep ? Theme.sun : .clear, lineWidth: 2))
                                .onTapGesture { if !isKeep { toggle(id) } }
                                .contextMenu {
                                    Button { setKeep(id, in: g) } label: { Label("Keep this one", systemImage: "star") }
                                }
                        }
                    }
                }
                Text("Tap to choose. Touch and hold a photo to keep it instead.").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func grid(_ ids: [String]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
            ForEach(ids, id: \.self) { id in
                GeometryReader { geo in
                    Thumbnail(id: id, side: geo.size.width, item: model.report?.items[id])
                }
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(alignment: .bottomTrailing) { checkmark(on: selected.contains(id)) }
                .overlay { if bin.contains(id) { Color.black.opacity(0.5).overlay(Image(systemName: "trash").foregroundStyle(.white)) } }
                .onTapGesture { toggle(id) }
            }
        }
    }

    private func videoRow(_ id: String) -> some View {
        let item = model.report?.items[id]
        return Card(padding: 10) {
            HStack(spacing: 12) {
                Thumbnail(id: id, side: 84, item: item).clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 4) {
                    Text(ByteFormat.string(item?.bytes ?? 0)).font(.headline)
                    if let d = item?.creationDate { Text(d, format: .dateTime.day().month().year()).font(.caption).foregroundStyle(.secondary) }
                    if bin.contains(id) { Text("In Safe Bin").font(.caption.bold()).foregroundStyle(Theme.sun) }
                }
                Spacer()
                VStack(spacing: 8) {
                    if compressing == id {
                        ProgressView()
                    } else {
                        Button("Compress") { askQuality = id }.buttonStyle(.borderedProminent).tint(Theme.accent).foregroundStyle(Theme.onAccent)
                        Button { toggle(id) } label: {
                            Image(systemName: selected.contains(id) ? "checkmark.circle.fill" : "circle")
                        }
                    }
                }
                .font(.subheadline.weight(.semibold))
            }
        }
    }

    private func checkmark(on: Bool) -> some View {
        Image(systemName: on ? "checkmark.circle.fill" : "circle")
            .font(.title3)
            .symbolRenderingMode(.palette)
            .foregroundStyle(on ? Theme.onAccent : .white, on ? Theme.accent : .black.opacity(0.30))
            .padding(5)
    }

    private var actionBar: some View {
        VStack(spacing: 8) {
            if category == .livePhotos {
                PrimaryButton(title: converting ? String(localized: "Converting…")
                                                : String(localized: "Convert \(selected.count) to still photos"),
                              symbol: "livephoto.slash") {
                    guard !converting, !selected.isEmpty else { return }
                    converting = true
                    let ids = Array(selected)
                    Task { await model.convertLivePhotos(ids); converting = false; selected = [] }
                }
                Text("Keeps each photo, drops its short video. Saves about \(ByteFormat.string(liveSavings)).")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                PrimaryButton(title: String(localized: "Move \(selected.count) to Safe Bin · \(ByteFormat.short(selectedBytes))"),
                              symbol: "trash") {
                    model.addToBin(Array(selected))
                    selected = []
                }
                .disabled(selected.isEmpty)
                .opacity(selected.isEmpty ? 0.5 : 1)
                .accessibilityIdentifier("detail.moveToBin")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.regularMaterial)
    }

    private var liveSavings: Int64 { selected.reduce(0) { $0 + (model.report?.items[$1]?.pairedVideoBytes ?? 0) } }

    private func toggle(_ id: String) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
        Haptics.tap()
    }

    private func setKeep(_ id: String, in g: MediaGroup) {
        keepOverride[g.id] = id
        selected.remove(id)
        for other in g.itemIDs where other != id { selected.insert(other) }
    }
}
