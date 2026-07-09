import SwiftUI
import MemManagerKit

/// Battery panel: charge + charging state up top, then health/cycles and electrical detail.
/// Hidden entirely (replaced with an explainer) when the machine has no internal battery.
struct BatteryView: View {
    @ObservedObject var monitor: BatteryMonitor

    private var b: BatterySnapshot { monitor.snapshot }

    var body: some View {
        Group {
            if b.isPresent {
                present
            } else {
                absent
            }
        }
        .navigationTitle("Battery")
        // .task, not .onAppear — activate()'s @Published writes must not run inside the
        // sidebar click's NSTableView delegate callback (reentrancy assert on recent macOS).
        .task { if !Task.isCancelled { monitor.activate() } }
        .onDisappear { monitor.deactivate() }
    }

    // MARK: - Battery present

    private var present: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                Gauge(value: Double(b.percent), in: 0...100) {
                    Text("Charge")
                } currentValueLabel: {
                    Text("\(b.percent)%")
                }
                .gaugeStyle(.linearCapacity)
                .tint(chargeTint)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3),
                          spacing: 10) {
                    if let h = b.healthPercent {
                        StatCard(title: "Health (raw)", value: "\(h)%",
                                 caption: b.condition ?? "capacity vs. design",
                                 tint: h >= 80 ? .green : h >= 60 ? .yellow : .orange)
                    }
                    if let c = b.cycleCount {
                        StatCard(title: "Cycle Count", value: "\(c)")
                    }
                    StatCard(title: "Power Source",
                             value: b.isACPowered ? "AC" : "Battery",
                             caption: chargingCaption)
                    if let fcc = b.fullChargeCapacity, let design = b.designCapacity {
                        StatCard(title: "Full Charge", value: "\(fcc) mAh",
                                 caption: "design \(design) mAh")
                    }
                    if let t = b.temperature {
                        StatCard(title: "Temperature", value: String(format: "%.1f°C", t))
                    }
                    if let v = b.voltage {
                        StatCard(title: "Voltage", value: String(format: "%.2f V", v),
                                 caption: b.amperage.map { "\($0) mA" })
                    }
                }

                if b.lowPowerMode {
                    Label("Low Power Mode is on", systemImage: "bolt.badge.a")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }

                Text("Health is a raw capacity-vs-design figure and may differ by a few points from System Settings, which smooths the value. MemManager reads battery data only — it does not change power settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(b.isCharging ? "Charging" : (b.isACPowered ? "Plugged In" : "On Battery"))
                    .font(.subheadline).foregroundStyle(.secondary)
                Text("\(b.percent)%")
                    .font(.system(size: 40, weight: .semibold)).monospacedDigit()
            }
            Spacer()
            if let remaining = timeRemainingText {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(b.isCharging ? "Until Full" : "Remaining")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text(remaining)
                        .font(.title2.weight(.semibold).monospacedDigit())
                }
            }
        }
    }

    private var chargingCaption: String {
        if b.isCharging { return "charging" }
        if b.isACPowered { return "not charging" }
        return "discharging"
    }

    private var chargeTint: Color {
        if b.isCharging || b.isACPowered { return .green }
        return b.percent <= 20 ? .red : b.percent <= 40 ? .yellow : .green
    }

    private var timeRemainingText: String? {
        let minutes = b.isCharging ? b.timeToFull : b.timeToEmpty
        guard let minutes else { return nil }
        return "\(minutes / 60)h \(minutes % 60)m"
    }

    // MARK: - No battery

    private var absent: some View {
        VStack(spacing: 10) {
            Image(systemName: "powerplug")
                .font(.system(size: 42))
                .foregroundStyle(.secondary)
            Text("No Battery Detected")
                .font(.title3.weight(.semibold))
            Text(b.lowPowerMode
                 ? "This Mac has no internal battery. Low Power Mode is currently on."
                 : "This Mac has no internal battery (desktop or display-connected).")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
    }
}
