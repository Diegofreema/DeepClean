import Foundation
import ServiceManagement
import HelperShared

// spikectl — Phase 0 spike driver.
//
// Runs as the main executable of MemManagerSpike.app (SMAppService requires the
// caller to live inside an app bundle whose Contents/Library/LaunchDaemons holds
// the daemon plist). Subcommands:
//
//   register    Register the root helper daemon with launchd (may need approval
//               in System Settings > General > Login Items & Extensions)
//   unregister  Remove the daemon registration
//   status      Show the daemon's SMAppService status
//   version     Round-trip XPC call to the running helper
//   purge       Run /usr/sbin/purge as root via the helper, show before/after RAM

func describe(_ status: SMAppService.Status) -> String {
    switch status {
    case .notRegistered: return "notRegistered"
    case .enabled: return "enabled"
    case .requiresApproval: return "requiresApproval (approve in System Settings > General > Login Items & Extensions)"
    case .notFound: return "notFound (plist/executable missing from bundle, or app not in a valid location)"
    @unknown default: return "unknown(\(status.rawValue))"
    }
}

func freeMemoryEstimate() -> UInt64 {
    // Lightweight free-RAM readout for the before/after display, via `vm_stat`-free
    // host_statistics64 would need the MemManagerKit dependency; use sysctl pages instead.
    var pageSize: UInt64 = 0
    var len = MemoryLayout<UInt64>.size
    sysctlbyname("hw.pagesize", &pageSize, &len, nil, 0)
    var freePages: UInt32 = 0
    var len32 = MemoryLayout<UInt32>.size
    sysctlbyname("vm.page_free_count", &freePages, &len32, nil, 0)
    return UInt64(freePages) * pageSize
}

func formatBytes(_ bytes: UInt64) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .memory)
}

let service = SMAppService.daemon(plistName: HelperConstants.daemonPlistName)
let command = CommandLine.arguments.dropFirst().first ?? "status"

switch command {
case "register":
    do {
        try service.register()
        print("register: OK — status now \(describe(service.status))")
    } catch {
        print("register: FAILED — \(error.localizedDescription)")
        print("status: \(describe(service.status))")
        exit(1)
    }

case "unregister":
    do {
        try service.unregister()
        print("unregister: OK")
    } catch {
        print("unregister: FAILED — \(error.localizedDescription)")
        exit(1)
    }

case "status":
    print("daemon status: \(describe(service.status))")

case "version":
    let semaphore = DispatchSemaphore(value: 0)
    Task {
        do {
            let v = try await HelperClient().version()
            print("helper version: \(v)")
        } catch {
            print("version call FAILED — \(error.localizedDescription)")
            exit(1)
        }
        semaphore.signal()
    }
    semaphore.wait()

case "purge":
    let semaphore = DispatchSemaphore(value: 0)
    Task {
        let before = freeMemoryEstimate()
        print("free before: \(formatBytes(before))")
        do {
            let (code, output) = try await HelperClient().purge()
            // purge can take a few seconds; give the VM a moment to settle.
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            let after = freeMemoryEstimate()
            print("purge exit code: \(code)\(output.isEmpty ? "" : " — \(output)")")
            print("free after:  \(formatBytes(after))")
            if after > before {
                print("reclaimed:   \(formatBytes(after - before))")
            } else {
                print("reclaimed:   none visible (this is normal — freed pages may be reused immediately)")
            }
        } catch {
            print("purge call FAILED — \(error.localizedDescription)")
            exit(1)
        }
        semaphore.signal()
    }
    semaphore.wait()

default:
    print("usage: spikectl [register|unregister|status|version|purge]")
    exit(2)
}
