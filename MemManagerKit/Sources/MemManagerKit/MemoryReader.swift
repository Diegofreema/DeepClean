import Foundation
import CSystemStats

/// Reads live system memory state. Stateless and cheap; poll on a timer for a live monitor.
public struct MemoryReader: Sendable {
    public init() {}

    /// Take one snapshot of current memory state.
    public func snapshot() -> MemorySnapshot {
        MemorySnapshot(cs_read_memory())
    }
}
