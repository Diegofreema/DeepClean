import Foundation
import MemManagerKit

// Verification CLI: prints the memory breakdown so it can be diffed against `vm_stat`,
// `sysctl vm.swapusage`, and Activity Monitor on the same machine.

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
