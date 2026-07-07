import SwiftUI
import MemManagerKit

struct MemoryView: View {
    @ObservedObject var monitor: MemoryMonitor
    @ObservedObject var helper: HelperManager
    @State private var showFreeSheet = false

    private var snap: MemorySnapshot { monitor.snapshot }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                // Breakdown bar + legend
                VStack(alignment: .leading, spacing: 12) {
                    MemoryBar(snapshot: snap)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())],
                              alignment: .leading, spacing: 8) {
                        LegendRow(color: MemColor.app, label: "App Memory", value: snap.appMemory)
                        LegendRow(color: MemColor.cached, label: "Cached Files", value: snap.cachedFiles)
                        LegendRow(color: MemColor.wired, label: "Wired", value: snap.wired)
                        LegendRow(color: MemColor.free, label: "Free", value: snap.free)
                        LegendRow(color: MemColor.compressed, label: "Compressed", value: snap.compressed)
                        LegendRow(color: MemColor.swap, label: "Swap Used", value: snap.swapUsed)
                    }

                    honestNote
                }
                .padding(16)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))

                // Headline stats
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3),
                          spacing: 10) {
                    StatCard(title: "Physical RAM", value: ByteFormat.string(snap.total))
                    StatCard(title: "Memory Used", value: ByteFormat.string(snap.used),
                             caption: String(format: "%.0f%% of RAM", snap.usedFraction * 100))
                    StatCard(title: "Swap Used", value: ByteFormat.string(snap.swapUsed),
                             caption: swapCaption,
                             tint: snap.swapUsed > 0 ? .orange : .primary)
                }

                freeUpSection
            }
            .padding(20)
        }
        .navigationTitle("Memory")
        .sheet(isPresented: $showFreeSheet) {
            FreeMemorySheet(monitor: monitor, helper: helper)
        }
    }

    private var swapCaption: String {
        guard snap.swapUsed > 0 else { return "none" }
        return snap.swapEncrypted ? "on disk · encrypted" : "on disk"
    }

    /// A one-liner that reframes the breakdown honestly: pressure is the health signal,
    /// cached files are reclaimable, and compression is the system working as intended.
    private var honestNote: some View {
        let ratio = snap.compressionRatio.map { String(format: "%.1f×", $0) }
        return Text(
            ratio != nil
            ? "Cached Files are reclaimable instantly. Compression is holding memory at \(ratio!) — the system shrinking idle data rather than swapping. Memory pressure, not free space, is the health signal."
            : "Cached Files are reclaimable instantly, so high “used” is normal. Memory pressure, not free space, is the health signal."
        )
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 2)
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Memory Pressure")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Label(snap.pressure.label, systemImage: snap.pressure.symbol)
                    .font(.title.weight(.semibold))
                    .foregroundStyle(snap.pressure.tint)
            }
            Spacer()
            if let cpu = monitor.cpu {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("CPU").font(.subheadline).foregroundStyle(.secondary)
                    Text(String(format: "%.0f%%", cpu.totalUsage * 100))
                        .font(.title.weight(.semibold).monospacedDigit())
                }
            }
        }
    }

    private var freeUpSection: some View {
        HStack(spacing: 14) {
            Image(systemName: "wand.and.sparkles")
                .font(.title2)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text("Free Up Memory")
                    .font(.headline)
                Text("Flushes disk caches and reclaims inactive memory. Frees RAM now, but can briefly slow apps as caches refill — and does not reduce swap.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button("Free Up…") { showFreeSheet = true }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
    }
}
