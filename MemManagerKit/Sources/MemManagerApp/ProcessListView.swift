import SwiftUI
import MemManagerKit

/// Full list of the heaviest same-user processes by physical footprint.
struct ProcessListView: View {
    @ObservedObject var monitor: MemoryMonitor

    var body: some View {
        Table(monitor.topProcesses) {
            TableColumn("Process") { p in
                Text(p.name).lineLimit(1)
            }
            TableColumn("PID") { p in
                Text("\(p.pid)").foregroundStyle(.secondary).monospacedDigit()
            }
            .width(60)
            TableColumn("Memory") { p in
                Text(ByteFormat.string(p.physFootprint))
                    .monospacedDigit()
            }
            .width(90)
        }
        .navigationTitle("Top Memory Consumers")
    }
}
