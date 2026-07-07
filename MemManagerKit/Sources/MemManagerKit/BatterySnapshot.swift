import Foundation

/// An immutable view of battery state at one instant. All health/capacity fields are
/// optional because they come from the `AppleSmartBattery` IORegistry, which may not
/// expose every key (and exposes none on a machine with no battery).
///
/// Health is computed as `AppleRawMaxCapacity / DesignCapacity` — the portable basis
/// (on Intel `MaxCapacity` is also mAh, but on Apple Silicon it degenerates to ~100).
/// It is a *raw* figure and will not bit-match System Settings' "Maximum Capacity",
/// which applies a rolling average plus a small software buffer.
public struct BatterySnapshot: Sendable, Equatable {
    /// False on desktops / machines with no internal battery — callers should hide UI.
    public let isPresent: Bool

    public let percent: Int              // 0...100
    public let isCharging: Bool
    public let isACPowered: Bool
    public let timeToEmpty: Int?         // minutes; nil when calculating or on AC
    public let timeToFull: Int?          // minutes; nil unless charging

    // From AppleSmartBattery IORegistry (best-effort, Intel-reliable):
    public let cycleCount: Int?
    public let designCapacity: Int?      // mAh
    public let fullChargeCapacity: Int?  // mAh (AppleRawMaxCapacity, else MaxCapacity)
    public let healthPercent: Int?       // round(FCC / design * 100)
    public let temperature: Double?      // °C
    public let voltage: Double?          // V
    public let amperage: Int?            // mA, signed (– = discharging)
    public let condition: String?        // "Good" / "Fair" / "Poor" (Intel)

    public let lowPowerMode: Bool        // ProcessInfo.isLowPowerModeEnabled

    /// The empty reading for machines with no battery.
    public static let absent = BatterySnapshot(
        isPresent: false, percent: 0, isCharging: false, isACPowered: true,
        timeToEmpty: nil, timeToFull: nil, cycleCount: nil, designCapacity: nil,
        fullChargeCapacity: nil, healthPercent: nil, temperature: nil, voltage: nil,
        amperage: nil, condition: nil, lowPowerMode: false)

    public init(
        isPresent: Bool, percent: Int, isCharging: Bool, isACPowered: Bool,
        timeToEmpty: Int?, timeToFull: Int?, cycleCount: Int?, designCapacity: Int?,
        fullChargeCapacity: Int?, healthPercent: Int?, temperature: Double?,
        voltage: Double?, amperage: Int?, condition: String?, lowPowerMode: Bool
    ) {
        self.isPresent = isPresent
        self.percent = percent
        self.isCharging = isCharging
        self.isACPowered = isACPowered
        self.timeToEmpty = timeToEmpty
        self.timeToFull = timeToFull
        self.cycleCount = cycleCount
        self.designCapacity = designCapacity
        self.fullChargeCapacity = fullChargeCapacity
        self.healthPercent = healthPercent
        self.temperature = temperature
        self.voltage = voltage
        self.amperage = amperage
        self.condition = condition
        self.lowPowerMode = lowPowerMode
    }
}
