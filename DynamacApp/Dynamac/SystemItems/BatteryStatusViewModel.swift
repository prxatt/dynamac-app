import Defaults
import Foundation

/// Mirrors power state for the notch UI and raises low-battery alerts.
@MainActor
final class BatteryStatusViewModel: ObservableObject {
    static let shared = BatteryStatusViewModel()

    @Published private(set) var levelBattery: Float = 0
    @Published private(set) var maxCapacity: Float = 0
    @Published private(set) var isPluggedIn = false
    @Published private(set) var isCharging = false
    @Published private(set) var isInLowPowerMode = false
    @Published private(set) var isInitial = true
    @Published private(set) var timeToFullCharge = 0
    @Published private(set) var statusText = ""
    @Published private(set) var lowBatteryAlert = false

    private let manager = BatteryActivityManager.shared
    private var observerID: Int?
    private var alertTask: Task<Void, Never>?
    private static let alertDuration: Duration = .milliseconds(3600)

    private init() {
        let info = manager.initializeBatteryInfo()
        levelBattery = info.currentCapacity
        maxCapacity = info.maxCapacity
        isPluggedIn = info.isPluggedIn
        isCharging = info.isCharging
        isInLowPowerMode = info.isInLowPowerMode
        timeToFullCharge = info.timeToFullCharge

        observerID = manager.addObserver { [weak self] event in
            Task { @MainActor in self?.apply(event) }
        }
    }

    deinit {
        if let observerID { BatteryActivityManager.shared.removeObserver(byId: observerID) }
    }

    private func apply(_ event: BatteryEvent) {
        isInitial = false
        switch event {
        case .powerSourceChanged(let plugged):
            let changed = plugged != isPluggedIn
            isPluggedIn = plugged
            if changed {
                statusText = plugged ? "Plugged In" : "Unplugged"
                expandNotch()
            }
        case .batteryLevelChanged(let level):
            let old = levelBattery
            levelBattery = level
            if !isPluggedIn, !isCharging, let threshold = LowBatteryThreshold.crossed(from: old, to: level) {
                raiseLowBatteryAlert(threshold: threshold, actual: level)
            }
        case .lowPowerModeChanged(let enabled):
            let changed = enabled != isInLowPowerMode
            isInLowPowerMode = enabled
            if changed {
                statusText = enabled ? "Low Power: On" : "Low Power: Off"
                expandNotch()
            }
        case .isChargingChanged(let charging):
            let changed = charging != isCharging
            isCharging = charging
            if changed {
                statusText = Self.chargingText(level: levelBattery, charging: charging)
                expandNotch()
            }
        case .timeToFullChargeChanged(let time):
            timeToFullCharge = time
        case .maxCapacityChanged(let capacity):
            maxCapacity = capacity
        case .error:
            break
        }
    }

    static func chargingText(level: Float, charging: Bool) -> String {
        if charging { return "Charging battery" }
        return level >= 100 ? "Full charge" : "Not charging"
    }

    private func raiseLowBatteryAlert(threshold: Int, actual: Float) {
        alertTask?.cancel()
        statusText = "Battery \(Int(actual.rounded()))%"
        lowBatteryAlert = true
        expandNotch()
        alertTask = Task { [weak self] in
            try? await Task.sleep(for: Self.alertDuration)
            guard !Task.isCancelled else { return }
            self?.lowBatteryAlert = false
        }
    }

    private func expandNotch() {
        // Expanding with nothing to show would blank the closed notch for a few seconds.
        guard Defaults[.showPowerStatusNotifications]
                || (Defaults[.collapsedLowBatteryAlert] && lowBatteryAlert) else { return }
        DynamacViewCoordinator.shared.toggleExpandingView(status: true, type: .battery)
    }
}
