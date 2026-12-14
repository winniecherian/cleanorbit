import SwiftUI

/// A photo or video thumbnail loaded from the library on demand.
struct Thumbnail: View {
    let id: String
    var side: CGFloat = 110
    var item: MediaItem?

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if DemoData.isDemoID(id) {
                LinearGradient(colors: demoColors, startPoint: .topLeading, endPoint: .bottomTrailing)
            } else {
                Rectangle().fill(.white.opacity(0.06))
                ProgressView().tint(.white.opacity(0.5))
            }
        }
        .frame(width: side, height: side)
        .clipped()
        .overlay(alignment: .bottomTrailing) {
            if let item, item.isVideo {
                Text(Self.duration(item.duration))
                    .font(.caption2.weight(.semibold)).monospacedDigit()
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(.black.opacity(0.55), in: Capsule())
                    .foregroundStyle(.white)
                    .padding(4)
            }
        }
        .task(id: id) {
            guard image == nil, !DemoData.isDemoID(id) else { return }
            image = await PhotoLibrary.thumbnail(for: id, side: side)
        }
    }

    private var demoColors: [Color] {
        let palettes: [[Color]] = [[.orange, .pink], [.teal, .blue], [.purple, .indigo], [.green, .mint], [.yellow, .orange]]
        return palettes[Int(id.utf8.reduce(UInt32(0)) { $0 &+ UInt32($1) } % UInt32(palettes.count))]
    }

    static func duration(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}
