import SwiftUI
import PhotosUI
import UserNotifications

struct MoreView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var purchases: Purchases

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if purchases.isPro {
                        Label("CleanOrbit Pro is active", systemImage: "crown.fill").foregroundStyle(Theme.sun)
                    } else {
                        Button { model.showPaywall = true } label: {
                            Label("Get CleanOrbit Pro", systemImage: "crown.fill")
                        }
                    }
                    Button { Task { await purchases.restore() } } label: { Label("Restore purchases", systemImage: "arrow.clockwise") }
                    Link(destination: URL(string: "https://apps.apple.com/account/subscriptions")!) {
                        Label("Manage or cancel subscription", systemImage: "creditcard")
                    }
                }
                Section("Tools") {
                    NavigationLink { ProtectPeopleView() } label: { Label("Protect People", systemImage: "person.crop.circle.badge.checkmark") }
                    NavigationLink { ICloudSaverView() } label: { Label("iCloud Bill Saver", systemImage: "icloud") }
                    NavigationLink { AppSpaceGuideView() } label: { Label("App Space Guide", systemImage: "square.grid.3x3") }
                }
                Section("Privacy") {
                    Label("Everything is checked on your iPhone", systemImage: "iphone")
                    Label("No account, no ads, no tracking", systemImage: "hand.raised.fill")
                    Label("Deleted items go to Recently Deleted. Empty it in Photos to free the space now.", systemImage: "clock.arrow.circlepath")
                    Link(destination: Links.privacy) { Label("Privacy policy", systemImage: "doc.text") }
                }
                Section("Help") {
                    Link(destination: Links.support) { Label("Contact support", systemImage: "envelope") }
                    Button(role: .destructive) {
                        AnalysisCache().clear()
                        Task { await model.scan() }
                    } label: { Label("Rescan everything from scratch", systemImage: "arrow.triangle.2.circlepath") }
                }
                Section {
                    Text("CleanOrbit \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") · by NeuralOrbitX")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(SpaceBackground())
            .navigationTitle("More")
        }
    }
}

// MARK: - Protect People

struct ProtectPeopleView: View {
    @EnvironmentObject var people: ProtectedPeopleStore
    @EnvironmentObject var purchases: Purchases
    @EnvironmentObject var model: AppModel
    @State private var picks: [PhotosPickerItem] = []
    @State private var name = ""
    @State private var askName = false
    @State private var working = false
    @State private var pendingImages: [CGImage] = []

    private var canAdd: Bool { purchases.isPro || people.people.isEmpty }

