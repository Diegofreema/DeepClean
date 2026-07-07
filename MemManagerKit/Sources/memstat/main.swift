import Foundation
import MemManagerKit

// Verification CLI: prints the memory breakdown so it can be diffed against `vm_stat`,
// `sysctl vm.swapusage`, and Activity Monitor on the same machine.
// `memstat scan <path>` prints a disk-usage breakdown diffable against `du -sh`.
// `memstat battery` prints battery state diffable against `pmset -g batt` / coconutBattery.

if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "battery" {
    let b = BatteryReader().snapshot()
    print("Battery")
    print("  present:         \(b.isPresent)")
    print("  low power mode:  \(b.lowPowerMode)")
    guard b.isPresent else {
        print("  (no internal battery on this machine)")
        exit(0)
    }
    print("  charge:          \(b.percent)%")
    print("  charging:        \(b.isCharging)")
    print("  power source:    \(b.isACPowered ? "AC" : "Battery")")
    if let m = b.timeToEmpty { print("  time to empty:   \(m / 60)h \(m % 60)m") }
    if let m = b.timeToFull  { print("  time to full:    \(m / 60)h \(m % 60)m") }
    func line(_ label: String, _ value: String?) {
        if let value { print("  \(label.padding(toLength: 16, withPad: " ", startingAt: 0)) \(value)") }
    }
    line("cycle count", b.cycleCount.map(String.init))
    line("design cap", b.designCapacity.map { "\($0) mAh" })
    line("full charge", b.fullChargeCapacity.map { "\($0) mAh" })
    line("health (raw)", b.healthPercent.map { "\($0)%" })
    line("condition", b.condition)
    line("temperature", b.temperature.map { String(format: "%.1f °C", $0) })
    line("voltage", b.voltage.map { String(format: "%.2f V", $0) })
    line("amperage", b.amperage.map { "\($0) mA" })
    exit(0)
}

if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "energy" {
    let sampler = EnergySampler()
    let c = sampler.coefficients
    _ = sampler.sample()                       // baseline
    Thread.sleep(forTimeInterval: 2.0)
    guard let rows = sampler.sample(limit: 15) else {
        print("energy: no reading"); exit(1)
    }
    print("Energy Impact — Activity Monitor's formula, sampled over 2s, same-user processes")
    print("board: \(c.boardID ?? "?") · coefficients: \(c.sourceFile ?? "built-in fallback")")
    print("weights: cpu=\(c.cpuTime) wakeup=\(c.cpuWakeups) qos_bg=\(c.qosBackground) disk_r=\(c.diskRead)")
    print("Excludes per-process network (needs root); GPU weight is \(c.gpuTime).\n")
    let head = "  " + "PROCESS".padding(toLength: 26, withPad: " ", startingAt: 0)
        + "CPU%".padding(toLength: 8, withPad: " ", startingAt: 0)
        + "WKUPS/s".padding(toLength: 10, withPad: " ", startingAt: 0) + "IMPACT"
    print(head)
    for r in rows {
        let name = r.name.padding(toLength: 26, withPad: " ", startingAt: 0)
        let cpu = String(format: "%.0f%%", r.cpuCores * 100).padding(toLength: 8, withPad: " ", startingAt: 0)
        let wk = String(format: "%.0f", r.wakeupsPerSecond).padding(toLength: 10, withPad: " ", startingAt: 0)
        let impact = String(format: "%.1f", r.energyImpact)
        print("  \(name)\(cpu)\(wk)\(impact)")
    }
    exit(0)
}

if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "scan" {
    let path = CommandLine.arguments.count >= 3
        ? CommandLine.arguments[2]
        : FileManager.default.homeDirectoryForCurrentUser.path
    let url = URL(fileURLWithPath: path)
    let scanner = DiskScanner()
    let start = Date()
    let root = try scanner.scan(url) { p in
        FileHandle.standardError.write(Data("\r  \(p.filesScanned) files, \(ByteFormat.disk(p.bytesScanned))   ".utf8))
    }
    FileHandle.standardError.write(Data("\r".utf8))
    print("Scanned \(root.url.path) in \(String(format: "%.1fs", Date().timeIntervalSince(start)))")
    print("  total:   \(ByteFormat.disk(root.size))  (\(root.size) bytes allocated — compare: du -sk)")
    print("  files:   \(root.fileCount)")
    print("  skipped: \(scanner.skippedDirectories) unreadable directories")
    print("")
    print("Biggest items")
    for item in root.children.prefix(15) {
        let size = ByteFormat.disk(item.size).padding(toLength: 10, withPad: " ", startingAt: 0)
        print("  \(size) \(item.name)\(item.isDirectory ? "/" : "")")
    }
    print("")
    print("Largest files")
    for file in scanner.largestFiles.prefix(10) {
        let size = ByteFormat.disk(file.size).padding(toLength: 10, withPad: " ", startingAt: 0)
        print("  \(size) \(file.url.path)")
    }
    exit(0)
}

let snap = MemoryReader().snapshot()

func row(_ label: String, _ bytes: UInt64) {
    let padded = label.padding(toLength: 16, withPad: " ", startingAt: 0)
    print("  \(padded) \(ByteFormat.string(bytes))")
}

print("Memory")
print("  read ok:         \(snap.isValid)")
print("  page size:       \(snap.pageSize) bytes")
row("total (RAM)", snap.total)
print("  pressure:        \(snap.pressure.label)")
print("")
print("Used = App + Wired + Compressed")
row("used", snap.used)
row("  app memory", snap.appMemory)
row("  wired", snap.wired)
row("  compressed", snap.compressed)
if let ratio = snap.compressionRatio {
    print(String(format: "    compression:   %.2fx (%@ logical)",
                 ratio, ByteFormat.string(snap.uncompressed)))
}
print("")
row("cached files", snap.cachedFiles)
row("free", snap.free)
row("active", snap.active)
row("inactive", snap.inactive)
row("speculative", snap.speculative)
row("purgeable", snap.purgeable)
print("")
print("Swap")
row("swap used", snap.swapUsed)
row("swap total", snap.swapTotal)
print("  encrypted:       \(snap.swapEncrypted)")
print("")
print(String(format: "  used fraction:   %.1f%%", snap.usedFraction * 100))

print("")
print("Top memory consumers (phys_footprint)")
for (i, p) in ProcessMemoryReader().topConsumers(limit: 10).enumerated() {
    let rank = String(format: "%2d.", i + 1)
    let name = p.name.padding(toLength: 24, withPad: " ", startingAt: 0)
    let size = ByteFormat.string(p.physFootprint).padding(toLength: 10, withPad: " ", startingAt: 0)
    print("  \(rank) \(name) \(size) pid \(p.pid)")
}

print("")
print("CPU (sampled over 1s)")
let cpuSampler = CPUSampler()
_ = cpuSampler.sample()          // baseline
Thread.sleep(forTimeInterval: 1.0)
if let cpu = cpuSampler.sample() {
    print(String(format: "  total usage:     %.1f%% across %d cores", cpu.totalUsage * 100, cpu.coreCount))
    let perCore = cpu.perCoreUsage.map { String(format: "%.0f%%", $0 * 100) }.joined(separator: " ")
    print("  per core:        \(perCore)")
}
let load = SystemInfo.loadAverage()
print(String(format: "  load avg:        %.2f %.2f %.2f", load.one, load.five, load.fifteen))
let up = SystemInfo.uptime()
print(String(format: "  uptime:          %.1f hours", up / 3600))
