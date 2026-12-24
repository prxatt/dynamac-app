//
//  PhysicalNotchPlug.swift
//  Dynamac
//
//  Opaque black fill for the camera housing only — never larger than the system notch.
//

import SwiftUI

/// Solid black plug masked to the physical notch outline.
struct PhysicalNotchPlug: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        Rectangle()
            .fill(Color.black)
            .frame(width: max(1, width), height: max(1, height))
            .mask {
                NotchShape(
                    topCornerRadius: cornerRadiusInsets.closed.top,
                    bottomCornerRadius: min(cornerRadiusInsets.closed.bottom, height * 0.55)
                )
            }
    }
}
