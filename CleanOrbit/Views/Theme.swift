import SwiftUI

enum Theme {
    static let deep = Color(red: 0.06, green: 0.10, blue: 0.27)
    static let violet = Color(red: 0.24, green: 0.13, blue: 0.52)
    static let teal = Color(red: 0.20, green: 0.90, blue: 0.80)
    static let sky = Color(red: 0.35, green: 0.70, blue: 1.00)
    static let sun = Color(red: 1.00, green: 0.72, blue: 0.35)

    static let orbit = LinearGradient(colors: [teal, sky], startPoint: .leading, endPoint: .trailing)
    static let space = LinearGradient(colors: [deep, violet], startPoint: .topLeading, endPoint: .bottomTrailing)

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

/// The app's space backdrop with a soft glow.
struct SpaceBackground: View {
    var body: some View {
        ZStack {
            Theme.space
            RadialGradient(colors: [Theme.teal.opacity(0.22), .clear], center: .top, startRadius: 10, endRadius: 420)
        }
        .ignoresSafeArea()
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(.white.opacity(0.08)))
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
            .background(Theme.orbit, in: Capsule())
            .foregroundStyle(Theme.deep)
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
            Circle().stroke(.white.opacity(0.10), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, usedFraction)))
                .stroke(Theme.orbit, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Circle()
                .trim(from: max(0, usedFraction - reclaimFraction), to: max(0.001, min(1, usedFraction)))
                .stroke(Theme.sun, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(.easeOut(duration: 0.8), value: usedFraction)
    }
}
