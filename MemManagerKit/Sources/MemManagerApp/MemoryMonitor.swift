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

    private let memReader = MemoryReader()
    private let procReader = ProcessMemoryReader()
    private let cpuSampler = CPUSampler()
    private var timer: Timer?
    private var tick = 0

    init() {
        snapshot = memReader.snapshot()
        _ = cpuSampler.sample()   // establish CPU baseline
        topProcesses = procReader.topConsumers(limit: 8)
        uptime = SystemInfo.uptime()
    }

    func start() {
        guard timer == nil else { return }
        let t = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        RunLoop.main.add(t, forMode: .common)   // keep updating during window drags
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func refresh() {
        snapshot = memReader.snapshot()
        cpu = cpuSampler.sample()
        uptime = SystemInfo.uptime()
        if tick % 2 == 0 {
            topProcesses = procReader.topConsumers(limit: 8)
        }
        tick += 1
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
