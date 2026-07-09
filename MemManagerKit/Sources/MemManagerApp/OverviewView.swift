import SwiftUI
import Charts
import MemManagerKit

/// A single point in a rolling metric history (value normalized 0...1).
struct MetricSample: Identifiable, Equatable {
    let id = UUID()
    let time: Date
    let value: Double
}

/// The landing dashboard: memory, CPU, battery, and disk at a glance. Leads with the
/// memory-pressure card, since pressure — not free bytes — is the real health signal.
struct OverviewView: View {
    @ObservedObject var monitor: MemoryMonitor
    @ObservedObject var battery: BatteryMonitor
    var openDisk: () -> Void

    @State private var volume: VolumeInfo?

    private var snap: MemorySnapshot { monitor.snapshot }

    private let columns = [GridItem(.adaptive(minimum: 260), spacing: 16)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                memoryCard
                cpuCard
                if battery.snapshot.isPresent { batteryCard }
                diskCard
            }
            .padding(20)
        }
        .navigationTitle("Overview")
        // .task, not .onAppear — activate()'s @Published writes must not run inside the
        // sidebar click's NSTableView delegate callback (reentrancy assert on recent macOS).
        .task {
            guard !Task.isCancelled else { return }
            battery.activate()
            volume = VolumeInfo.containing(FileManager.default.homeDirectoryForCurrentUser)
        }
        .onDisappear { battery.deactivate() }
    }

    // MARK: - Cards

    private var memoryCard: some View {
        DashboardCard(title: "Memory", systemImage: "memorychip") {
            HStack(alignment: .top) {
                Gauge(value: snap.usedFraction) {
                    EmptyView()
                } currentValueLabel: {
                    Text("\(Int(snap.usedFraction * 100))%")
                        .font(.caption.monospacedDigit())
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(pressureTint)
                .scaleEffect(0.9)

                VStack(alignment: .leading, spacing: 4) {
                    Label(snap.pressure.label, systemImage: snap.pressure.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(snap.pressure.tint)
                    Text("\(ByteFormat.string(snap.used)) of \(ByteFormat.string(snap.total))")
                        .font(.caption).foregroundStyle(.secondary)
                    if snap.swapUsed > 0 {
                        Text("Swap \(ByteFormat.string(snap.swapUsed))")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
                Spacer()
            }
            Sparkline(samples: monitor.usedHistory, tint: pressureTint)
        }
    }

    private var cpuCard: some View {
        let usage = monitor.cpu?.totalUsage ?? 0
        return DashboardCard(title: "CPU", systemImage: "cpu") {
            HStack(alignment: .top) {
                Gauge(value: usage) {
                    EmptyView()
                } currentValueLabel: {
                    Text("\(Int(usage * 100))%")
                        .font(.caption.monospacedDigit())
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(tint(for: usage))
                .scaleEffect(0.9)

                VStack(alignment: .leading, spacing: 4) {
                    Text("\(Int(usage * 100))% used")
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                    if let cores = monitor.cpu?.coreCount {
                        Text("\(cores) cores").font(.caption).foregroundStyle(.secondary)
                    }
                    Text(uptimeText).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Sparkline(samples: monitor.cpuHistory, tint: tint(for: usage))
        }
    }

    private var batteryCard: some View {
        let b = battery.snapshot
        return DashboardCard(title: "Battery", systemImage: "battery.100percent") {
            Gauge(value: Double(b.percent), in: 0...100) {
                EmptyView()
            } currentValueLabel: {
                Text("\(b.percent)%").font(.caption.monospacedDigit())
            }
            .gaugeStyle(.accessoryLinearCapacity)
            .tint(b.isCharging || b.isACPowered ? .green : (b.percent <= 20 ? .red : .green))

            VStack(alignment: .leading, spacing: 4) {
                Text(batteryStatusText).font(.subheadline.weight(.semibold))
                HStack(spacing: 10) {
                    if let h = b.healthPercent {
                        Text("Health \(h)%").font(.caption).foregroundStyle(.secondary)
                    }
                    if let c = b.cycleCount {
                        Text("\(c) cycles").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if b.lowPowerMode {
                    Label("Low Power Mode", systemImage: "bolt.badge.a")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
        }
    }

    private var diskCard: some View {
        DashboardCard(title: "Disk", systemImage: "internaldrive") {
            if let v = volume {
                Gauge(value: v.usedFraction) {
                    EmptyView()
                } currentValueLabel: {
                    Text("\(Int(v.usedFraction * 100))%").font(.caption.monospacedDigit())
                }
                .gaugeStyle(.accessoryLinearCapacity)
                .tint(v.usedFraction > 0.9 ? .red : .accentColor)

                Text("\(ByteFormat.disk(v.available)) free of \(ByteFormat.disk(v.total))")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Startup disk unavailable").font(.caption).foregroundStyle(.secondary)
            }
            Button("Scan Disk Space…", action: openDisk)
                .controlSize(.small)
        }
    }

    // MARK: - Helpers

    private var pressureTint: Color { snap.pressure.tint }

    private func tint(for fraction: Double) -> Color {
        fraction > 0.8 ? .red : fraction > 0.5 ? .yellow : .green
    }

    private var uptimeText: String {
        let hours = Int(monitor.uptime / 3600)
        return hours < 24 ? "up \(hours)h" : "up \(hours / 24)d \(hours % 24)h"
    }

    private var batteryStatusText: String {
        let b = battery.snapshot
        if b.isCharging {
            if let m = b.timeToFull { return "Charging · \(m / 60)h \(m % 60)m to full" }
            return "Charging"
        }
        if b.isACPowered { return "Plugged in" }
        if let m = b.timeToEmpty { return "\(m / 60)h \(m % 60)m remaining" }
        return "On battery"
    }
}

/// A titled dashboard tile on a material background.
struct DashboardCard<Content: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .foregroundStyle(.secondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.separator, lineWidth: 0.5))
    }
}

/// A minimal filled line chart for a 0...1 rolling metric. Small buffers (≤60 points)
/// render cheaply, so no drawingGroup is needed; animation is disabled to avoid per-tick
/// morphing.
struct Sparkline: View {
    let samples: [MetricSample]
    let tint: Color

    var body: some View {
        Chart(samples) { s in
            AreaMark(x: .value("t", s.time), y: .value("v", s.value))
                .foregroundStyle(tint.opacity(0.15))
            LineMark(x: .value("t", s.time), y: .value("v", s.value))
                .foregroundStyle(tint)
                .interpolationMethod(.monotone)
        }
        .chartYScale(domain: 0...1)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 44)
        .animation(nil, value: samples)
    }
}
