import SwiftUI
import MemManagerKit

/// The honest confirmation + result flow for Free Up Memory. Also drives first-run
/// helper installation/approval, since the purge needs the privileged daemon.
/// Never claims a "boost"; shows the real reclaimed number or explains its absence.
struct FreeMemorySheet: View {
    @ObservedObject var monitor: MemoryMonitor
    @ObservedObject var helper: HelperManager
    @Environment(\.dismiss) private var dismiss

    private enum Phase: Equatable {
        case idle, running, done(MemoryMonitor.PurgeOutcome)
        static func == (l: Phase, r: Phase) -> Bool {
            switch (l, r) {
            case (.idle, .idle), (.running, .running), (.done, .done): return true
            default: return false
            }
        }
    }
    @State private var phase: Phase = .idle

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Free Up Memory", systemImage: "wand.and.sparkles")
                .font(.title2.weight(.semibold))

            switch phase {
            case .idle:              idleContent
            case .running:           runningView
            case .done(let outcome): resultView(outcome)
            }
        }
        .padding(24)
        .frame(width: 430)
        .onAppear { helper.refresh() }
    }

    // MARK: - Idle: explain + branch on helper state

    @ViewBuilder private var idleContent: some View {
        Text("This runs the system `purge` operation with administrator privileges. It:")
            .font(.callout)
        VStack(alignment: .leading, spacing: 6) {
            bullet("Flushes cached disk data and reclaims inactive memory")
            bullet("Frees RAM immediately", positive: true)
            bullet("May briefly slow apps as caches are re-read")
            bullet("Does not reduce swap already written to disk")
        }

        helperStatusRow

        HStack {
            Spacer()
            Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            primaryAction
        }
        .padding(.top, 4)
    }

    @ViewBuilder private var primaryAction: some View {
        switch helper.state {
        case .enabled:
            Button("Free Up Memory") { run() }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
        case .notRegistered, .unavailable:
            Button("Install Helper…") { helper.install() }
                .buttonStyle(.borderedProminent)
        case .requiresApproval:
            Button("Open System Settings") { helper.openSettings() }
                .buttonStyle(.borderedProminent)
        }
    }

    private var helperStatusRow: some View {
        HStack(spacing: 8) {
            Image(systemName: helper.state.isEnabled ? "checkmark.shield.fill" : "shield.lefthalf.filled")
                .foregroundStyle(helper.state.isEnabled ? .green : .orange)
            Text(helper.summary).font(.callout).foregroundStyle(.secondary)
            Spacer()
            if !helper.state.isEnabled {
                Button("Refresh") { helper.refresh() }.controlSize(.small)
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Running / result

    private var runningView: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text("Reclaiming memory…").font(.callout)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 24)
    }

    @ViewBuilder private func resultView(_ outcome: MemoryMonitor.PurgeOutcome) -> some View {
        switch outcome {
        case .success(let reclaimed):
            Text("Reclaimed **\(ByteFormat.string(reclaimed))** of free memory. macOS will re-cache data as you work, so free memory naturally drops again — that's normal and healthy.")
                .font(.callout)
        case .ranButNoVisibleGain:
            Text("The purge ran, but free memory didn't visibly increase. On a healthy system this is expected — macOS was already managing memory efficiently.")
                .font(.callout)
        case .helperUnavailable(let reason):
            Text("Couldn't complete: \(reason)")
                .font(.callout).foregroundStyle(.orange)
        }
        HStack {
            Spacer()
            Button("Done") { dismiss() }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
        }
        .padding(.top, 4)
    }

    private func bullet(_ text: String, positive: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: positive ? "plus.circle.fill" : "circle.fill")
                .font(.system(size: positive ? 12 : 6))
                .foregroundStyle(positive ? Color.green : Color.secondary)
                .frame(width: 14).padding(.top, positive ? 2 : 5)
            Text(text).font(.callout)
        }
    }

    private func run() {
        phase = .running
        Task {
            let outcome = await monitor.freeMemory()
            phase = .done(outcome)
        }
    }
}
