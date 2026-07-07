import SwiftUI

@main
struct MemManagerApp: App {
    @StateObject private var monitor = MemoryMonitor()
    @StateObject private var helper = HelperManager()
    // Battery lives at the app level because both the window and the menu bar read it.
    @StateObject private var battery = BatteryMonitor()

    var body: some Scene {
        Window("MemManager", id: "main") {
            RootView(monitor: monitor, helper: helper, battery: battery)
                .frame(minWidth: 720, minHeight: 520)
                .windowActivity { active in
                    active ? monitor.activate(.window) : monitor.deactivate(.window)
                }
        }
        .defaultSize(width: 860, height: 620)

        MenuBarExtra {
            MenuBarContent(monitor: monitor, helper: helper, battery: battery)
                .onAppear { monitor.activate(.popover); battery.activate() }
                .onDisappear { monitor.deactivate(.popover); battery.deactivate() }
        } label: {
            MenuBarLabel(monitor: monitor)
        }
        .menuBarExtraStyle(.window)
    }
}

struct RootView: View {
    @ObservedObject var monitor: MemoryMonitor
    @ObservedObject var helper: HelperManager
    @ObservedObject var battery: BatteryMonitor
    @StateObject private var diskScan = DiskScanModel()
    @StateObject private var energy = EnergyMonitor()
    @State private var selection: Panel = .overview

    enum Panel: String, CaseIterable, Identifiable {
        case overview = "Overview"
        case memory = "Memory"
        case processes = "Processes"
        case energy = "Energy"
        case battery = "Battery"
        case space = "Disk Space"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .overview: return "square.grid.2x2.fill"
            case .memory: return "memorychip"
            case .processes: return "list.bullet.rectangle"
            case .energy: return "bolt.circle.fill"
            case .battery: return "battery.100percent"
            case .space: return "internaldrive"
            }
        }
    }

    var body: some View {
        NavigationSplitView {
            List(Panel.allCases, selection: $selection) { panel in
                Label(panel.rawValue, systemImage: panel.symbol)
                    .tag(panel)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
            .safeAreaInset(edge: .bottom) {
                pressurePill
                    .padding(12)
            }
        } detail: {
            switch selection {
            case .overview:
                OverviewView(monitor: monitor, battery: battery, openDisk: { selection = .space })
            case .memory: MemoryView(monitor: monitor, helper: helper)
            case .processes: ProcessListView(monitor: monitor)
            case .energy: EnergyView(monitor: energy)
            case .battery: BatteryView(monitor: battery)
            case .space: SpaceView(model: diskScan)
            }
        }
    }

    private var pressurePill: some View {
        HStack(spacing: 8) {
            Image(systemName: monitor.snapshot.pressure.symbol)
                .foregroundStyle(monitor.snapshot.pressure.tint)
            VStack(alignment: .leading, spacing: 1) {
                Text("Pressure").font(.caption2).foregroundStyle(.secondary)
                Text(monitor.snapshot.pressure.label).font(.caption.weight(.medium))
            }
            Spacer()
        }
        .padding(8)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
    }
}
