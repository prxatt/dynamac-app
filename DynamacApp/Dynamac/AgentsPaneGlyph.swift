import SwiftUI

/// "Give Now Playing the whole card": a small window whose right pane (the agents) is shaded, with a chevron
/// pointing into it. On hover the pane narrows toward the edge and the chevron follows, previewing the fold.
struct AgentsPaneGlyph: View {
    /// 0 is the resting split; 1 is the pane folded to a sliver.
    var fold: CGFloat = 0
    var lineWidth: CGFloat = 1.1

    var body: some View {
        Canvas { context, size in
            let inset = lineWidth / 2
            let frame = CGRect(x: inset, y: inset, width: size.width - lineWidth, height: size.height - lineWidth)
            let outline = Path(roundedRect: frame, cornerRadius: size.height * 0.3, style: .continuous)
            let ink = Color.primary

            // Agents pane: a shaded slab on the right that narrows as it folds.
            let paneStart = frame.minX + frame.width * (0.62 + 0.26 * fold)
            var pane = context
            pane.clip(to: outline)
            pane.fill(Path(CGRect(x: paneStart, y: frame.minY, width: frame.maxX - paneStart + inset, height: frame.height)),
                      with: .color(ink.opacity(0.28)))

            context.stroke(outline, with: .color(ink.opacity(0.9)), lineWidth: lineWidth)

            // Chevron into the pane, easing right as it folds.
            let cx = paneStart + (frame.maxX - paneStart) / 2 + fold * 0.6
            let cy = frame.midY
            var chevron = Path()
            chevron.move(to: CGPoint(x: cx - 1.3, y: cy - 2.1))
            chevron.addLine(to: CGPoint(x: cx + 0.9, y: cy))
            chevron.addLine(to: CGPoint(x: cx - 1.3, y: cy + 2.1))
            context.stroke(chevron, with: .color(ink), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
        .aspectRatio(14.0 / 10.0, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The button around it: a quiet hover plate and a press dip.
struct AgentsPaneButton: View {
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            AgentsPaneGlyph(fold: hovering ? 0.8 : 0)
                .frame(width: 14, height: 10)
                .frame(width: 24, height: 22)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.primary.opacity(hovering ? 0.12 : 0)))
        }
        .buttonStyle(DynamacPressStyle(scale: 0.92))
        .onHover { inside in
            withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8)) { hovering = inside }
        }
        .accessibilityLabel("Show Now Playing only")
        .help("Give Now Playing the whole card. Agents move beside Settings.")
    }
}
