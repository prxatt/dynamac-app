import AppKit
import SwiftUI

/// One calendar or reminder list with its colour dot, title and an optional kind pill.
struct CalendarSelectionRow: View {
    let calendar: CalendarModel
    let isEnabled: Bool
    @ObservedObject private var manager = CalendarManager.shared

    private var kind: String? {
        calendar.isHolidayCalendar ? "Holidays" : calendar.isBirthdayCalendar ? "Birthdays" : nil
    }

    /// The calendar colour moved about 14% toward white so switches stay readable on glass.
    private var tint: Color {
        let base = calendar.color.usingColorSpace(.sRGB) ?? calendar.color
        return Color(nsColor: base.blended(withFraction: 0.14, of: .white) ?? base)
    }

    private var isSelected: Binding<Bool> {
        Binding(
            get: { manager.getCalendarSelected(calendar) },
            set: { selected in
                Task { await manager.setCalendarSelected(calendar, isSelected: selected) }
            })
    }

    var body: some View {
        Toggle(isOn: isSelected) {
            HStack(spacing: 8) {
                Circle().fill(Color(nsColor: calendar.color)).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(calendar.title).font(.system(size: 13))
                if let kind { SettingsBadge(kind) }
            }
        }
        .tint(tint)
        .disabled(!isEnabled)
    }
}
