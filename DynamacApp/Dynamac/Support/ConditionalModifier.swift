import SwiftUI

extension View {
    /// Applies `transform` only while `condition` holds. Flipping the condition
    /// changes the view's structural identity, so avoid it around stateful content.
    @ViewBuilder
    func conditionalModifier<Content: View>(_ condition: Bool, transform: (Self) -> Content) -> some View {
        if condition {
            transform(self)
        } else {
            self
        }
    }
}