    var body: some View {
        List {
            Section {
                Text("Choose 1–5 clear photos of someone — your children, parents, partner. CleanOrbit will never suggest removing photos where it sees their face. Faces are matched on your iPhone and never uploaded.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Section("Protected") {
                if people.people.isEmpty {
                    Text("No one yet").foregroundStyle(.secondary)
                }
                ForEach(people.people) { p in
                    HStack(spacing: 12) {
                        if let d = p.thumbnail, let ui = UIImage(data: d) {
                            Image(uiImage: ui).resizable().scaledToFill().frame(width: 44, height: 44).clipShape(Circle())
                        } else {
                            Image(systemName: "person.crop.circle.fill").font(.largeTitle)
                        }
                        VStack(alignment: .leading) {
                            Text(p.name).font(.headline)
                            Text("\(p.prints.count) face samples").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { idx in
                    let gone = idx.map { people.people[$0] }
                    for p in gone { people.remove(p) }
                }
            }
            Section {
                if canAdd {
                    PhotosPicker(selection: $picks, maxSelectionCount: 5, matching: .images) {
                        Label(working ? String(localized: "Reading faces…") : String(localized: "Add a person"), systemImage: "plus.circle.fill")
                    }
                    .disabled(working)
                } else {
                    Button { model.showPaywall = true } label: { Label("Protect more people with Pro", systemImage: "crown.fill") }
                }
            } footer: {
                Text("Run a new scan after adding someone.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(SpaceBackground())
        .navigationTitle("Protect People")
        .onChange(of: picks) { _, items in
            guard !items.isEmpty else { return }
            working = true
            Task {
                var images: [CGImage] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let ui = UIImage(data: data), let cg = ui.cgImage { images.append(cg) }
                }
                pendingImages = images
                picks = []
                working = false
                askName = !images.isEmpty
            }
        }
        .alert("Who is this?", isPresented: $askName) {
            TextField("Name", text: $name)
            Button("Save") { save() }
            Button("Cancel", role: .cancel) { pendingImages = [] }
        }
    }

    private func save() {
        let images = pendingImages
        let personName = name.isEmpty ? String(localized: "Someone special") : name
        name = ""
        pendingImages = []
        working = true
        Task.detached(priority: .userInitiated) {
            let made = FaceMatcher.facePrints(from: images)
            let thumb = made.thumbnail.flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.7) }
            await MainActor.run {
                working = false
                if made.prints.isEmpty {
                    model.message = String(localized: "No clear face was found. Try photos where the face is large and well lit.")
                } else {
                    people.add(ProtectedPerson(name: personName, prints: made.prints, thumbnail: thumb))
                }
            }
        }
    }
}

// MARK: - iCloud Bill Saver

struct ICloudSaverView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("icloud.planGB") private var planGB = 200
    @AppStorage("icloud.usedGB") private var usedGB = 150.0
    @AppStorage("icloud.priceNow") private var priceNow = 0.0
    @AppStorage("icloud.priceSmaller") private var priceSmaller = 0.0

    private let plans = [50, 200, 2_000, 6_000, 12_000]

    private var freeableGB: Double { Double(model.report?.reclaimableBytes ?? 0) / 1_000_000_000 }
    private var afterGB: Double { max(0, usedGB - freeableGB) }
    private var smallerPlan: Int? { plans.filter { $0 < planGB && Double($0) >= afterGB }.min() }

    var body: some View {
        List {
            Section {
                Text("Your photos count against your iCloud plan. Cleaning up may let you move to a smaller, cheaper plan.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Section("Your iCloud") {
                Picker("Current plan", selection: $planGB) {
                    ForEach(plans, id: \.self) { Text(Self.label($0)).tag($0) }
                }
                VStack(alignment: .leading) {
                    Text("Space used: \(Int(usedGB)) GB")
                    Slider(value: $usedGB, in: 0...Double(planGB), step: 1)
                }
                Text("Find this in Settings → your name → iCloud.").font(.caption).foregroundStyle(.secondary)
            }
            Section("After cleaning") {
                LabeledContent("CleanOrbit can free", value: String(format: "%.1f GB", freeableGB))
                LabeledContent("You would use", value: String(format: "%.0f GB", afterGB))
                if let smaller = smallerPlan {
                    Label("You could fit in the \(Self.label(smaller)) plan and pay less every month.", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(Theme.accent)
                    Text("Change your plan in Settings → your name → iCloud → Manage Plan.").font(.caption).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Want to see the saving? Enter the monthly prices shown in Manage Plan:").font(.caption).foregroundStyle(.secondary)
                        LabeledContent("Your plan now") {
                            TextField("0", value: $priceNow, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 100)
                        }
                        LabeledContent("\(Self.label(smaller)) plan") {
                            TextField("0", value: $priceSmaller, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 100)
                        }
                        if priceNow > priceSmaller && priceSmaller > 0 {
                            Label("You'd save \((priceNow - priceSmaller) * 12, format: .number.precision(.fractionLength(0...2))) a year",
                                  systemImage: "banknote").foregroundStyle(Theme.sun).font(.headline)
                        }
                    }
                } else {
                    Text("Not enough yet to move to a smaller plan. Every bit you free still delays your next upgrade.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(SpaceBackground())
        .navigationTitle("iCloud Bill Saver")
        .onAppear { if usedGB > Double(planGB) { usedGB = Double(planGB) } }
    }

    static func label(_ gb: Int) -> String { gb >= 1_000 ? "\(gb / 1_000) TB" : "\(gb) GB" }
}

// MARK: - App Space Guide

struct AppSpaceGuideView: View {
    var body: some View {
        List {
            Section {
                Text("For your privacy, iOS does not let any app look inside other apps. So CleanOrbit can't clean apps for you — but here is the fastest way to do it yourself.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Section("See which apps are biggest") {
                step(1, String(localized: "Open Settings → General → iPhone Storage."))
                step(2, String(localized: "Wait for the list to load. The biggest apps are at the top."))
                step(3, String(localized: "Tap an app to see its size and its documents and data."))
            }
            Section("Free space without losing anything") {
                step(1, String(localized: "Turn on “Offload Unused Apps” at the top of iPhone Storage."))
                step(2, String(localized: "iOS removes apps you don't use but keeps their data. Tap the icon to bring one back."))
            }
            Section("WhatsApp uses lots of space") {
                step(1, String(localized: "In WhatsApp, open Settings → Storage and Data → Manage Storage."))
                step(2, String(localized: "Review large files and busy chats, and delete what you don't need."))
                step(3, String(localized: "Turn off “Save to Photos” in WhatsApp → Settings → Chats so forwards stop filling your camera roll."))
                step(4, String(localized: "Use CleanOrbit's WhatsApp Forwards to clear the ones already saved."))
            }
            Section("Other quick wins") {
                step(1, String(localized: "Safari: Settings → Apps → Safari → Clear History and Website Data."))
                step(2, String(localized: "Messages: Settings → Apps → Messages → Keep Messages → 1 Year."))
                step(3, String(localized: "Music, podcasts and streaming apps: delete downloaded episodes and songs you've finished."))
            }
            Section("Getting a new iPhone or selling this one?") {
                step(1, String(localized: "Clean up first with CleanOrbit, so your backup is smaller and faster."))
                step(2, String(localized: "Check your backup: Settings → your name → iCloud → iCloud Backup → Back Up Now."))
                step(3, String(localized: "Moving to a new iPhone? Hold it next to this one and follow Quick Start."))
                step(4, String(localized: "Selling or giving it away? Settings → General → Transfer or Reset iPhone → Erase All Content and Settings."))
            }
            Section {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                } label: { Label("Open Settings", systemImage: "gear") }
            }
        }
        .scrollContentBackground(.hidden)
        .background(SpaceBackground())
        .navigationTitle("App Space Guide")
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(.caption.bold()).frame(width: 22, height: 22)
                .background(Theme.accent.opacity(0.25), in: Circle())
            Text(text).font(.subheadline)
        }
    }
}

// MARK: - Freed card (shareable)

struct FreedCardView: View {
    let bytes: Int64
    var count: Int = 0
    @Environment(\.dismiss) private var dismiss
    @State private var rendered: Image?

    var body: some View {
        ZStack {
            SpaceBackground()
            VStack(spacing: 22) {
                card.frame(width: 320, height: 320)
                RecentlyDeletedTip().padding(.horizontal, 28)
                if let rendered {
                    ShareLink(item: rendered, preview: SharePreview("CleanOrbit", image: rendered)) {
                        Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).padding(.vertical, 14)
                            .background(Theme.ink, in: Capsule()).foregroundStyle(.white).fontWeight(.semibold)
                    }
                    .padding(.horizontal, 28)
                }
                Button("Done") { dismiss() }.foregroundStyle(.secondary)
            }
        }
        .presentationDetents([.large])
        .task {
            let r = ImageRenderer(content: card.frame(width: 1080 / 3, height: 1080 / 3))
            r.scale = 3
            if let ui = r.uiImage { rendered = Image(uiImage: ui) }
        }
    }

    private var card: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 32, style: .continuous).fill(Theme.accent)
            VStack(spacing: 10) {
                Image(systemName: "sparkles").font(.system(size: 40)).foregroundStyle(.white)
                Text("I just freed").font(.title3).foregroundStyle(.white.opacity(0.8))
                Text(ByteFormat.string(bytes)).font(.system(size: 52, weight: .bold, design: .rounded)).foregroundStyle(.white)
                Text("on my iPhone with CleanOrbit").font(.headline).foregroundStyle(.white)
                if count > 0 {
                    Text("\(count) photos and videos cleared").font(.subheadline).foregroundStyle(.white.opacity(0.8))
                }
                Text("No ads · No account · 100% on-device").font(.caption).foregroundStyle(.white.opacity(0.85))
            }
            .padding()
        }
    }
}

/// Deleting only moves items to Photos › Recently Deleted. This says how to free the space now.
struct RecentlyDeletedTip: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "info.circle.fill").font(.title3).foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 4) {
                Text("One last step to free the space").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Text("Deleted items are now in Recently Deleted. Open Photos, scroll to Utilities › Recently Deleted, tap Select, then Delete All. Otherwise iOS removes them after 30 days.")
                    .font(.footnote).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Reminds the person two days before a free trial ends, as the paywall promises.
enum TrialReminder {
    static func schedule(trialDays: Int) async {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted, trialDays > 2 else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Your CleanOrbit trial ends in 2 days")
        content.body = String(localized: "Keep Pro and do nothing, or cancel any time in Settings → your name → Subscriptions.")
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval((trialDays - 2) * 86_400), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: "trial-reminder", content: content, trigger: trigger))
    }

}
