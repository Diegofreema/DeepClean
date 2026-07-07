import Foundation
import IOKit

/// The energy coefficients macOS itself uses to compute Activity Monitor's "Energy Impact",
/// loaded from `/usr/share/pmenergy/<board-id>.plist` (or `default.plist`). These are the
/// real per-model weights — CPU time, per-QoS multipliers, wakeups, disk I/O, GPU, network —
/// world-readable, no root required.
///
/// We can read every input to this formula *except* per-process network and GPU without
/// elevated privileges. On the machines that use `default.plist`, `kgpu_time` is 0, so GPU
/// contributes nothing anyway; network (packet-weighted) is the one term we must omit.
public struct EnergyCoefficients: Sendable, Equatable {
    public var cpuTime: Double
    public var cpuWakeups: Double
    public var diskRead: Double
    public var diskWritten: Double
    public var gpuTime: Double
    public var networkSentPackets: Double
    public var networkRecvPackets: Double

    public var qosDefault: Double
    public var qosMaintenance: Double
    public var qosBackground: Double
    public var qosUtility: Double
    public var qosLegacy: Double
    public var qosUserInitiated: Double
    public var qosUserInteractive: Double

    /// Whether these came from the on-disk model plist (`true`) or the built-in fallback.
    public var loadedFromDisk: Bool

    /// The board id this Mac reports (e.g. "Mac-E1008331FDC96864"), for display/debug.
    public var boardID: String?

    /// The plist actually loaded (board-specific or `default.plist`), or nil for the fallback.
    public var sourceFile: String?

    /// Matches Apple's `default.plist` — used when the on-disk plists can't be read.
    public static let fallback = EnergyCoefficients(
        cpuTime: 1, cpuWakeups: 2.0e-4, diskRead: 4.5e-10, diskWritten: 2.4e-10,
        gpuTime: 0, networkSentPackets: 4.0e-6, networkRecvPackets: 4.0e-6,
        qosDefault: 1, qosMaintenance: 1, qosBackground: 0.8, qosUtility: 1,
        qosLegacy: 1, qosUserInitiated: 1, qosUserInteractive: 1,
        loadedFromDisk: false, boardID: nil, sourceFile: nil)

    /// Load this Mac's coefficients, falling back to `default.plist` and then the built-in.
    public static func load() -> EnergyCoefficients {
        let board = Self.boardID()
        let dir = "/usr/share/pmenergy"
        let candidates = [board.map { "\(dir)/\($0).plist" }, "\(dir)/default.plist"]
            .compactMap { $0 }

        for path in candidates {
            guard let dict = NSDictionary(contentsOfFile: path),
                  let c = dict["energy_constants"] as? [String: Any] else { continue }
            func v(_ key: String, _ fallback: Double) -> Double {
                (c[key] as? NSNumber)?.doubleValue ?? fallback
            }
            let f = EnergyCoefficients.fallback
            return EnergyCoefficients(
                cpuTime: v("kcpu_time", f.cpuTime),
                cpuWakeups: v("kcpu_wakeups", f.cpuWakeups),
                diskRead: v("kdiskio_bytesread", f.diskRead),
                diskWritten: v("kdiskio_byteswritten", f.diskWritten),
                gpuTime: v("kgpu_time", f.gpuTime),
                networkSentPackets: v("knetwork_sent_packets", f.networkSentPackets),
                networkRecvPackets: v("knetwork_recv_packets", f.networkRecvPackets),
                qosDefault: v("kqos_default", f.qosDefault),
                // No kqos_maintenance in the plists — treat as background-tier.
                qosMaintenance: v("kqos_maintenance", v("kqos_background", f.qosMaintenance)),
                qosBackground: v("kqos_background", f.qosBackground),
                qosUtility: v("kqos_utility", f.qosUtility),
                qosLegacy: v("kqos_legacy", f.qosLegacy),
                qosUserInitiated: v("kqos_user_initiated", f.qosUserInitiated),
                qosUserInteractive: v("kqos_user_interactive", f.qosUserInteractive),
                loadedFromDisk: true,
                boardID: board,
                sourceFile: path)
        }

        var f = EnergyCoefficients.fallback
        f.boardID = board
        return f
    }

    /// This Mac's `board-id` from the IOKit platform expert (e.g. "Mac-E1008331FDC96864").
    static func boardID() -> String? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault,
                                                  IOServiceMatching("IOPlatformExpertDevice"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard let value = IORegistryEntryCreateCFProperty(
                service, "board-id" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() else { return nil }
        if let data = value as? Data {
            // Stored as a NUL-terminated C string in a data blob.
            return String(cString: [UInt8](data) + [0])
        }
        return value as? String
    }
}
