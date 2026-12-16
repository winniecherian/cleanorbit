import SwiftUI

/// "Porcelain" look: soft grey ground, white cards, ink text, one cobalt accent.
enum Theme {
    static let ground = Color(red: 0.957, green: 0.961, blue: 0.969)      // #F4F5F7
    static let surface = Color.white
    static let ink = Color(red: 0.078, green: 0.086, blue: 0.110)         // #14161C
    static let muted = Color(red: 0.357, green: 0.380, blue: 0.439)       // #5B6170
    static let accent = Color(red: 0.184, green: 0.357, blue: 1.0)        // #2F5BFF
    static let accentSoft = Color(red: 0.918, green: 0.941, blue: 1.0)    // #EAF0FF
    static let onAccent = Color.white
    static let track = Color(red: 0.886, green: 0.902, blue: 0.937)       // #E2E6EF
    static let reclaim = Color(red: 0.608, green: 0.690, blue: 1.0)       // #9BB0FF, the part you can free
    static let sun = Color(red: 0.96, green: 0.65, blue: 0.14)            // badges only
    static let accentFill = accent

    static func color(for c: CleanCategory) -> Color {
        switch c {
        case .duplicates: return .pink
        case .similar: return .purple
        case .blurry: return .orange
        case .screenshots: return .blue
        case .expiredScreenshots: return .cyan
        case .forwards: return .green
        case .largeVideos: return .red
        case .screenRecordings: return .indigo
        case .livePhotos: return .yellow
        case .bursts: return .teal
        }
    }
}

/// The app's plain light backdrop.
struct SpaceBackground: View {
    var body: some View { Theme.ground.ignoresSafeArea() }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Theme.ink.opacity(0.06), radius: 2, y: 1)
    }
}

struct PrimaryButton: View {
    let title: String
    var symbol: String?
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title).fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Theme.ink, in: Capsule())
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }
}

/// Used / free storage ring.
struct StorageRing: View {
    let usedFraction: Double
    let reclaimFraction: Double
    var lineWidth: CGFloat = 16

    var body: some View {
        ZStack {
            Circle().stroke(Theme.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, usedFraction)))
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Circle()
                .trim(from: max(0, usedFraction - reclaimFraction), to: max(0.001, min(1, usedFraction)))
                .stroke(Theme.reclaim, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(.easeOut(duration: 0.8), value: usedFraction)
    }
}
