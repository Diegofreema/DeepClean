import Foundation
import CSystemStats

/// One process's memory footprint. `physFootprint` equals Activity Monitor's "Memory" column.
public struct ProcessMemoryInfo: Sendable, Identifiable, Equatable {
    public let pid: Int32
    public let name: String
    public let physFootprint: UInt64
    public var id: Int32 { pid }
}

/// Lists per-process memory usage via libproc. Same-user processes only (no `task_for_pid`,
/// so no special entitlement required).
public struct ProcessMemoryReader: Sendable {
    public init() {}

    /// The `limit` heaviest processes by physical footprint, descending.
    public func topConsumers(limit: Int = 10) -> [ProcessMemoryInfo] {
        let capacity = 4096
        var buffer = [cs_proc_info_t](repeating: cs_proc_info_t(), count: capacity)
        let count = Int(cs_list_processes(&buffer, Int32(capacity)))
        guard count > 0 else { return [] }

        let processes = buffer.prefix(count).map { raw -> ProcessMemoryInfo in
            let name = Self.name(from: raw.name)
            return ProcessMemoryInfo(
                pid: raw.pid,
                name: name.isEmpty ? "(pid \(raw.pid))" : name,
                physFootprint: raw.phys_footprint
            )
        }

        return processes
            .sorted { $0.physFootprint > $1.physFootprint }
            .prefix(limit)
            .map { $0 }
    }

    /// Decode the fixed C `char[256]` tuple (imported as a Swift tuple) into a String,
    /// stopping at the first NUL. Generic so we don't hand-write the 256-wide tuple type.
    private static func name<Tuple>(from tuple: Tuple) -> String {
        withUnsafeBytes(of: tuple) { raw in
            let bytes = raw.bindMemory(to: UInt8.self)
            let end = bytes.firstIndex(of: 0) ?? bytes.endIndex
            return String(decoding: bytes[..<end], as: UTF8.self)
        }
    }
}
