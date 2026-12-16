import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    @State private var page = 0

    var body: some View {
        ZStack {
            SpaceBackground()
            VStack(spacing: 24) {
                TabView(selection: $page) {
                    pageView(symbol: "sparkles", title: String(localized: "Free up space in minutes"),
                             text: String(localized: "CleanOrbit finds duplicates, blurry shots, old screenshots, forwards and big videos. You decide what goes."))
                        .tag(0)
                    pageView(symbol: "lock.shield", title: String(localized: "Private and honest"),
                             text: String(localized: "Everything is checked on your iPhone. No account, no ads, no uploads. Deleted items go to Recently Deleted in Photos. Empty it there to free the space straight away."))
                        .tag(1)
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .frame(maxHeight: 460)

                PrimaryButton(title: page == 0 ? String(localized: "Continue") : String(localized: "Allow Photo Access"),
                              symbol: page == 0 ? nil : "photo") {
                    if page == 0 {
                        withAnimation { page = 1 }
                    } else {
                        model.onboarded = true
                        Task { await model.requestAccess() }
                    }
                }
                .padding(.horizontal, 28)
                .accessibilityIdentifier("onboarding.next")
            }
            .padding(.bottom, 32)
        }
    }

    private func pageView(symbol: String, title: String, text: String) -> some View {
        VStack(spacing: 22) {
            ZStack {
                Circle().fill(Theme.accent.opacity(0.15)).frame(width: 170, height: 170)
                Ellipse().stroke(Theme.accentFill, lineWidth: 6).frame(width: 220, height: 70).rotationEffect(.degrees(-22))
                Image(systemName: symbol).font(.system(size: 64, weight: .semibold)).foregroundStyle(Theme.accent)
            }
            .padding(.bottom, 10)
            Text(title).font(.largeTitle.bold()).multilineTextAlignment(.center)
            Text(text).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 28)
    }
}
