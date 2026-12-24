//
//  WeekStartDay.swift
//  Dynamac — which weekday the seven-day Studio calendar row begins with.
//

import Defaults

enum WeekStartDay: String, CaseIterable, Identifiable, Defaults.Serializable {
    case sunday
    case monday

    var id: String { rawValue }

    var label: String {
        switch self {
        case .sunday: "Sunday"
        case .monday: "Monday"
        }
    }

    /// `Calendar` weekday index: 1 = Sunday ... 7 = Saturday.
    var calendarFirstWeekday: Int {
        switch self {
        case .sunday: 1
        case .monday: 2
        }
    }
}
