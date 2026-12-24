import Foundation
import IOKit.ps

/// Watches power-source and low-power-mode changes and reports field-level change events.
final class BatteryActivityManager {
    static let shared = BatteryActivityManager()

    var onBatteryLevelChange: ((Float) -> Void)?
    var onMaxCapacityChange: ((Float) -> Void)?
    var onPowerModeChange: ((Bool) -> Void)?
    var onPowerSourceChange: ((Bool) -> Void)?
    var onChargingChange: ((Bool) -> Void)?
    var onTimeToFullChargeChange: ((Int) -> Void)?

    private var observers: [Int: (BatteryEvent) -> Void] = [:]
    private var nextObserverID = 0
    private var previous: BatteryInfo?
    private var powerSource: CFRunLoopSource?
    private var lowPowerToken: NSObjectProtocol?

    private var pending: [BatteryEvent] = []
    private var draining = false
    private static let deliveryGap: Duration = .seconds(1)

    private init() {
        startMonitoring()
    }

    deinit {
        if let powerSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSource, .defaultMode) }
        if let lowPowerToken { NotificationCenter.default.removeObserver(lowPowerToken) }
    }

    // MARK: Observers

    @discardableResult
    func addObserver(_ observer: @escaping (BatteryEvent) -> Void) -> Int {
        let id = nextObserverID
        nextObserverID += 1
        observers[id] = observer
        return id
    }

    func removeObserver(byId id: Int) {
        observers[id] = nil
    }

    // MARK: Reading

    func initializeBatteryInfo() -> BatteryInfo {
        Self.readInfo()
    }

    private static func readInfo() -> BatteryInfo {
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else { return BatteryInfo(isInLowPowerMode: lowPower) }

        for source in list {
            guard let description = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any],
                  let current = number(description[kIOPSCurrentCapacityKey]),
                  let maximum = number(description[kIOPSMaxCapacityKey]),
                  let charging = description[kIOPSIsChargingKey] as? Bool
            else { continue }

            let providing = IOPSGetProvidingPowerSourceType(snapshot)?.takeUnretainedValue() as String?
            let stateIsAC = (description[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let onAC = providing == kIOPSACPowerValue
                || IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() != nil
                || stateIsAC

            let minutes = number(description[kIOPSTimeToFullChargeKey]).map { max(0, Int($0)) } ?? 0
            return BatteryInfo(
                isPluggedIn: onAC,
                isCharging: charging,
                currentCapacity: current,
                maxCapacity: maximum,
                isInLowPowerMode: lowPower,
                timeToFullCharge: minutes
            )
        }
        return BatteryInfo(isInLowPowerMode: lowPower)
    }

    private static func number(_ value: Any?) -> Float? {
        if let n = value as? NSNumber { return n.floatValue }
        return nil
    }

    // MARK: Monitoring

    private func startMonitoring() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            Unmanaged<BatteryActivityManager>.fromOpaque(ctx).takeUnretainedValue().refresh()
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            powerSource = source
        }
        lowPowerToken = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }

        DispatchQueue.main.async { [weak self] in self?.refresh() }
    }

    private func refresh() {
        let info = Self.readInfo()
        let events = info.events(since: previous)
        previous = info
        guard !events.isEmpty else { return }

        for event in events {
            switch event {
            case .batteryLevelChanged(let level): onBatteryLevelChange?(level)
            case .maxCapacityChanged(let capacity): onMaxCapacityChange?(capacity)
            case .lowPowerModeChanged(let enabled): onPowerModeChange?(enabled)
            case .powerSourceChanged(let plugged): onPowerSourceChange?(plugged)
            case .isChargingChanged(let charging): onChargingChange?(charging)
            case .timeToFullChargeChanged(let time): onTimeToFullChargeChange?(time)
            case .error: break
            }
        }
        pending.append(contentsOf: events)
        drainIfNeeded()
    }

    /// Hands events to observers one per second so notch animations never stack.
    private func drainIfNeeded() {
        guard !draining else { return }
        draining = true
        Task { @MainActor [weak self] in
            var first = true
            while let self, !self.pending.isEmpty {
                if !first { try? await Task.sleep(for: Self.deliveryGap) }
                first = false
                guard !self.pending.isEmpty else { break }
                let event = self.pending.removeFirst()
                for observer in self.observers.values { observer(event) }
            }
            self?.draining = false
        }
    }
}
