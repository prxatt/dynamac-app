import AppKit
import Defaults
import Sparkle
import SwiftUI

struct SettingsView: View {
    @State private var selectedTab = "Everyday"
    @Default(.dynamacGlassStyle) private var glassStyle
    private let updaterController: SPUStandardUpdaterController?

    init(updaterController: SPUStandardUpdaterController? = nil) {
        self.updaterController = updaterController
    }

    private let pages: [(String, String)] = [
        ("Everyday", "switch.2"), ("Appearance", "circle.lefthalf.filled"),
        ("Planning", "calendar"), ("Connections", "point.3.connected.trianglepath.dotted"),
        ("Advanced", "slider.horizontal.3"), ("About", "info.circle")
    ]

    private var subtitle: String {
        switch selectedTab {
        case "Everyday": return "The essentials, within reach."
        case "Appearance": return "Choose the surface that feels right on your Mac."
        case "Planning": return "Choose the calendars and to-dos you want to see."
        case "Connections": return "Bring your agents into the notch."
        case "Advanced": return "Fine-tune when you need to."
        default: return "Free to use, made for your Mac."
        }
    }

    /// Text sits on a mostly solid base with only a hint of glass over it. A fully see-through window turned
    /// unreadable when the wallpaper behind it clashed with the chosen glass style.
    private var settingsBase: some View {
        ZStack {
            (glassStyle == .liquidLight ? Color(red: 0.95, green: 0.955, blue: 0.97) : Color(red: 0.075, green: 0.09, blue: 0.12))
            DynamacGlassBackground(style: glassStyle, cornerRadius: 0).opacity(0.28)
        }
        .ignoresSafeArea()
    }

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    Image("DynamacBrand")
                        .resizable().frame(width: 32, height: 32)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("DynaMac").font(.system(size: 15, weight: .bold))
                        Text("Settings").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 20)
                List(selection: $selectedTab) {
                    ForEach(pages, id: \.0) { page in
                        NavigationLink(value: page.0) {
                            Label(page.0, systemImage: page.1)
                                .font(.system(size: 13, weight: .medium))
                                .padding(.vertical, 4)
                        }
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
            }
            .navigationSplitViewColumnWidth(180)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(selectedTab).font(.system(size: 28, weight: .semibold)).tracking(-0.6)
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .padding(24)
                Group {
                    switch selectedTab {
                    case "Appearance": AppearanceSettings()
                    case "Planning": CalendarSettings(simple: true)
                    case "Connections": ConnectionSettings()
                    case "Advanced": AdvancedSettings()
                    case "About": AboutSettings()
                    default: EverydaySettings()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                // A fresh scroll view per page: a page opens at its top, never at the offset the last one was left at.
                .id(selectedTab)
            }
        }
        .navigationTitle("Settings")
        .navigationSplitViewStyle(.balanced)
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .tint(DynamacPalette.cobalt)
        .background { settingsBase }
        .preferredColorScheme(DynamacGlass.preferredScheme(for: glassStyle))
        .frame(minWidth: 640, idealWidth: 700, minHeight: 500, idealHeight: 600)
    }
}
