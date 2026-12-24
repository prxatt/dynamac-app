import Foundation

/// One snapshot of the power state.
struct BatteryInfo: Equatable {
    var isPluggedIn: Bool = false
    var isCharging: Bool = false
    var currentCapacity: Float = 0
    var maxCapacity: Float = 0
    var isInLowPowerMode: Bool = false
    /// Minutes until full, 0 when unknown.
    var timeToFullCharge: Int = 0
}

enum BatteryEvent: Equatable {
    case powerSourceChanged(isPluggedIn: Bool)
    case batteryLevelChanged(level: Float)
    case lowPowerModeChanged(isEnabled: Bool)
    case isChargingChanged(isCharging: Bool)
    case timeToFullChargeChanged(time: Int)
    case maxCapacityChanged(capacity: Float)
    case error(description: String)
}

extension BatteryInfo {
    /// One event per field that differs from `previous`; `nil` previous means first run, so all six fire.
    func events(since previous: BatteryInfo?) -> [BatteryEvent] {
        var events: [BatteryEvent] = []
        if previous?.isPluggedIn != isPluggedIn { events.append(.powerSourceChanged(isPluggedIn: isPluggedIn)) }
        if previous?.currentCapacity != currentCapacity { events.append(.batteryLevelChanged(level: currentCapacity)) }
        if previous?.isInLowPowerMode != isInLowPowerMode { events.append(.lowPowerModeChanged(isEnabled: isInLowPowerMode)) }
        if previous?.isCharging != isCharging { events.append(.isChargingChanged(isCharging: isCharging)) }
        if previous?.timeToFullCharge != timeToFullCharge { events.append(.timeToFullChargeChanged(time: timeToFullCharge)) }
        if previous?.maxCapacity != maxCapacity { events.append(.maxCapacityChanged(capacity: maxCapacity)) }
        return events
    }
}

enum LowBatteryThreshold {
    static let levels: [Float] = [20, 10, 5]

    /// The threshold crossed downward between two readings, if any (lowest crossed wins).
    static func crossed(from old: Float, to new: Float) -> Int? {
        levels.filter { old > $0 && new <= $0 }.min().map(Int.init)
    }
}
