import SwiftUI
import MemManagerKit

/// Per-app energy panel: same-user processes ranked by Energy Impact, computed with macOS's
/// own per-model coefficients. The disclaimer is always visible — honest about what it omits.
struct EnergyView: View {
    @ObservedObject var monitor: EnergyMonitor

    /// A table row identified by its RANK (position), not the process id. The ranking is
    /// re-sorted every tick as impact jitters; identifying by pid would make the Table
    /// animate row *moves*, which reenter the NSTableView delegate mid-layout and blank the
    /// panel on recent macOS. Positional identity turns every reorder into an in-place cell
    /// update — no moves, no reentrancy — while still showing highest-impact first.
    private struct RankedRow: Identifiable {
        let id: Int
        let info: ProcessEnergyInfo
    }

    var body: some View {
        // Capture the scale denominator as a plain value before building the Table (reading
        // `monitor.processes` from inside a cell body reenters the table delegate too).
        let denom = max(1, monitor.processes.first?.energyImpact ?? 1)
        let rows = monitor.processes.enumerated().map { RankedRow(id: $0.offset, info: $0.element) }

        return Table(rows) {
                TableColumn("Process") { r in
                Text(r.info.name).lineLimit(1)
            }
            TableColumn("CPU") { r in
                Text(String(format: "%.0f%%", r.info.cpuCores * 100))
                    .monospacedDigit().foregroundStyle(.secondary)
            }
            .width(60)
            TableColumn("Wakeups/s") { r in
                Text(String(format: "%.0f", r.info.wakeupsPerSecond))
                    .monospacedDigit().foregroundStyle(.secondary)
            }
            .width(90)
            TableColumn("Energy Impact") { r in
                HStack(spacing: 8) {
                    ImpactBar(fraction: min(1, r.info.energyImpact / denom))
                    Text(String(format: "%.1f", r.info.energyImpact))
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
        // The disclaimer must be a bottom inset of the Table, NOT a VStack sibling below it:
        // a sibling under the scroll view sends macOS 26's scroll-edge indicator into a
        // layout feedback loop that blanks the entire window. (Same pattern as the sidebar's
        // pressure pill, which pins under its List safely.)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            disclaimer
        }
        .navigationTitle("Energy")
        // .task, not .onAppear: when the panel is reached via a sidebar click, onAppear runs
        // synchronously inside the sidebar NSTableView's delegate callback, and activate()'s
        // @Published writes there reenter the table delegate — an assert that blanks the app
        // on recent macOS. .task runs after the update commits. The isCancelled guard keeps
        // a lightning-fast disappear (which already ran deactivate) from orphaning a timer.
        .task { if !Task.isCancelled { monitor.activate() } }
        .onDisappear { monitor.deactivate() }
    }

    private var disclaimer: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
            Text("Energy Impact uses macOS’s own per-model energy coefficients (CPU weighted by QoS, wakeups, and disk I/O) on Activity Monitor’s scale. It omits per-process network (which needs elevated privileges) and covers your own apps only, so it can differ slightly from Activity Monitor’s exact figure.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

/// A fixed-width fill bar drawn from plain SwiftUI shapes. Used instead of a determinate
/// `ProgressView`, whose `NSProgressIndicator` bridge reenters the `NSTableView` delegate
/// when placed in a table cell.
private struct ImpactBar: View {
    let fraction: Double   // 0…1
    private let width: CGFloat = 60
    private let height: CGFloat = 6

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(.quaternary)
            Capsule().fill(Color.accentColor)
                .frame(width: max(2, width * min(1, max(0, fraction))))
        }
        .frame(width: width, height: height)
    }
}
