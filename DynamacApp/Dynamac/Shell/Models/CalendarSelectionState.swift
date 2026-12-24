//
//  CalendarSelectionState.swift
//  Dynamac — which calendars the Intent agenda reads.
//

import Defaults
import Foundation

enum CalendarSelectionState: Codable, Defaults.Serializable {
    /// Every calendar, including ones added later.
    case all
    /// Only the calendars with these identifiers.
    case selected(Set<String>)
}
