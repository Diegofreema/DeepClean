import Foundation

/// Human-readable byte formatting shared across the UI and CLI.
public enum ByteFormat {
    private static let formatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .memory   // base-1024, matching Activity Monitor
        f.allowsNonnumericFormatting = false
        return f
    }()

    private static let diskFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .file   // base-1000, matching Finder's Get Info
        f.allowsNonnumericFormatting = false
        return f
    }()

    public static func string(_ bytes: UInt64) -> String {
        formatter.string(fromByteCount: Int64(clamping: bytes))
    }

    /// For sizes on disk (Finder convention), as opposed to sizes in RAM.
    public static func disk(_ bytes: UInt64) -> String {
        diskFormatter.string(fromByteCount: Int64(clamping: bytes))
    }
}
