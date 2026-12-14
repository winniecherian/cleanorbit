import AppIntents

/// "Hey Siri, free up space with CleanOrbit."
struct OpenCleanOrbitIntent: AppIntent {
    static let title: LocalizedStringResource = "Clean my photos"
    static let description = IntentDescription("Opens CleanOrbit to see what you can free up.")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult { .result() }
}

struct CleanOrbitShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenCleanOrbitIntent(),
                    phrases: ["Clean my photos with \(.applicationName)",
                              "Free up space with \(.applicationName)"],
                    shortTitle: "Clean Photos",
                    systemImageName: "sparkles")
    }
}
