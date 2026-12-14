import AppIntents
import Foundation

extension Notification.Name {
    static let openPendingCategory = Notification.Name("CleanOrbitOpenPendingCategory")
}

/// "Hey Siri, free up space with CleanOrbit."
struct OpenCleanOrbitIntent: AppIntent {
    static let title: LocalizedStringResource = "Clean my photos"
    static let description = IntentDescription("Opens CleanOrbit to see what you can free up.")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult { .result() }
}

enum CleanTarget: String, AppEnum {
    case screenshots, duplicates, similar, blurry, forwards, largeVideos, expiredScreenshots

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Clean-up"
    static let caseDisplayRepresentations: [CleanTarget: DisplayRepresentation] = [
        .screenshots: "screenshots",
        .duplicates: "duplicates",
        .similar: "similar photos",
        .blurry: "blurry photos",
        .forwards: "WhatsApp forwards",
        .largeVideos: "large videos",
        .expiredScreenshots: "expired screenshots",
    ]
}

/// "Hey Siri, clean my screenshots with CleanOrbit." Opens that category; nothing is deleted without you.
struct OpenCategoryIntent: AppIntent {
    static let title: LocalizedStringResource = "Clean a category"
    static let description = IntentDescription("Opens one CleanOrbit category so you can review it.")
    static let openAppWhenRun = true

    @Parameter(title: "Category") var target: CleanTarget

    func perform() async throws -> some IntentResult {
        SharedStore.pendingCategory = target.rawValue
        await MainActor.run { NotificationCenter.default.post(name: .openPendingCategory, object: nil) }
        return .result()
    }
}

struct CleanOrbitShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenCleanOrbitIntent(),
                    phrases: ["Clean my photos with \(.applicationName)",
                              "Free up space with \(.applicationName)"],
                    shortTitle: "Clean Photos",
                    systemImageName: "sparkles")
        AppShortcut(intent: OpenCategoryIntent(),
                    phrases: ["Clean my \(\.$target) with \(.applicationName)",
                              "Show my \(\.$target) in \(.applicationName)"],
                    shortTitle: "Clean a Category",
                    systemImageName: "square.grid.2x2")
    }
}
