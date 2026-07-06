import Foundation
import CSystemStats

/// CPU usage over one sampling interval.
public struct CPUSample: Sendable, Equatable {
    /// Per-core usage, 0...1, in kernel core order.
    public let perCoreUsage: [Double]
    /// Mean usage across all cores, 0...1.
    public let totalUsage: Double

    public var coreCount: Int { perCoreUsage.count }
}

/// Computes CPU usage from deltas of `host_processor_info(PROCESSOR_CPU_LOAD_INFO)` ticks.
///
/// The kernel exposes *cumulative* ticks, so usage is only meaningful between two
/// reads: the first `sample()` establishes a baseline and returns `nil`; every
/// subsequent call returns usage since the previous call. Not thread-safe —
/// use one sampler per polling loop.
public final class CPUSampler {
    private var previous: [cs_cpu_ticks_t]?

    public init() {}

    /// Usage since the previous call, or `nil` on the first call (baseline) or on read failure.
    public func sample() -> CPUSample? {
        var buffer = [cs_cpu_ticks_t](repeating: cs_cpu_ticks_t(), count: 128)
        let count = Int(cs_read_cpu_ticks(&buffer, 128))
        guard count > 0 else { return nil }
        let current = Array(buffer.prefix(count))

        defer { previous = current }
        guard let prev = previous, prev.count == current.count else { return nil }

        var usages: [Double] = []
        usages.reserveCapacity(count)
        for (p, c) in zip(prev, current) {
            let busy = (c.user &- p.user) &+ (c.system &- p.system) &+ (c.nice &- p.nice)
            let idle = c.idle &- p.idle
            let total = busy &+ idle
            usages.append(total > 0 ? Double(busy) / Double(total) : 0)
        }

        let mean = usages.reduce(0, +) / Double(usages.count)
        return CPUSample(perCoreUsage: usages, totalUsage: mean)
    }
}

/// Miscellaneous system-level readings used by the monitors.
public enum SystemInfo {
    /// 1-, 5-, and 15-minute load averages.
    public static func loadAverage() -> (one: Double, five: Double, fifteen: Double) {
        var loads = [Double](repeating: 0, count: 3)
        guard getloadavg(&loads, 3) == 3 else { return (0, 0, 0) }
        return (loads[0], loads[1], loads[2])
    }

    /// Seconds since boot, from `kern.boottime`.
    public static func uptime() -> TimeInterval {
        var tv = timeval()
        var len = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &tv, &len, nil, 0) == 0, tv.tv_sec > 0 else {
            return ProcessInfo.processInfo.systemUptime
        }
        let boot = Date(timeIntervalSince1970: TimeInterval(tv.tv_sec))
        return Date().timeIntervalSince(boot)
    }
}
