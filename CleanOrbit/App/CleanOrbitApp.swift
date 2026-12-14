import SwiftUI

@main
struct CleanOrbitApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(model.bin)
                .environmentObject(model.purchases)
                .environmentObject(model.people)
                .preferredColorScheme(.dark)
                .tint(Theme.teal)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var bin: SafeBin
    @Environment(\.scenePhase) private var phase
    @State private var tab = 0

    var body: some View {
        Group {
            if !model.onboarded {
                OnboardingView()
            } else if !(model.access == .authorized || model.access == .limited) && !model.isDemo {
                AccessView()
            } else {
                TabView(selection: $tab) {
                    HomeView(tab: $tab).tabItem { Label("Clean", systemImage: "sparkles") }.tag(0)
                    SwipeView().tabItem { Label("Swipe", systemImage: "hand.draw") }.tag(1)
                    BinView().tabItem { Label("Safe Bin", systemImage: "trash") }.tag(2)
                        .badge(bin.count)
                    MoreView().tabItem { Label("More", systemImage: "ellipsis.circle") }.tag(3)
                }
            }
        }
        .sheet(isPresented: $model.showPaywall) { PaywallView() }
        .sheet(isPresented: $model.showFreedCard) { FreedCardView(bytes: model.lastFreedBytes) }
        .alert("CleanOrbit", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.message ?? "")
        }
        .task { await model.scanIfNeeded() }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active { model.access = PhotoLibrary.status }
        }
        .onOpenURL { url in
            if url.host == "swipe" { tab = 1 } else if url.host == "bin" { tab = 2 } else { tab = 0 }
        }
    }
}

/// Shown when photo access is off.
struct AccessView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        ZStack {
            SpaceBackground()
            VStack(spacing: 20) {
                Image(systemName: "photo.on.rectangle.angled").font(.system(size: 64)).foregroundStyle(Theme.orbit)
                Text("Allow photo access").font(.title.bold())
                Text("CleanOrbit needs to see your photos and videos to find what you can remove. Everything is checked on your iPhone. Nothing is uploaded.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                if model.access == .notDetermined {
                    PrimaryButton(title: String(localized: "Allow Access"), symbol: "lock.open") {
                        Task { await model.requestAccess() }
                    }
                } else {
                    PrimaryButton(title: String(localized: "Open Settings"), symbol: "gear") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                    Text("Choose Photos → Full Access.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(28)
        }
    }
}
