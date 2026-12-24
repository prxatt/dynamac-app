import Foundation

struct TabModel: Identifiable, Hashable {
    let id: String
    let label: String
    let icon: String
    let view: NotchViews
}
