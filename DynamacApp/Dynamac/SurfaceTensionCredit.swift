import SwiftUI

/// A quiet maker credit. Shows the Surface Tension mark only once an approved asset is named in DynamacBrand.
struct SurfaceTensionCredit: View {
    var showsSourceLine = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: 8) {
            if let asset = DynamacBrand.makerLogoAsset, NSImage(named: asset) != nil {
                Image(asset).resizable().renderingMode(.template).scaledToFit().frame(height: 14).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(DynamacBrand.makerLine).font(.system(size: 11, weight: .medium))
                if showsSourceLine {
                    Text("Free to use. Built to be used every day.").font(.system(size: 10)).opacity(0.75)
                }
            }
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
    }
}
