import SwiftUI
import MemManagerKit

/// The dropdown shown from the menu-bar extra: compact live memory + CPU + top apps.
struct MenuBarContent: View {
    @ObservedObject var monitor: MemoryMonitor
    @ObservedObject var helper: HelperManager
    @ObservedObject var battery: BatteryMonitor
    @Environment(\.openWindow) private var openWindow
    @State private var showFree = false

    private var snap: MemorySnapshot { monitor.snapshot }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Pressure + used%
            HStack {
                Label(snap.pressure.label, systemImage: snap.pressure.symbol)
                    .foregroundStyle(snap.pressure.tint)
                    .font(.headline)
                Spacer()
                Text(String(format: "%.0f%% used", snap.usedFraction * 100))
                    .font(.headline.monospacedDigit())
            }

            MemoryBar(snapshot: snap)

            grid

            Divider()

            Text("Top Memory").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(monitor.topProcesses.prefix(5)) { p in
                HStack {
                    Text(p.name).lineLimit(1).font(.callout)
                    Spacer(minLength: 12)
                    Text(ByteFormat.string(p.physFootprint))
                        .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                }
            }

            Divider()

            HStack {
                Button {
                    showFree = true
                } label: {
                    Label("Free Up Memory", systemImage: "wand.and.sparkles")
                }
                Spacer()
                Button("Open") { openWindow(id: "main"); activate() }
            }
            .controlSize(.small)
        }
        .padding(14)
        .frame(width: 300)
        .sheet(isPresented: $showFree) {
            FreeMemorySheet(monitor: monitor, helper: helper)
        }
    }

    private var grid: some View {
        HStack(spacing: 8) {
            metric("RAM Free", ByteFormat.string(snap.free))
            metric("CPU", monitor.cpu.map { String(format: "%.0f%%", $0.totalUsage * 100) } ?? "—")
            if battery.snapshot.isPresent {
                metric("Battery", "\(battery.snapshot.percent)%")
            } else {
                metric("Swap", snap.swapUsed == 0 ? "—" : ByteFormat.string(snap.swapUsed))
            }
        }
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.callout.weight(.semibold).monospacedDigit())
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
    }

    private func activate() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// The menu-bar label: a chip icon + live used%.
struct MenuBarLabel: View {
    @ObservedObject var monitor: MemoryMonitor
    var body: some View {
        // SF Symbol + percentage; tint follows pressure.
        Image(systemName: "memorychip")
        Text(String(format: "%.0f%%", monitor.snapshot.usedFraction * 100))
    }
}
