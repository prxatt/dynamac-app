import SwiftUI

/// The picture that follows the pointer while a shelf item is dragged out.
struct DragPreviewView: View {
    let icon: NSImage
    let name: String

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: icon)
                .resizable()
                .scaledToFit()
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            if !name.isEmpty {
                Text(name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.effectiveAccent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .frame(width: 105)
        .padding(4)
    }

    /// Pre-renders the preview at screen scale.
    @MainActor
    static func render(icon: NSImage, name: String) -> NSImage? {
        let renderer = ImageRenderer(content: DragPreviewView(icon: icon, name: name))
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        return renderer.nsImage
    }
}
