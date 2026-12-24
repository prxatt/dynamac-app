import SwiftUI

/// Lays a square cover next to a block of text so the cover is exactly as tall as the text block: title, artist and
/// whatever controls are showing. It measures the text first and sizes the cover to match, so it also follows the
/// text as that grows, shrinks or animates. The first subview is the cover, the second the text.
struct CoverBesideText: Layout {
    var spacing: CGFloat = 24
    var minCover: CGFloat = 110
    var maxCover: CGFloat = 280
    var alignment: VerticalAlignment = .bottom

    private func measure(_ proposal: ProposedViewSize, _ subviews: Subviews) -> (cover: CGFloat, text: CGSize) {
        let available = proposal.width.map { max(0, $0 - spacing - minCover) }
        let text = subviews[1].sizeThatFits(ProposedViewSize(width: available, height: nil))
        return (min(maxCover, max(minCover, text.height)), text)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let m = measure(proposal, subviews)
        return CGSize(width: m.cover + spacing + m.text.width, height: max(m.cover, m.text.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let m = measure(ProposedViewSize(width: bounds.width, height: bounds.height), subviews)
        let height = max(m.cover, m.text.height)
        func y(for item: CGFloat) -> CGFloat {
            alignment == .center ? bounds.minY + (height - item) / 2 : bounds.minY + height - item
        }
        subviews[0].place(at: CGPoint(x: bounds.minX, y: y(for: m.cover)), anchor: .topLeading,
                          proposal: ProposedViewSize(width: m.cover, height: m.cover))
        subviews[1].place(at: CGPoint(x: bounds.minX + m.cover + spacing, y: y(for: m.text.height)), anchor: .topLeading,
                          proposal: ProposedViewSize(width: m.text.width, height: m.text.height))
    }
}
