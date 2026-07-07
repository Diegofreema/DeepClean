import Foundation
import Combine
import MemManagerKit
import HelperShared

/// Live, timer-driven view model. Samples memory every 2s and processes every 4s
/// (process enumeration is heavier). ObservableObject keeps us macOS 13-compatible
/// (the `@Observable` macro needs macOS 14).
@MainActor
final class MemoryMonitor: ObservableObject {
    @Published private(set) var snapshot: MemorySnapshot
    @Published private(set) var topProcesses: [ProcessMemoryInfo] = []
    @Published private(set) var cpu: CPUSample?
    @Published private(set) var uptime: TimeInterval = 0

    /// Bounded rolling history (0...1 values) for the dashboard sparklines.
    @Published private(set) var usedHistory: [MetricSample] = []
    @Published private(set) var cpuHistory: [MetricSample] = []
    private let historyLimit = 60

    /// Set the instant memory pressure escalates to warning/critical, so the UI can react
    /// immediately instead of waiting for the next poll. Cleared when pressure returns to
    /// normal.
    @Published private(set) var pressureSpikedAt: Date?

    private let memReader = MemoryReader()
    private let procReader = ProcessMemoryReader()
    private let cpuSampler = CPUSampler()
    private var timer: Timer?
    private var tick = 0
    private var pressureSource: DispatchSourceMemoryPressure?

    /// A view that needs live data. The menu-bar *label* is always visible, so we never
    /// fully stop — but with no window/popover watching we drop to a slow, memory-only
    /// cadence (the label only shows used%). Sampling and process enumeration are the
    /// expensive parts, so we gate those on there being a real consumer.
    enum Consumer { case window, popover }
    private var consumers: Set<Consumer> = []

    /// A window or popover is watching → fast cadence + process enumeration.
    private var foreground: Bool { !consumers.isEmpty }
    private var interval: TimeInterval { foreground ? 2.0 : 5.0 }

    init() {
        snapshot = memReader.snapshot()
        _ = cpuSampler.sample()   // establish CPU baseline
        topProcesses = procReader.topConsumers(limit: 8)
        uptime = SystemInfo.uptime()
        startPressureSource()
    }

    /// Event-driven pressure notifications (no polling) so warning/critical transitions are
    /// reflected instantly, independent of the sampling cadence.
    private func startPressureSource() {
        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.normal, .warning, .critical], queue: .main)
        source.setEventHandler { [weak self] in
            guard let self else { return }
            let data = source.data
            if data.contains(.warning) || data.contains(.critical) {
                self.pressureSpikedAt = Date()
            } else {
                self.pressureSpikedAt = nil
            }
            self.refresh()   // pull a fresh snapshot immediately on transition
        }
        source.resume()
        pressureSource = source
    }

    /// Register a live-data consumer (idempotent). Starts the timer if needed and
    /// re-schedules at the faster cadence when the first window/popover appears.
    func activate(_ consumer: Consumer) {
        let wasForeground = foreground
        consumers.insert(consumer)
        if timer == nil || foreground != wasForeground {
            tick = 0                 // refresh processes promptly on the next tick
            scheduleTimer()
        }
    }

    /// Deregister a consumer. Keeps a slow timer alive for the always-visible menu-bar
    /// label, but re-schedules at the idle cadence once no window/popover is watching.
    func deactivate(_ consumer: Consumer) {
        let wasForeground = foreground
        consumers.remove(consumer)
        if foreground != wasForeground {
            scheduleTimer()
        }
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        t.tolerance = interval * 0.1   // let the OS coalesce our wakeup with others
        RunLoop.main.add(t, forMode: .common)   // keep updating during window drags
        timer = t
        refresh()   // immediate update so a freshly-opened view isn't stale
    }

    private func refresh() {
        snapshot = memReader.snapshot()
        cpu = cpuSampler.sample()
        uptime = SystemInfo.uptime()
        recordHistory()
        // Process enumeration is the heavy part — only when a window/popover is watching.
        if foreground {
            if tick % 2 == 0 {
                topProcesses = procReader.topConsumers(limit: 8)
            }
            tick += 1
        }
    }

    private func recordHistory() {
        let now = Date()
        usedHistory.append(MetricSample(time: now, value: snapshot.usedFraction))
        if let cpu { cpuHistory.append(MetricSample(time: now, value: cpu.totalUsage)) }
        if usedHistory.count > historyLimit { usedHistory.removeFirst(usedHistory.count - historyLimit) }
        if cpuHistory.count > historyLimit { cpuHistory.removeFirst(cpuHistory.count - historyLimit) }
    }

    // MARK: - Free Up Memory

    enum PurgeOutcome {
        case success(reclaimed: UInt64)
        case ranButNoVisibleGain
        case helperUnavailable(String)
    }

    /// Attempt the privileged purge via the helper, measuring free RAM before/after.
    func freeMemory() async -> PurgeOutcome {
        let before = memReader.snapshot().free
        do {
            let (code, output) = try await HelperClient().purge()
            guard code == 0 else {
                return .helperUnavailable("purge exited \(code): \(output)")
            }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            refresh()
            let after = memReader.snapshot().free
            if after > before {
                return .success(reclaimed: after - before)
            } else {
                return .ranButNoVisibleGain
            }
        } catch {
            return .helperUnavailable(error.localizedDescription)
        }
    }
}
