import Foundation
import CSystemStats

/// One process's estimated energy use over a sampling interval.
///
/// `energyScore` is a **transparent approximation**, not Activity Monitor's Energy Impact
/// (which is a private, model-specific metric with no public API). It mirrors the
/// reverse-engineered `pmenergy` shape — CPU time weighted 1.0, each wakeup ≈ 200µs of
/// CPU, plus small disk terms — expressed as CPU-core-equivalents. It excludes GPU,
/// display, and network, and covers same-user processes only.
public struct ProcessEnergyInfo: Sendable, Identifiable, Equatable {
    public let pid: Int32
    public let name: String
    /// CPU use as a fraction of one core over the interval (1.0 == one core saturated;
    /// can exceed 1.0 for multithreaded processes).
    public let cpuCores: Double
    /// Interrupt wakeups per second over the interval.
    public let wakeupsPerSecond: Double
    /// Relative energy estimate (CPU-core-equivalents). Higher = more drain.
    public let energyScore: Double
    public var id: Int32 { pid }
}

/// Computes per-process energy approximations from deltas of `proc_pid_rusage`
/// counters. Like `CPUSampler`, the counters are cumulative, so the first `sample()`
/// only establishes a baseline and returns `nil`; each later call reports usage since the
/// previous call. Not thread-safe — one sampler per polling loop.
public final class EnergySampler {
    // Reverse-engineered pmenergy weights (relative to CPU seconds = 1.0).
    private static let wakeupCost = 2.0e-4      // ~200µs of CPU per wakeup
    private static let diskReadCost = 4.5e-10   // per byte read
    private static let diskWriteCost = 2.4e-10  // per byte written

    private struct Counters {
        var cpuTime: UInt64
        var wakeups: UInt64
        var diskRead: UInt64
        var diskWritten: UInt64
    }

    private var previous: [Int32: Counters] = [:]
    private var previousTime: UInt64?
    private let nanosPerTick: Double

    public init() {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        // On Intel this is 1:1 (mach ticks already == nanoseconds); correct on Apple Silicon too.
        nanosPerTick = timebase.denom == 0 ? 1 : Double(timebase.numer) / Double(timebase.denom)
    }

    /// Energy estimates for same-user processes, sorted by score descending. Returns `nil`
    /// on the first call (baseline) or on read failure. `limit` caps the returned rows.
    public func sample(limit: Int = 50) -> [ProcessEnergyInfo]? {
        let capacity = 4096
        var buffer = [cs_proc_info_t](repeating: cs_proc_info_t(), count: capacity)
        let count = Int(cs_list_processes(&buffer, Int32(capacity)))
        guard count > 0 else { return nil }

        let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let raw = Array(buffer.prefix(count))

        // Build the new counter map first so it becomes the next baseline regardless.
        var current: [Int32: Counters] = [:]
        current.reserveCapacity(count)
        for p in raw {
            current[p.pid] = Counters(
                cpuTime: p.cpu_time, wakeups: p.interrupt_wkups,
                diskRead: p.diskio_read, diskWritten: p.diskio_written)
        }

        defer { previous = current; previousTime = now }
        guard let prevTime = previousTime, now > prevTime else { return nil }
        let elapsedSeconds = Double(now - prevTime) / 1_000_000_000
        guard elapsedSeconds > 0 else { return nil }

        var results: [ProcessEnergyInfo] = []
        results.reserveCapacity(count)
        for p in raw {
            guard let prev = previous[p.pid] else { continue }   // new process — wait one interval
            let cpuDeltaNanos = Double(p.cpu_time &- prev.cpuTime) * nanosPerTick
            let cpuCores = max(0, cpuDeltaNanos / 1_000_000_000 / elapsedSeconds)
            let wakeups = Double(p.interrupt_wkups &- prev.wakeups) / elapsedSeconds
            let diskRead = Double(p.diskio_read &- prev.diskRead) / elapsedSeconds
            let diskWrite = Double(p.diskio_written &- prev.diskWritten) / elapsedSeconds

            let score = cpuCores
                + Self.wakeupCost * max(0, wakeups)
                + Self.diskReadCost * max(0, diskRead)
                + Self.diskWriteCost * max(0, diskWrite)

            let name = Self.name(from: p.name)
            results.append(ProcessEnergyInfo(
                pid: p.pid,
                name: name.isEmpty ? "(pid \(p.pid))" : name,
                cpuCores: cpuCores,
                wakeupsPerSecond: max(0, wakeups),
                energyScore: score))
        }

        return results
            .sorted { $0.energyScore > $1.energyScore }
            .prefix(limit)
            .map { $0 }
    }

    /// Decode the fixed C `char[256]` tuple into a String, stopping at the first NUL.
    private static func name<Tuple>(from tuple: Tuple) -> String {
        withUnsafeBytes(of: tuple) { raw in
            let bytes = raw.bindMemory(to: UInt8.self)
            let end = bytes.firstIndex(of: 0) ?? bytes.endIndex
            return String(decoding: bytes[..<end], as: UTF8.self)
        }
    }
}
