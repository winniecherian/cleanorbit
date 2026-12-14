import Foundation
import StoreKit

/// CleanOrbit Pro: monthly, yearly (with free trial) or lifetime. Prices come from the App Store,
/// so every country sees its own local price.
@MainActor
final class Purchases: ObservableObject {
    static let monthly = "cleanorbit.pro.monthly"
    static let yearly = "cleanorbit.pro.yearly"
    static let lifetime = "cleanorbit.pro.lifetime"
    static let all = [yearly, lifetime, monthly]

    @Published private(set) var products: [Product] = []
    @Published private(set) var isPro = false
    @Published private(set) var activePlan: String?
    @Published var lastError: String?
    @Published private(set) var loading = false

    private var updates: Task<Void, Never>?

    init() {
        if ProcessInfo.processInfo.arguments.contains("-uitestPro") { isPro = true }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refresh()
            }
        }
        Task { await load() }
    }

    func product(_ id: String) -> Product? { products.first { $0.id == id } }

    func load() async {
        loading = true
        defer { loading = false }
        do {
            let list = try await Product.products(for: Self.all)
            products = list.sorted { Self.all.firstIndex(of: $0.id) ?? 9 < Self.all.firstIndex(of: $1.id) ?? 9 }
        } catch {
            lastError = error.localizedDescription
        }
        await refresh()
    }

    func refresh() async {
        var pro = ProcessInfo.processInfo.arguments.contains("-uitestPro")
        var plan: String?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.revocationDate == nil else { continue }
            if Self.all.contains(t.productID) { pro = true; plan = t.productID }
        }
        isPro = pro
        activePlan = plan
    }

    @discardableResult
    func buy(_ product: Product) async -> Bool {
        let trialDays = await freeTrialDays(product)
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let t) = verification {
                    await t.finish()
                    await refresh()
                    if let trialDays { await TrialReminder.schedule(trialDays: trialDays) }
                    return true
                }
                lastError = String(localized: "The App Store could not verify this purchase.")
            case .pending, .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            lastError = error.localizedDescription
        }
        return false
    }

    func restore() async {
        do { try await AppStore.sync() } catch { lastError = error.localizedDescription }
        await refresh()
    }

    private func freeTrialDays(_ product: Product) async -> Int? {
        guard let sub = product.subscription, let offer = sub.introductoryOffer, offer.paymentMode == .freeTrial,
              await sub.isEligibleForIntroOffer else { return nil }
        switch offer.period.unit {
        case .day: return offer.period.value
        case .week: return offer.period.value * 7
        case .month: return offer.period.value * 30
        default: return nil
        }
    }

    /// "7-day free trial" text when the person can still get the trial.
    func trialText(for product: Product) async -> String? {
        guard let sub = product.subscription, let offer = sub.introductoryOffer, offer.paymentMode == .freeTrial,
              await sub.isEligibleForIntroOffer else { return nil }
        let p = offer.period
        let unit: String
        switch p.unit {
        case .day: unit = p.value == 1 ? String(localized: "day") : String(localized: "days")
        case .week: unit = p.value == 1 ? String(localized: "week") : String(localized: "weeks")
        case .month: unit = p.value == 1 ? String(localized: "month") : String(localized: "months")
        case .year: unit = p.value == 1 ? String(localized: "year") : String(localized: "years")
        @unknown default: unit = ""
        }
        let count = p.unit == .week && p.value == 1 ? 7 : p.value
        let shownUnit = p.unit == .week && p.value == 1 ? String(localized: "days") : unit
        return String(localized: "\(count)-\(shownUnit) free trial")
    }
}
