import Foundation
import Combine
import IOKit.ps
import MemManagerKit

/// Live battery view model. Battery state changes slowly, so we poll on a lazy 10s
/// tolerant timer and additionally refresh immediately on power-source and Low-Power-Mode
/// change notifications. Runs only while a battery view is on screen.
@MainActor
final class BatteryMonitor: ObservableObject {
    @Published private(set) var snapshot: BatterySnapshot

    private let reader = BatteryReader()
    private var timer: Timer?
    private var runLoopSource: CFRunLoopSource?
    private var powerStateObserver: NSObjectProtocol?
    private var consumers = 0

    init() {
        snapshot = reader.snapshot()
    }

    /// Reference-counted: the first viewer starts observation, the last stops it.
    func activate() {
        consumers += 1
        guard consumers == 1 else { return }
        refresh()

        let t = Timer(timeInterval: 10, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        t.tolerance = 1.0
        RunLoop.main.add(t, forMode: .common)
        timer = t

        // Immediate refresh when the power source changes (plugged/unplugged, level).
        let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in monitor.refresh() }
        }, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue()
        if let source {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            runLoopSource = source
        }

        // Immediate refresh on Low Power Mode toggle (never poll this in a tight loop).
        powerStateObserver = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func deactivate() {
        consumers = max(0, consumers - 1)
        guard consumers == 0 else { return }
        timer?.invalidate(); timer = nil
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .defaultMode)
            self.runLoopSource = nil
        }
        if let powerStateObserver {
            NotificationCenter.default.removeObserver(powerStateObserver)
            self.powerStateObserver = nil
        }
    }

    private func refresh() {
        snapshot = reader.snapshot()
    }
}
