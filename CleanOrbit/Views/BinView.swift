import SwiftUI

struct BinView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var bin: SafeBin
    @EnvironmentObject var purchases: Purchases
    @State private var deleting = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                SpaceBackground()
                if bin.ids.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "trash.slash").font(.system(size: 52)).foregroundStyle(Theme.accent)
                        Text("Your Safe Bin is empty").font(.headline)
                        Text("Items you choose to remove wait here. Nothing is deleted until you empty the bin.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        if SharedStore.totalFreedBytes > 0 { RecentlyDeletedTip().padding(.top, 12) }
                    }
                    .padding(30)
                    .frame(maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
                            ForEach(bin.ids, id: \.self) { id in
                                GeometryReader { geo in
                                    Thumbnail(id: id, side: geo.size.width, item: model.report?.items[id])
                                }
                                .aspectRatio(1, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .contextMenu {
                                    Button { bin.restore([id]) } label: { Label("Put back", systemImage: "arrow.uturn.backward") }
                                }
                            }
                        }
                        .padding(12)
                        .padding(.bottom, 150)
                    }
                    footer
                }
            }
            .navigationTitle("Safe Bin")
            .toolbar {
                if !bin.ids.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Put all back") { bin.clear() }
                    }
                }
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            PrimaryButton(title: deleting ? String(localized: "Deleting…")
                                          : String(localized: "Delete \(bin.count) · free \(ByteFormat.short(model.bytes(of: bin.ids)))"),
                          symbol: "trash") {
                guard !deleting else { return }
                deleting = true
                Task { await model.emptyBin(); deleting = false }
            }
            .accessibilityIdentifier("bin.empty")
            Group {
                if purchases.isPro {
                    Text("iOS will ask you to confirm. Deleted items go to Photos › Recently Deleted. Empty it there to free the space now, or iOS removes them after 30 days.")
                } else {
                    Text("Free plan: \(model.allowance.deletionsLeft) of \(DailyAllowance.freeDeletionsPerDay) deletions left today. Deleted items go to Photos › Recently Deleted. Empty it there to free the space now.")
                }
            }
            .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(16)
        .background(.regularMaterial)
    }
}
