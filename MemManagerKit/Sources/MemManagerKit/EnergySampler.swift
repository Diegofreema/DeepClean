import Foundation
import CSystemStats

/// One process's energy use over a sampling interval, computed with the same inputs and
/// per-model coefficients macOS uses for Activity Monitor's "Energy Impact": QoS-weighted
/// CPU time, wakeups, and disk I/O (see `EnergyCoefficients`).
///
/// It is close to Activity Monitor's number but not guaranteed byte-identical: the exact
/// value comes from a private framework, this omits per-process network (which needs root),
/// and it covers same-user processes only.
public struct ProcessEnergyInfo: Sendable, Identifiable, Equatable {
    public let pid: Int32
    public let name: String
    /// CPU use as a fraction of one core over the interval (1.0 == one core saturated;
    /// can exceed 1.0 for multithreaded processes).
    public let cpuCores: Double
    /// Interrupt wakeups per second over the interval.
    public let wakeupsPerSecond: Double
    /// Energy Impact on Activity Monitor's scale (one saturated core ≈ 100).
    public let energyImpact: Double
    public var id: Int32 { pid }
}

/// Computes per-process Energy Impact from deltas of `proc_pid_rusage` counters, applying
/// this Mac's real `pmenergy` coefficients. Like `CPUSampler`, counters are cumulative, so
/// the first `sample()` only establishes a baseline and returns `nil`; each later call
/// reports usage since the previous call. Not thread-safe — one sampler per polling loop.
public final class EnergySampler {
    /// Displayed impact is the per-second energy rate (in CPU-core-equivalents) scaled so a
    /// single saturated core reads ≈ 100, matching Activity Monitor's rough magnitude.
    private static let displayScale = 100.0

    public let coefficients: EnergyCoefficients

    private struct Counters {
        var cpuQos: [UInt64]   // the 7 per-QoS CPU-time buckets, in mach ticks
        var wakeups: UInt64
        var diskRead: UInt64
        var diskWritten: UInt64
        var cpuTotal: UInt64   // user+system, for the CPU% column
    }

    private var previous: [Int32: Counters] = [:]
    private var previousTime: UInt64?
    private let nanosPerTick: Double

    public init(coefficients: EnergyCoefficients = .load()) {
        self.coefficients = coefficients
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        // On Intel this is 1:1 (mach ticks already == nanoseconds); correct on Apple Silicon too.
        nanosPerTick = timebase.denom == 0 ? 1 : Double(timebase.numer) / Double(timebase.denom)
    }

    /// The per-QoS coefficients in the same order as `cs_proc_info_t`'s QoS buckets.
    private var qosWeights: [Double] {
        [coefficients.qosDefault, coefficients.qosMaintenance, coefficients.qosBackground,
         coefficients.qosUtility, coefficients.qosLegacy, coefficients.qosUserInitiated,
         coefficients.qosUserInteractive]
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
                cpuQos: qosBuckets(p),
                wakeups: p.interrupt_wkups,
                diskRead: p.diskio_read, diskWritten: p.diskio_written,
                cpuTotal: p.cpu_time)
        }

        defer { previous = current; previousTime = now }
        guard let prevTime = previousTime, now > prevTime else { return nil }
        let elapsedSeconds = Double(now - prevTime) / 1_000_000_000
        guard elapsedSeconds > 0 else { return nil }

        let weights = qosWeights
        var results: [ProcessEnergyInfo] = []
        results.reserveCapacity(count)
        for p in raw {
            guard let prev = previous[p.pid] else { continue }   // new process — wait one interval

            // QoS-weighted CPU energy (seconds-equivalent), the way Activity Monitor does it:
            // background-priority CPU is discounted per kqos_background.
            let buckets = qosBuckets(p)
            var cpuEnergySeconds = 0.0
            for i in 0..<buckets.count {
                let deltaNanos = Double(buckets[i] &- prev.cpuQos[i]) * nanosPerTick
                cpuEnergySeconds += weights[i] * max(0, deltaNanos) / 1_000_000_000
            }
            cpuEnergySeconds *= coefficients.cpuTime

            let wakeups = Double(p.interrupt_wkups &- prev.wakeups) / elapsedSeconds
            let diskRead = Double(p.diskio_read &- prev.diskRead) / elapsedSeconds
            let diskWrite = Double(p.diskio_written &- prev.diskWritten) / elapsedSeconds

            // Total energy over the interval (seconds-equivalent), then a per-second rate.
            let energySeconds = cpuEnergySeconds
                + coefficients.cpuWakeups * Double(max(0, p.interrupt_wkups &- prev.wakeups))
                + coefficients.diskRead * Double(max(0, p.diskio_read &- prev.diskRead))
                + coefficients.diskWritten * Double(max(0, p.diskio_written &- prev.diskWritten))
            let impact = energySeconds / elapsedSeconds * Self.displayScale

            // CPU% column uses raw total CPU (not QoS-weighted).
            let cpuDeltaNanos = Double(p.cpu_time &- prev.cpuTotal) * nanosPerTick
            let cpuCores = max(0, cpuDeltaNanos / 1_000_000_000 / elapsedSeconds)

            let name = Self.name(from: p.name)
            results.append(ProcessEnergyInfo(
                pid: p.pid,
                name: name.isEmpty ? "(pid \(p.pid))" : name,
                cpuCores: cpuCores,
                wakeupsPerSecond: max(0, wakeups),
                energyImpact: max(0, impact)))
        }

        return results
            .sorted { $0.energyImpact > $1.energyImpact }
            .prefix(limit)
            .map { $0 }
    }

    private func qosBuckets(_ p: cs_proc_info_t) -> [UInt64] {
        [p.cpu_qos_default, p.cpu_qos_maintenance, p.cpu_qos_background,
         p.cpu_qos_utility, p.cpu_qos_legacy, p.cpu_qos_user_initiated,
         p.cpu_qos_user_interactive]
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
