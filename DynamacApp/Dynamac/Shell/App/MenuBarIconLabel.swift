//
//  MenuBarIconLabel.swift
//  Dynamac — the menu-bar glyph.
//

import AppKit
import SwiftUI

/// Template glyph, with an SF Symbol fallback so the item never becomes an empty target.
struct MenuBarIconLabel: View {
    var body: some View {
        Group {
            if NSImage(named: "DynamacMenuBar") != nil {
                Image("DynamacMenuBar")
                    .renderingMode(.template)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 18, height: 18)
            } else {
                Image(systemName: "macbook")
                    .symbolRenderingMode(.hierarchical)
            }
        }
        .accessibilityLabel("\(DynamacBrand.name) by \(DynamacBrand.company)")
    }
}
