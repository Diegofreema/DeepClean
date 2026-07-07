import Foundation
import CSystemStats

/// macOS memory-pressure level, mirroring `kern.memorystatus_vm_pressure_level`.
public enum MemoryPressure: Int, Sendable, CaseIterable {
    case unknown = 0
    case normal = 1
    case warning = 2
    case critical = 4

    init(raw: Int32) {
        self = MemoryPressure(rawValue: Int(raw)) ?? .unknown
    }

    public var label: String {
        switch self {
        case .unknown: return "Unknown"
        case .normal: return "Normal"
        case .warning: return "Elevated"
        case .critical: return "Critical"
        }
    }
}

/// An immutable, byte-valued view of system memory at one instant.
///
/// The breakdown follows Activity Monitor's model:
///   Memory Used = App Memory + Wired + Compressed
///   App Memory  = internal (anonymous) − purgeable
///   Cached Files = external (file-backed) + purgeable
public struct MemorySnapshot: Sendable, Equatable {
    public let pageSize: UInt64
    public let total: UInt64

    // Raw categories, already converted to bytes.
    public let free: UInt64
    public let active: UInt64
    public let inactive: UInt64
    public let wired: UInt64
    public let speculative: UInt64
    public let compressed: UInt64
    public let uncompressed: UInt64   // logical bytes currently held in the compressor
    public let purgeable: UInt64
    public let appMemory: UInt64      // internal − purgeable, clamped ≥ 0
    public let cachedFiles: UInt64    // external + purgeable

    public let swapTotal: UInt64
    public let swapUsed: UInt64
    public let swapEncrypted: Bool
    public let pressure: MemoryPressure

    /// False when `host_statistics64` failed (all page counts are then zero).
    public let isValid: Bool

    /// Activity-Monitor "Memory Used": what the system genuinely can't hand out for free.
    public var used: UInt64 { appMemory &+ wired &+ compressed }

    /// Fraction of physical RAM in `used` (0...1).
    public var usedFraction: Double {
        total > 0 ? min(1.0, Double(used) / Double(total)) : 0
    }

    /// How much the compressor is shrinking what it holds, e.g. 2.3 means 2.3 GB of data
    /// squeezed into 1 GB of RAM. `nil` when nothing is compressed.
    public var compressionRatio: Double? {
        compressed > 0 ? Double(uncompressed) / Double(compressed) : nil
    }

    init(_ c: cs_memory_snapshot_t) {
        let page = c.page_size == 0 ? UInt64(vm_kernel_page_size) : c.page_size
        func bytes(_ pages: UInt64) -> UInt64 { pages &* page }

        self.pageSize = page
        self.total = c.total_memory
        self.free = bytes(c.free_count)
        self.active = bytes(c.active_count)
        self.inactive = bytes(c.inactive_count)
        self.wired = bytes(c.wire_count)
        self.speculative = bytes(c.speculative_count)
        self.compressed = bytes(c.compressor_page_count)
        self.uncompressed = bytes(c.uncompressed_pages)
        self.purgeable = bytes(c.purgeable_count)

        let internalBytes = bytes(c.internal_page_count)
        let purgeableBytes = bytes(c.purgeable_count)
        self.appMemory = internalBytes > purgeableBytes ? internalBytes - purgeableBytes : 0
        self.cachedFiles = bytes(c.external_page_count) &+ purgeableBytes

        self.swapTotal = c.swap_total
        self.swapUsed = c.swap_used
        self.swapEncrypted = c.swap_encrypted == 1
        self.pressure = MemoryPressure(raw: c.pressure_level)
        self.isValid = c.ok == 1
    }
}
