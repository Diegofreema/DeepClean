import Foundation

/// Human-readable byte formatting shared across the UI and CLI.
public enum ByteFormat {
    private static let formatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .memory   // base-1024, matching Activity Monitor
        f.allowsNonnumericFormatting = false
        return f
    }()

    public static func string(_ bytes: UInt64) -> String {
        formatter.string(fromByteCount: Int64(clamping: bytes))
    }
}
