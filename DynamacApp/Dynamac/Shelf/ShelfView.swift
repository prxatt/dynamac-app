import Defaults
import SwiftUI
import UniformTypeIdentifiers

/// The Shelf tab: a Quick Share tile on the left, the persistent tray on the right.
struct ShelfView: View {
    @EnvironmentObject private var vm: DynamacViewModel
    @ObservedObject private var shelf = ShelfStateViewModel.shared

    static let dropTypes: [UTType] = [.fileURL, .url, .utf8PlainText, .plainText, .data]

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 12) {
                FileShareView()
                    .frame(width: proxy.size.height, height: proxy.size.height)
                ShelfTrayView()
            }
            .overlay(alignment: .bottom) {
                if let notice = shelf.notice {
                    Text(notice)
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(Color(red: 0.72, green: 0.16, blue: 0.12)))
                        .padding(.bottom, 8)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
            .animation(.smooth(duration: 0.25), value: shelf.notice)
        }
    }
}
