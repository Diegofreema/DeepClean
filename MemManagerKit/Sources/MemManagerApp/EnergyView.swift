import SwiftUI
import MemManagerKit

/// Per-app energy panel: same-user processes ranked by an honest energy approximation.
/// The disclaimer is always visible — this is deliberately *not* Activity Monitor's number.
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
                TableColumn("Energy Impact (approx.)") { p in
                    HStack(spacing: 8) {
                        ProgressView(value: min(1, p.energyScore / maxScore))
                            .frame(width: 60)
                        Text(String(format: "%.1f", p.energyScore * 100))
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
        max(0.01, monitor.processes.first?.energyScore ?? 0.01)
    }

    private var disclaimer: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
            Text("A relative estimate from CPU time and wakeups for your own apps. It excludes GPU, display, and network, and can’t see other users’ processes or the kernel — so it is **not** Activity Monitor’s Energy Impact. Use it to spot which of your apps is working hardest.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
    }
}
