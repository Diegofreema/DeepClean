import Foundation

/// Constants shared between the app and the privileged helper.
public enum HelperConstants {
    /// Mach service name — must match the LaunchDaemons plist `MachServices` key.
    public static let machServiceName = "com.netpro.memmanager.helper"

    /// launchd plist file name inside the app's Contents/Library/LaunchDaemons.
    public static let daemonPlistName = "com.netpro.memmanager.helper.plist"

    /// Development team whose signature the two sides require of each other.
    /// NOTE: this is the cert's OU (NETPRO INTERNATIONAL LLC team ID), not the
    /// personal ID that appears in the Apple Development cert's CN.
    public static let teamID = "B9ZTZA299S"

    /// Code-signing requirement each side applies to the other over XPC:
    /// any Apple-issued cert whose leaf OU is our team. Works for both
    /// Apple Development (spike) and Developer ID (production) signatures.
    public static let signingRequirement =
        #"anchor apple generic and certificate leaf[subject.OU] = "\#(teamID)""#
}

/// The privileged operations the helper exposes. Deliberately tiny: version + purge.
/// No arbitrary-command surface.
@objc public protocol HelperXPCProtocol {
    /// Reports the helper's version so the app can detect stale installs.
    func version(reply: @escaping (String) -> Void)

    /// Runs `/usr/sbin/purge` as root. Replies with the exit code and any output.
    func purge(reply: @escaping (Int32, String) -> Void)
}

/// The helper build version, reported over XPC.
public let helperVersion = "0.1.0"
