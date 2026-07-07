import Foundation
import Combine
import MemManagerKit

/// Live per-app energy view model. Sampling needs two reads over an interval, so it runs a
/// tolerant 2s timer while an energy view is on screen and publishes the latest ranking.
@MainActor
final class EnergyMonitor: ObservableObject {
    @Published private(set) var processes: [ProcessEnergyInfo] = []
    /// True until the first delta is available (the baseline sample).
    @Published private(set) var warmingUp = true

    private let sampler = EnergySampler()
    private var timer: Timer?
    private var consumers = 0

    /// Reference-counted so the sampler only runs while a view is visible.
    func activate() {
        consumers += 1
        guard consumers == 1 else { return }
        _ = sampler.sample()   // baseline; first real ranking arrives on the next tick
        warmingUp = true
        let t = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func deactivate() {
        consumers = max(0, consumers - 1)
        guard consumers == 0 else { return }
        timer?.invalidate()
        timer = nil
    }

    private func refresh() {
        guard let rows = sampler.sample(limit: 40) else { return }
        processes = rows
        warmingUp = false
    }
}
