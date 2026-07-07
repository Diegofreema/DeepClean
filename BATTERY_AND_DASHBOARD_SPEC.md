# MemManager — Battery, Energy & Dashboard Upgrade Spec

Implementation spec for adding **battery management, per-app energy impact, honest
battery optimization, app self-efficiency, better virtual-memory reporting, and a
modern overview dashboard** to MemManager. Written to slot into the existing
`MemManagerKit/` Swift package and `MemManagerApp` SwiftUI target.

- **Derived from:** four cited research passes (2026-07-07). Sources inline as `[n]`;
  full list at the end.
- **Product stance (unchanged):** honest observability. No fake "boost" claims, no
  snake-oil. Every number we can't reproduce exactly is labeled an *approximation*.
- **Target:** Intel Macs, min macOS 13 Ventura, Swift 6.2, Developer-ID signed,
  **not sandboxed**.

---

## 0. The honest-observability constraints (read first)

These findings shape every design decision below. They are the load-bearing facts.

| # | Constraint | Consequence for the spec |
| --- | --- | --- |
| C1 | **No public API returns Activity Monitor's "Energy Impact".** It's a closed, model-specific weighted score computed via private `libsysmon`/`sysmond`. [2] | We compute our **own transparent approximation** and label it as such. |
| C2 | **`task_for_pid` (needed for another process's `task_power_info`) requires root + entitlement + SIP cooperation.** [2] | Per-app energy must come from **`proc_pid_rusage`** (same-user, no root), not `task_info`. |
| C3 | **`proc_pid_rusage` is same-user only, non-sandboxed only.** Other users' procs and `kernel_task` are invisible without root. [2] | Energy list shows same-user apps; we disclose the omission. Reuse the existing privileged helper only for an *optional* root mode later. |
| C4 | **No public API sets Low Power Mode**; only `sudo pmset -a lowpowermode 1`. [3] | We **read** LPM (`isLowPowerModeEnabled`, macOS 12+) and offer toggling only via the existing root helper, honestly labeled as a `pmset` shell-out. |
| C5 | **`IOPMCopyBatteryInfo` is explicitly unsupported on Intel** (Apple header). [1] | Use `IOPowerSources` for live state + `AppleSmartBattery` IORegistry for health/cycles. |
| C6 | **GPU/display/network energy cannot be attributed per-app without root.** [2] | Our energy score is **CPU + wakeups (+ disk I/O)** only; we state GPU/display/network are excluded. |
| C7 | **RAM purge as a "battery saver" is net-negative** (forces re-faults). [3] | Never present Free Up Memory as a battery optimization. Keep them separate. |
| C8 | **`MaxCapacity` means mAh on Intel but ~100 (percent) on Apple Silicon.** [1] | Compute health from `AppleRawMaxCapacity / DesignCapacity` for portability; fall back to `MaxCapacity` on Intel. |
| C9 | **Swift Charts vectorized `LinePlot`/`AreaPlot` are macOS 15+.** [4] | Use `LineMark`/`AreaMark` + small rolling buffers on our macOS 13 target. |
| C10 | **Exact "Memory Used"/"App Memory" formulas are undocumented approximations.** [4] | Keep current decomposition; don't promise byte-parity with Activity Monitor. |

---

## 1. Scope & phasing

Six workstreams, ordered so each builds on proven foundations and ships independently:

1. **Phase A — Battery reader** (`BatteryReader` in MemManagerKit). Lowest risk, high value.
2. **Phase B — Per-app energy** (extend the C shim + new `EnergySampler`).
3. **Phase C — App self-efficiency** (timer coalescing, occlusion pausing, App Nap). Do
   this *before* the UI grows, so new panels inherit the efficient pattern.
4. **Phase D — Virtual-memory reporting polish** (swap detail, compressed ratio, pressure
   dispatch source).
5. **Phase E — Overview dashboard** (Swift Charts, gauges, card grid).
6. **Phase F — Honest battery optimization actions** (surface high-drain apps, read LPM,
   optional root toggles via existing helper).

Each phase below gives: new files, exact APIs/keys, code sketches grounded in the current
types, verification, and honest-labeling requirements.

---

## 2. Phase A — Battery reader (`BatteryReader`)

### A.1 New files
- `Sources/MemManagerKit/BatterySnapshot.swift` — the model (mirrors `MemorySnapshot` style).
- `Sources/MemManagerKit/BatteryReader.swift` — the reader (pure Swift + IOKit; no C shim
  needed — IOKit imports cleanly into Swift).

### A.2 Data model

```swift
public struct BatterySnapshot: Sendable, Equatable {
    public let isPresent: Bool
    public let percent: Int              // 0...100, from IOPS Current/Max capacity
    public let isCharging: Bool
    public let isACPowered: Bool         // kIOPSPowerSourceStateKey == "AC Power"
    public let timeToEmpty: Int?         // minutes; nil when calculating (-1) or on AC
    public let timeToFull: Int?          // minutes; nil unless charging
    // From AppleSmartBattery IORegistry:
    public let cycleCount: Int?
    public let designCapacity: Int?      // mAh
    public let fullChargeCapacity: Int?  // mAh (AppleRawMaxCapacity, else MaxCapacity)
    public let healthPercent: Int?       // round(FCC / design * 100)
    public let temperature: Double?      // °C (raw / 100)
    public let voltage: Double?          // V (raw mV / 1000)
    public let amperage: Int?            // mA, signed (– = discharging)
    public let condition: String?        // kIOPSBatteryHealthKey (Intel): Good/Fair/Poor
    public let lowPowerMode: Bool        // ProcessInfo.isLowPowerModeEnabled
}
```

### A.3 Live state — IOKit Power Sources [1]

Import `IOKit.ps`. Memory rules: `takeRetainedValue()` on `IOPSCopyPowerSourcesInfo`
and `IOPSCopyPowerSourcesList` (Copy rule); `takeUnretainedValue()` on
`IOPSGetPowerSourceDescription` (Get rule). Guard every key — dictionaries are partial.

```swift
import IOKit.ps

func readPowerSource() -> [String: Any]? {
    guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef]
    else { return nil }
    for ps in list {
        guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue()
                        as? [String: Any] else { continue }
        if d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType { return d }
    }
    return nil
}
```

Keys (exact string values verified against `IOPSKeys.h`) [1]:
- `kIOPSCurrentCapacityKey` / `kIOPSMaxCapacityKey` — **percent (0–100)** via this API, not
  mAh. `percent = current / max * 100`.
- `kIOPSIsChargingKey` (Bool), `kIOPSPowerSourceStateKey` (`"AC Power"`/`"Battery Power"`).
- `kIOPSTimeToEmptyKey` / `kIOPSTimeToFullChargeKey` — minutes; **`-1` means "calculating"**
  → map to `nil`.
- `kIOPSBatteryHealthKey` — `"Good"/"Fair"/"Poor"`, **Intel-reliable**, best-effort. [1]

Optionally register `IOPSNotificationCreateRunLoopSource` for push updates (see Phase C —
prefer this over polling).

### A.4 Health / cycles — `AppleSmartBattery` IORegistry [1]

```swift
import IOKit

func readSmartBattery() -> [String: Any]? {
    let svc = IOServiceGetMatchingService(kIOMainPortDefault,
                  IOServiceMatching("AppleSmartBattery"))
    guard svc != 0 else { return nil }
    defer { IOObjectRelease(svc) }
    var props: Unmanaged<CFMutableDictionary>?
    guard IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
          let d = props?.takeRetainedValue() as? [String: Any] else { return nil }
    return d
}
```

Keys (IORegistry property names, **not** the `kIOPS…` percent keys) [1]:
- `"CycleCount"` (Int) — Intel-reliable.
- `"DesignCapacity"` (mAh) — Intel-reliable.
- `"AppleRawMaxCapacity"` (mAh, FCC) — **use this for health**, portable across Intel/ARM.
  Fall back to `"MaxCapacity"` only on Intel (where it's true mAh). **This is the key
  portability landmine — C8.**
- `"Temperature"` (÷100 = °C), `"Voltage"` (mV), `"Amperage"` (mA signed).
- `"PermanentFailureStatus"` (0 = OK), best-effort.

Health: `round(AppleRawMaxCapacity / DesignCapacity * 100)`. This is what SystemKit and
Stats compute. **Do not promise it matches Settings' "Maximum Capacity" exactly** — macOS
applies a rolling average + ~3–5% software buffer. Label it "Battery Health (raw)". [1]

### A.5 Permissions
None. No entitlement, no TCC prompt for a non-sandboxed Developer-ID app. Only the App
Sandbox would block these reads — and we're not sandboxed. Hardened Runtime (needed for
notarization) does **not** block them. [1]

### A.6 Verification
- Cross-check `percent`, `isCharging` against the menu-bar battery and `pmset -g batt`.
- Cross-check `cycleCount`, `healthPercent`, `condition` against **System Settings →
  Battery → Battery Health** and against **coconutBattery**.
- Unit test: on a desktop/CI with no battery, `readPowerSource()` returns nil →
  `isPresent == false`. Guard the whole UI on `isPresent`.

---

## 3. Phase B — Per-app energy impact (`EnergySampler`)

### B.1 The honest design (per C1–C3, C6)
We cannot get Activity Monitor's number. We compute a **transparent relative score** from
same-user `proc_pid_rusage` deltas, using the *same input shape* Activity Monitor uses
(CPU time + wakeups + disk I/O), and label it **"Energy Impact (approx.)"**. GPU, display,
and network are excluded and disclosed. [2]

### B.2 Extend the C shim
The shim already calls `proc_pid_rusage(pid, RUSAGE_INFO_V2, …)` for `ri_phys_footprint`
([ProcessMemoryReader](MemManagerKit/Sources/CSystemStats/CSystemStats.c):97). Bump to
**`RUSAGE_INFO_V4`** and surface the energy-relevant fields (all exist in the rusage_info
struct family; disk I/O requires ≥ V3) [2]:

Add to `cs_proc_info_t` in
[CSystemStats.h](MemManagerKit/Sources/CSystemStats/include/CSystemStats.h):
```c
uint64_t user_time_ns;        /* ri_user_time  (mach abs time units) */
uint64_t system_time_ns;      /* ri_system_time */
uint64_t interrupt_wakeups;   /* ri_interrupt_wkups */
uint64_t idle_wakeups;        /* ri_pkg_idle_wkups */
uint64_t diskio_bytesread;    /* ri_diskio_bytesread   (V3+) */
uint64_t diskio_byteswritten; /* ri_diskio_byteswritten (V3+) */
```
In `cs_list_processes`, change `struct rusage_info_v2` → `struct rusage_info_v4` and
`RUSAGE_INFO_V2` → `RUSAGE_INFO_V4`; copy the six fields. `ri_user_time`/`ri_system_time`
are in **mach absolute-time units** — convert with `mach_timebase_info` on the Swift side.
> ⚠️ Probe `ri_billed_energy`/`ri_energy_nj` (V6) at runtime if you want, but **expect
> zero on Intel** — do not depend on them. [2]

### B.3 `EnergySampler` (new, MemManagerKit)
Mirrors `CPUSampler`'s delta pattern: cumulative counters are only meaningful *between*
two reads. Keep a `[pid: previousCounters]` map; first read is baseline.

```swift
public struct ProcessEnergyInfo: Sendable, Identifiable {
    public let pid: Int32
    public let name: String
    public let cpuPercent: Double       // Δcpu_time / Δwall
    public let wakeups: UInt64          // Δinterrupt_wkups over interval
    public let energyScore: Double      // the approximation below
    public var id: Int32 { pid }
}

// Score mirrors the reverse-engineered pmenergy weighting [2]:
//   score = cpu_seconds + WAKEUP_COST * wakeups (+ small disk terms)
// WAKEUP_COST ≈ 2.0e-4  (each wakeup ≈ 200µs CPU-equivalent).
```

**Refinement (optional, model-accurate):** at launch, read this Mac's own coefficients
from `/usr/share/pmenergy/Mac-<board-id>.plist` (`energy_constants`, world-readable, no
root) and plug them into the score instead of the generic constant. Falls back to the
200µs constant if absent. [2]

### B.4 UI & labeling (mandatory honesty)
- New "Energy" panel: table of same-user processes sorted by `energyScore`, columns
  Process / CPU % / Wakeups / **Energy Impact (approx.)**.
- Footnote, always visible: *"Relative estimate from CPU time and wakeups for your own
  apps. Excludes GPU, display, and network. Not Activity Monitor's Energy Impact."* [2]
- "Quit" action per row (see Phase F) — the one genuinely useful battery action. [3]

### B.5 Verification
- Ordering (not absolute value) should track Activity Monitor's Energy tab for same-user
  apps — spin up a CPU-heavy process and confirm it rises to the top.
- Confirm cross-user/`kernel_task` rows are absent (expected per C3); note it in the UI.

---

## 4. Phase C — Make the app itself efficient (do before UI growth)

Apple's hard rule: an idle app should average **< 1 wakeup/sec**; forgotten timers are the
single biggest energy waste. [3] Retrofit the existing `MemoryMonitor` and apply the
pattern to every new monitor.

### C.1 Timer coalescing [3]
Current [MemoryMonitor](MemManagerKit/Sources/MemManagerApp/MemoryMonitor.swift) uses a
2 s `Timer` with no tolerance. Add tolerance ≥ 10 %:
```swift
t.tolerance = 0.2   // 10% of 2s — lets the OS batch our wakeup with others
```
For any `DispatchSourceTimer`, pass `leeway: .milliseconds(interval*0.1)`.

### C.2 Pause when not visible [3] — biggest single win
- **Windowed:** observe `NSWindow.didChangeOcclusionStateNotification`; stop the timer when
  `!window.occlusionState.contains(.visible)` (bitfield — use `.contains`, never `==`).
  In SwiftUI, gate on `@Environment(\.scenePhase)` — pause on `.background`/`.inactive`.
- **Menu-bar (`MenuBarExtra`):** only sample while the popover is open. The current app
  calls `monitor.start()` in the menu content's `.onAppear`; add a matching stop on
  disappear so a closed popover does zero work. This is the highest-leverage change for a
  menu-bar monitor. [4]

### C.3 App Nap [3]
Let App Nap throttle us when hidden — **do not** hold an activity assertion just to keep
sampling in the background. Only wrap genuinely user-initiated bursts (e.g. a disk scan)
in `ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason:)` /
`endActivity`, keeping the window short.

### C.4 QoS & background work [3]
Run sampling/aggregation on a `.utility` QoS queue; keep `.userInteractive` for foreground
refresh only. For deferrable periodic work (history flush, update checks) use
`NSBackgroundActivityScheduler` rather than a `Timer`.

### C.5 Memory hygiene [3]
- `[weak self]` in every timer block; `invalidate()` on teardown (already correct in
  `MemoryMonitor` — keep it).
- **Bounded ring buffers** for chart history (Phase E) — cap at N samples, drop oldest.
- Reuse formatters — already done via the shared `ByteFormat` enum; keep that pattern for
  any new `DateFormatter`/`NumberFormatter`.

### C.6 Verification
- Instruments → Time Profiler + the Activity Monitor **Energy** tab: MemManager's own
  Energy Impact should be low and **drop to ~idle when the window is occluded / popover
  closed**. Confirm < 1 wakeup/sec idle via `powermetrics` (dev machine, sudo).

---

## 5. Phase D — Better virtual-memory reporting

The C shim already reads `compressor_page_count`, `swap_total`, `swap_used`, and
`pressure_level`. Polish presentation and add detail. [4]

### D.1 Swap detail via `vm.swapusage` / `xsw_usage` [4]
The current shim reads swap via sysctl already; expose the extra fields for a richer panel:
`xsu_encrypted` (macOS encrypts swap by default) and page size. Sketch:
```swift
var swap = xsw_usage(); var size = MemoryLayout<xsw_usage>.stride
sysctlbyname("vm.swapusage", &swap, &size, nil, 0)   // xsu_total/used/avail/encrypted
```
Swap files live at `/private/var/vm/swapfile*` — there is **no sysctl for the path**; only
enumerate the directory if you want per-file sizes. Prefer the `vm.swapusage` numbers. [4]

### D.2 Compression ratio [4]
Add `total_uncompressed_pages_in_compressor` to the shim to show a compression ratio:
`uncompressed / compressor_page_count` (e.g. "2.3× — 4.1 GB compressed into 1.8 GB").
"Compressed" itself stays `compressor_page_count * page_size`.

### D.3 Memory pressure — add the dispatch source [4]
Keep polling `kern.memorystatus_vm_pressure_level` (current value for the gauge), **and**
register a `DispatchSource.makeMemoryPressureSource(eventMask: [.normal,.warning,.critical])`
to catch transitions instantly (fires only on change). Use it to flash the Overview pressure
card and optionally post a user notification on `.critical`.

### D.4 Honest presentation [4]
- Lead the memory card with **pressure**, not free bytes. "Unused RAM is wasted RAM";
  high "used" is normal.
- Show **Cached Files** visually distinct as *reclaimable* (freed on demand), not consumed.
- Explain Compressed (good — in-RAM) vs Swap Used (only concerning when growing under
  yellow/red). "Lack of RAM isn't a problem until pressure is non-green **and** swap is
  growing." This framing is the product's honesty differentiator. [4]

---

## 6. Phase E — Modern overview dashboard

### E.1 Navigation shell
Extend the existing `NavigationSplitView` sidebar (currently Memory / Processes / Disk
Space) with **Overview** (new, top), **Battery** (Phase A), **Energy** (Phase B). Overview
is the default selection.

### E.2 Overview layout [4]
`LazyVGrid` of cards with `GridItem(.adaptive(minimum: 260))`; each card a rounded
`.background(.regularMaterial)` container:
- **Memory card** — pressure pill (green/yellow/red) + used/total gauge + breakdown legend.
- **CPU card** — `.accessoryCircular` Gauge + live sparkline.
- **Battery card** — `.linearCapacity` Gauge (% full) + time remaining + health/cycles.
  Hidden when `!isPresent`.
- **Disk card** — capacity bar + "Scan" shortcut into the existing Space panel.
Lead the eye with the memory-pressure card per D.4.

### E.3 Live charts — Swift Charts (macOS 13+) [4]
Use `LineMark` + faint `AreaMark` over a **rolling buffer of ~60 samples** (`(Date, Double)`).
Constraints from the research:
- **Do not use `LinePlot`/`AreaPlot`** — macOS 15+ only. **C9.**
- Keep buffers small (60–120 pts). Perf degrades badly past ~20k points.
- `.drawingGroup(opaque: true)` for Metal rasterization; `.animation(nil, value:)` to avoid
  per-tick animation; **throttle chart refresh to ~1 Hz** even if sampling is faster.

```swift
Chart(samples) { s in
    LineMark(x: .value("t", s.t), y: .value("v", s.value))
    AreaMark(x: .value("t", s.t), y: .value("v", s.value)).opacity(0.15)
}
.chartYScale(domain: 0...100).chartXAxis(.hidden)
.drawingGroup(opaque: true).animation(nil, value: samples.count)
```

### E.4 Gauges [4]
`Gauge(value:in:)` with `.gaugeStyle(.accessoryCircular)` for CPU/memory rings,
`.linearCapacity` for battery/disk bars. Dynamic `.tint(value > 80 ? .red : value > 50 ?
.yellow : .green)` to encode health at a glance.

### E.5 Menu-bar popover parity [4]
Give `MenuBarExtra` (`.window` style) a compact version of the Overview (gauges +
sparklines) driven by the same `@Published` stats. If Ventura's `MenuBarExtra` proves
buggy for live labels, `NSStatusItem` is the proven fallback (what Stats/iStat use) — but
try `MenuBarExtra` first.

### E.6 References [4]
Study **Stats** (github.com/exelban/stats — open source, closest architecture) for module
structure and live widgets; **iStat Menus 7** for glanceable density. Good-dashboard
principles: color-coded health states, sparkline trend + current value paired per metric,
dense but scannable.

---

## 7. Phase F — Honest battery optimization actions

Surface only legitimate actions; label mechanisms plainly. [3]

### F.1 Read Low Power Mode [3]
`ProcessInfo.processInfo.isLowPowerModeEnabled` (macOS 12+, fine on Ventura). Observe
`Notification.Name.NSProcessInfoPowerStateDidChange` — **do not poll in a tight loop**
(documented deadlock). Show an LPM badge on the Battery card.

### F.2 Surface high-drain apps (the best real action) [3]
Reuse the Phase B Energy list. Let the user **Quit** an offending same-user app
(`NSRunningApplication.terminate()` / `.forceTerminate()`). This is the single most
effective, honest battery action — no placebo.

### F.3 Optional root toggles via the existing helper [3, C4]
The repo already ships a privileged XPC helper. Optionally extend it to shell out to
`pmset` for Low Power Mode:
- Read (no root): `pmset -g` → parse the `lowpowermode` line.
- Set (root, via helper): `pmset -a lowpowermode 1|0`.
Label it exactly: *"Toggles macOS Low Power Mode via `pmset` (requires admin)."* Not an API.
Keep this behind the same approval gate as the existing purge action.

### F.4 What to **avoid** (write these into review checklist) [3]
- ❌ RAM purge marketed as battery saving (net-negative — C7). Free Up Memory stays a
  *memory* tool with its existing honest caveats.
- ❌ "Battery booster"/one-click optimizer placebos.
- ❌ Display-brightness control via private `DisplayServices`/IOKit — fragile, undocumented,
  version-breaking. **Out of scope**; only revisit if a supported path appears.
- ❌ Persistent always-on agents that add their own energy cost.

---

## 8. Implementation order & dependencies

```
Phase C (efficiency retrofit)  ──┐  do first: cheap, de-risks everything after
Phase A (BatteryReader)  ────────┼─→ Phase E (Overview needs A+D data)
Phase D (VM reporting polish) ───┘
Phase B (EnergySampler) ─────────────→ Phase F (optimization reuses B's list)
```

Suggested commits (the repo has no history yet — this is also the moment to establish it):
1. `chore: commit existing foundation` (memory + disk + icon — currently uncommitted).
2. `perf: coalesce timers, pause monitors when occluded` (Phase C).
3. `feat: BatteryReader (IOKit power sources + AppleSmartBattery)` (Phase A) + tests.
4. `feat: extend rusage to V4; EnergySampler approximation` (Phase B) + tests.
5. `feat: swap detail, compression ratio, pressure dispatch source` (Phase D).
6. `feat: Overview dashboard with Swift Charts + gauges` (Phase E).
7. `feat: honest battery actions (read LPM, quit high-drain apps)` (Phase F).

---

## 9. Testing & verification plan

| Area | Method | Oracle |
| --- | --- | --- |
| Battery live state | unit + manual | menu-bar battery, `pmset -g batt` |
| Battery health/cycles | manual | System Settings → Battery, coconutBattery |
| No-battery machines | unit | `isPresent == false`, UI hidden |
| Energy ordering | manual | Activity Monitor Energy tab (ordering, not value) |
| rusage V4 fields | unit | non-zero `user_time`/`wakeups` for a busy same-user proc |
| Swap/compression | unit + manual | `sysctl vm.swapusage`, Activity Monitor Memory |
| Pressure source | manual | trigger memory load, expect `.warning`/`.critical` |
| App's own energy | Instruments | idle < 1 wakeup/s; drops to idle when occluded |
| Charts perf | manual | smooth at 60-pt buffer, ~1 Hz refresh |

Extend the `memstat` CLI with `memstat battery` and `memstat energy` subcommands (mirroring
the existing `memstat scan`) so both readers are diffable against `pmset`/Activity Monitor
without launching the GUI. Add XCTest cases alongside the existing 15.

---

## 10. Risks & uncertainties to validate on-device

- ⚠️ `ri_billed_energy`/`ri_energy_nj` likely **zero on Intel** — probe, don't depend. [2]
- ⚠️ `pmenergy` plist schema (from 2015 reverse-engineering) may differ on macOS 13 —
  read the actual file on a test Mac before trusting coefficients; fall back to the
  constant. [2]
- ⚠️ Health % won't bit-match Settings (Apple's smoothing buffer). Label "raw". [1]
- ⚠️ Pressure color↔sysctl is a correlation, not documented API — call it "pressure
  level", not "the Activity Monitor graph". [4]
