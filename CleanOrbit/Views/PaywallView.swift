import SwiftUI
import StoreKit

struct PaywallView: View {
    @EnvironmentObject var purchases: Purchases
    @Environment(\.dismiss) private var dismiss
    @State private var chosen = Purchases.yearly
    @State private var trial: String?
    @State private var buying = false

    var body: some View {
        ZStack {
            SpaceBackground()
            ScrollView {
                VStack(spacing: 18) {
                    HStack {
                        Spacer()
                        Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).padding(10) }
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("paywall.close")
                    }
                    Image(systemName: "crown.fill").font(.system(size: 52)).foregroundStyle(Theme.sun)
                    Text("CleanOrbit Pro").font(.largeTitle.bold())
                    Text("No weekly charges. Ever.").font(.headline).foregroundStyle(Theme.teal)

                    VStack(alignment: .leading, spacing: 10) {
                        perk("infinity", String(localized: "Unlimited deletions every day"))
                        perk("film", String(localized: "Unlimited video compression and Live Photo conversion"))
                        perk("person.2.fill", String(localized: "Protect as many people as you like"))
                        perk("person.3.fill", String(localized: "Family Sharing: one purchase covers up to 6 people"))
                        perk("lock.shield", String(localized: "Still 100% on your iPhone. No ads, no account."))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if purchases.products.isEmpty {
                        ProgressView().padding()
                        if purchases.lastError != nil {
                            Text("The App Store is not reachable right now. Please try again.")
                                .font(.footnote).foregroundStyle(.secondary)
                            Button("Try again") { Task { await purchases.load() } }
                        }
                    } else {
                        ForEach(purchases.products, id: \.id) { p in planRow(p) }
                    }

                    PrimaryButton(title: buyTitle, symbol: nil) {
                        guard let p = purchases.product(chosen), !buying else { return }
                        buying = true
                        Task {
                            if await purchases.buy(p) { dismiss() }
                            buying = false
                        }
                    }
                    .disabled(purchases.products.isEmpty || buying)
                    .accessibilityIdentifier("paywall.buy")

                    if chosen == Purchases.yearly, let trial {
                        Text("\(trial), then \(purchases.product(chosen)?.displayPrice ?? "") a year. Cancel any time in Settings. We remind you 2 days before the trial ends.")
                            .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }

                    HStack(spacing: 18) {
                        Button("Restore") { Task { await purchases.restore(); if purchases.isPro { dismiss() } } }
                        Link("Terms", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                        Link("Privacy", destination: Links.privacy)
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                .padding(22)
            }
        }
        .task(id: chosen) {
            if let p = purchases.product(Purchases.yearly) { trial = await purchases.trialText(for: p) }
        }
    }

    private var buyTitle: String {
        if buying { return String(localized: "Please wait…") }
        if chosen == Purchases.yearly, trial != nil { return String(localized: "Start free trial") }
        return String(localized: "Continue")
    }

    private func perk(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).frame(width: 26).foregroundStyle(Theme.teal)
            Text(text).font(.subheadline)
        }
    }

    private func planRow(_ p: Product) -> some View {
        let isChosen = chosen == p.id
        return Button { chosen = p.id } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title(p)).font(.headline)
                        if p.id == Purchases.yearly {
                            Text("BEST VALUE").font(.caption2.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Theme.sun, in: Capsule()).foregroundStyle(.black)
                        }
                    }
                    Text(detail(p)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(p.displayPrice).font(.headline)
            }
            .padding(16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(isChosen ? Theme.teal : .white.opacity(0.1), lineWidth: isChosen ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("plan.\(p.id)")
    }

    private func title(_ p: Product) -> String {
        switch p.id {
        case Purchases.yearly: return String(localized: "Yearly")
        case Purchases.lifetime: return String(localized: "Lifetime")
        default: return String(localized: "Monthly")
        }
    }

    private func detail(_ p: Product) -> String {
        switch p.id {
        case Purchases.yearly:
            let perMonth = (p.price / 12).formatted(p.priceFormatStyle)
            return String(localized: "Just \(perMonth) a month, billed yearly")
        case Purchases.lifetime: return String(localized: "Pay once, keep Pro forever")
        default: return String(localized: "Billed monthly, cancel any time")
        }
    }
}

enum Links {
    static var privacy: URL {
        URL(string: Bundle.main.object(forInfoDictionaryKey: "PrivacyPolicyURL") as? String ?? "") ?? URL(string: "https://cleanorbit-app.web.app/privacy")!
    }
    static var support: URL {
        URL(string: Bundle.main.object(forInfoDictionaryKey: "SupportURL") as? String ?? "") ?? URL(string: "https://cleanorbit-app.web.app/support")!
    }
}
