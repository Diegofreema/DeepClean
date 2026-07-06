import Foundation
import HelperShared

// MemManagerHelper — the privileged daemon.
//
// Installed by the app via SMAppService.daemon(plistName:), launched on demand by
// launchd as ROOT when a client connects to our mach service. The exposed surface
// is deliberately minimal (version + purge); there is no arbitrary-command path.

/// Implements the XPC protocol. Every method here runs as root — keep it tiny.
final class HelperService: NSObject, HelperXPCProtocol {
    func version(reply: @escaping (String) -> Void) {
        reply(helperVersion)
    }

    func purge(reply: @escaping (Int32, String) -> Void) {
        // Fixed absolute path — never derived from client input.
        let purgeURL = URL(fileURLWithPath: "/usr/sbin/purge")

        guard FileManager.default.isExecutableFile(atPath: purgeURL.path) else {
            return reply(-1, "/usr/sbin/purge not found (install Xcode command line tools)")
        }

        let process = Process()
        process.executableURL = purgeURL
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(decoding: data, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            reply(process.terminationStatus, output)
        } catch {
            reply(-1, "failed to launch purge: \(error.localizedDescription)")
        }
    }
}

final class ListenerDelegate: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener,
                  shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        // The listener-level code-signing requirement (set below) already rejects
        // unsigned/foreign clients before this is called.
        connection.exportedInterface = NSXPCInterface(with: HelperXPCProtocol.self)
        connection.exportedObject = HelperService()
        connection.resume()
        return true
    }
}

let delegate = ListenerDelegate()
let listener = NSXPCListener(machServiceName: HelperConstants.machServiceName)
listener.delegate = delegate

// Only accept clients signed by our team (Apple Development now, Developer ID later).
if #available(macOS 13.0, *) {
    listener.setConnectionCodeSigningRequirement(HelperConstants.signingRequirement)
}

listener.resume()
RunLoop.main.run()
