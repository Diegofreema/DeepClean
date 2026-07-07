import SwiftUI
import AppKit

extension View {
    /// Reports whether the hosting window is actually on screen — not occluded, minimized,
    /// closed, or on an inactive Space. Used to pause live sampling when nothing is visible.
    /// The callback fires only on change, on the main thread.
    func windowActivity(_ changed: @escaping (Bool) -> Void) -> some View {
        background(WindowActivityReporter(changed: changed))
    }
}

private struct WindowActivityReporter: NSViewRepresentable {
    let changed: (Bool) -> Void

    func makeNSView(context: Context) -> TrackingView {
        let view = TrackingView()
        view.changed = changed
        return view
    }

    func updateNSView(_ nsView: TrackingView, context: Context) {
        nsView.changed = changed
    }

    /// A zero-size probe that follows its window's occlusion state. When the window is
    /// covered/minimized/closed, `occlusionState` loses `.visible`.
    final class TrackingView: NSView {
        var changed: ((Bool) -> Void)?
        private var lastReported: Bool?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { report(false); return }   // detached → not visible
            NotificationCenter.default.addObserver(
                self, selector: #selector(occlusionChanged(_:)),
                name: NSWindow.didChangeOcclusionStateNotification, object: window)
            report(window.occlusionState.contains(.visible))
        }

        @objc private func occlusionChanged(_ note: Notification) {
            guard let window = note.object as? NSWindow else { return }
            report(window.occlusionState.contains(.visible))
        }

        private func report(_ active: Bool) {
            guard active != lastReported else { return }
            lastReported = active
            changed?(active)
        }

        deinit { NotificationCenter.default.removeObserver(self) }
    }
}
