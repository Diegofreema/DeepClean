import SwiftUI
import MemManagerKit

/// Colors for each memory category, kept consistent between the bar and its legend.
enum MemColor {
    static let app = Color.blue
    static let wired = Color.purple
    static let compressed = Color.orange
    static let cached = Color.secondary.opacity(0.55)
    static let free = Color.green.opacity(0.35)
    static let swap = Color.red.opacity(0.7)
}

extension MemoryPressure {
    var tint: Color {
        switch self {
        case .normal: return .green
        case .warning: return .yellow
        case .critical: return .red
        case .unknown: return .secondary
        }
    }

    var symbol: String {
        switch self {
        case .normal: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .critical: return "exclamationmark.octagon.fill"
        case .unknown: return "questionmark.circle"
        }
    }
}

/// A colored key + label + value row used in legends.
struct LegendRow: View {
    let color: Color
    let label: String
    let value: UInt64

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 3)
                .fill(color)
                .frame(width: 11, height: 11)
            Text(label)
                .font(.callout)
            Spacer(minLength: 12)
            Text(ByteFormat.string(value))
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
}
