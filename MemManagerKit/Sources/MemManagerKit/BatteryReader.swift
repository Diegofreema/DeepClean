import Foundation
import IOKit
import IOKit.ps

/// Reads battery state from two sources, following Apple's guidance for Intel Macs:
///   • live level/charging/time      → IOKit Power Sources (`IOPS…`)
///   • cycles/capacity/health/temp   → `AppleSmartBattery` IORegistry
///
/// No entitlement or TCC prompt is required for a non-sandboxed Developer-ID app.
/// `IOPMCopyBatteryInfo` is deliberately not used — it is unsupported on Intel.
public struct BatteryReader: Sendable {
    public init() {}

    public func snapshot() -> BatterySnapshot {
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        guard let ps = powerSourceDescription() else {
            // No internal battery (desktop) — still report Low Power Mode state.
            return BatterySnapshot(
                isPresent: false, percent: 0, isCharging: false, isACPowered: true,
                timeToEmpty: nil, timeToFull: nil, cycleCount: nil, designCapacity: nil,
                fullChargeCapacity: nil, healthPercent: nil, temperature: nil,
                voltage: nil, amperage: nil, condition: nil, lowPowerMode: lowPower)
        }

        let current = ps[kIOPSCurrentCapacityKey] as? Int ?? 0
        let max = ps[kIOPSMaxCapacityKey] as? Int ?? 100
        let percent = max > 0 ? Int((Double(current) / Double(max) * 100).rounded()) : current
        let charging = ps[kIOPSIsChargingKey] as? Bool ?? false
        let acPowered = (ps[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
        let condition = ps[kIOPSBatteryHealthKey] as? String

        // -1 means "still calculating"; only meaningful in the matching charge direction.
        func minutes(_ key: String) -> Int? {
            guard let v = ps[key] as? Int, v >= 0 else { return nil }
            return v
        }

        let smart = smartBatteryProperties()
        let design = smart?["DesignCapacity"] as? Int
        // Portable full-charge capacity: AppleRawMaxCapacity on both archs; MaxCapacity is
        // true mAh only on Intel, so use it merely as a fallback.
        let fcc = (smart?["AppleRawMaxCapacity"] as? Int) ?? (smart?["MaxCapacity"] as? Int)
        var health: Int?
        if let design, design > 0, let fcc {
            health = Int((Double(fcc) / Double(design) * 100).rounded())
        }
        let temp = (smart?["Temperature"] as? Int).map { Double($0) / 100.0 }
        let volt = (smart?["Voltage"] as? Int).map { Double($0) / 1000.0 }

        return BatterySnapshot(
            isPresent: true,
            percent: percent,
            isCharging: charging,
            isACPowered: acPowered,
            timeToEmpty: charging ? nil : minutes(kIOPSTimeToEmptyKey),
            timeToFull: charging ? minutes(kIOPSTimeToFullChargeKey) : nil,
            cycleCount: smart?["CycleCount"] as? Int,
            designCapacity: design,
            fullChargeCapacity: fcc,
            healthPercent: health,
            temperature: temp,
            voltage: volt,
            amperage: smart?["Amperage"] as? Int,
            condition: condition,
            lowPowerMode: lowPower)
    }

    // MARK: - IOKit Power Sources (live state)

    /// The description dictionary of the internal battery, or nil if there is none.
    private func powerSourceDescription() -> [String: Any]? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }

        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(blob, source)?
                    .takeUnretainedValue() as? [String: Any] else { continue }
            if desc[kIOPSTypeKey] as? String == kIOPSInternalBatteryType {
                return desc
            }
        }
        return nil
    }

    // MARK: - AppleSmartBattery IORegistry (health / cycles / temperature)

    private func smartBatteryProperties() -> [String: Any]? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault,
                                                  IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0)
                == KERN_SUCCESS,
              let dict = props?.takeRetainedValue() as? [String: Any] else { return nil }
        return dict
    }
}