- ⚠️ `MenuBarExtra` live-label bugs on Ventura — fall back to `NSStatusItem` if needed. [4]
- ⚠️ Compile-check Darwin-imported `xsw_usage` field names / `boolean_t` on the SDK. [4]

---

## 11. Sources

**[1] Battery IOKit** — Apple `IOPowerSources.h` / `IOPSKeys.h` / `IOPMLib.h` (opensource-apple
mirror); Apple Dev Forums 712711, 128048; exelban/stats `Battery/readers.swift`;
beltex/SystemKit `Battery.swift`; Hammerspoon PR #3200; Apple Support 102589;
Eclectic Light (entitlements); darrylmorley/whatbattery.

**[2] Per-app energy** — Nethercote/Mozilla "What does Activity Monitor's Energy Impact
measure" (2015); Firefox Source Docs (Activity Monitor & top, powermetrics);
apple-oss-distributions/xnu `bsd/sys/resource.h` (rusage_info v4/v5/v6); Apple Dev Forums
655349, 30522; HackTricks (dangerous entitlements); attilathedud/macos_task_for_pid;
Embedded Intelligence (macOS Energy Impact); github.com/exelban/stats.

**[3] Optimization & app efficiency** — Apple *Energy Efficiency Guide for Mac Apps*
(Timers, App Nap, SchedulingBackgroundActivity, PrioritizeWorkAtTheAppLevel,
MonitoringEnergyUsage); Apple Support 101613 (Low Power Mode), Activity Monitor Energy
guide, mac-help battery/energy; Macworld (Monterey LPM); `ProcessInfo.isLowPowerModeEnabled`
docs; DSSW `pmset` reference; MacPaw memory-cleaner critique; nriley/brightness.

**[4] VM reporting & dashboard UI** — xnu `vm_statistics.h`; Apple docs
`compressor_page_count`, MenuBarExtra, Gauge; novov "Mixed Memories"; greggant "How Memory
Works in macOS"; Apple Support (memory usage); newosxbook "No pressure, Mon!"; xnu
`memorystatus_notify.md`; Apple `DISPATCH_SOURCE_TYPE_MEMORYPRESSURE`; Apple Dev Forums
728636, 740314, 735687 (Swift Charts perf); WWDC24 10155 (vectorized charts, macOS 15+);
Use Your Loaf / Sarunw (Gauge); Bjango iStat Menus 7; github.com/exelban/stats;
Cocoa with Love (sysctl wrapper); itchyny swapusage gist.
```
