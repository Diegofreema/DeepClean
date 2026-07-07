import SwiftUI
import MemManagerKit

/// Per-app energy panel: same-user processes ranked by Energy Impact, computed with macOS's
/// own per-model coefficients. The disclaimer is always visible — honest about what it omits.
struct EnergyView: View {
    @ObservedObject var monitor: EnergyMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Table(monitor.processes) {
                TableColumn("Process") { p in
                    Text(p.name).lineLimit(1)
                }
                TableColumn("CPU") { p in
                    Text(String(format: "%.0f%%", p.cpuCores * 100))
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                .width(60)
                TableColumn("Wakeups/s") { p in
                    Text(String(format: "%.0f", p.wakeupsPerSecond))
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                .width(90)
                TableColumn("Energy Impact") { p in
                    HStack(spacing: 8) {
                        ProgressView(value: min(1, p.energyImpact / maxScore))
                            .frame(width: 60)
                        Text(String(format: "%.1f", p.energyImpact))
                            .monospacedDigit()
                    }
                }
                .width(180)
            }
            .overlay {
                if monitor.warmingUp && monitor.processes.isEmpty {
                    ProgressView("Measuring…")
                }
            }

            disclaimer
        }
        .navigationTitle("Energy")
        .onAppear { monitor.activate() }
        .onDisappear { monitor.deactivate() }
    }

    private var maxScore: Double {
        max(1, monitor.processes.first?.energyImpact ?? 1)
    }

    private var disclaimer: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
            Text("Energy Impact uses macOS’s own per-model energy coefficients (CPU weighted by QoS, wakeups, and disk I/O) on Activity Monitor’s scale. It omits per-process network (which needs elevated privileges) and covers your own apps only, so it can differ slightly from Activity Monitor’s exact figure.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
    }
}
