# MemManager — Handoff

Native macOS **memory & performance** app for **Intel (x86_64)** Macs. Derived from
`CleanMyMac_Functional_Spec.md`, scoped to memory management + monitors, **malware/protection
dropped**. Honest-observability product direction (no fake "boost" claims).

- **Approved plan:** `/Users/mac/.claude/plans/deep-research-on-the-fluttering-hopcroft.md`
- **Full architecture/plan:** `IMPLEMENTATION_PLAN.md` (broader, pre-scoping)
- **Next upgrade spec:** `BATTERY_AND_DASHBOARD_SPEC.md` (battery reader, per-app energy,
  app self-efficiency, VM-reporting polish, overview dashboard — cited, step-by-step)
- **Code:** `MemManagerKit/` (Swift package)
- **Last verified on:** Intel Mac, macOS 26.5.1, Swift 6.2, `2026-07-06`

## Confirmed product decisions

- **Min OS:** macOS 13 (Ventura). Keep code macOS-13-safe (e.g. no `@Observable`, no
  `.background.secondary` ShapeStyle — both are macOS 14+).
- **Scope:** memory-centric + menu-bar monitors. Out: full maintenance-task suite,
  login-item management, cleanup/apps/cloud modules.
- **Free Up RAM:** honest diagnostic + optional purge. It only wraps `sudo /usr/sbin/purge`
  (no public API to free system memory); weak/counterproductive on modern macOS; most visible
  on Intel — hence the Intel focus. Never present it as a speed boost.
- **Distribution:** Developer ID + notarized (NOT Mac App Store — SMC temps, purge, and the
  privileged helper all need direct distribution).

## Status by phase

| Phase | What | State |
| --- | --- | --- |
| 0 | SwiftPM workspace, XPC privileged helper, code-sign pinning, `purge` round-trip | ✅ proven live (10.7 GB reclaimed) |
| 1 | Memory reader, top-consumer reader, CPU sampler | ✅ verified vs `vm_stat`/`top`; 8 tests pass |
| 2 | SwiftUI app: memory breakdown UI, honest Free Up flow | ✅ builds, runs stable |
| +  | Menu-bar monitor (`MenuBarExtra`) | ✅ built |
| +  | In-app helper install flow (SMAppService) | ✅ built; needs user approval to run purge |
| +  | Disk Space panel (Space-Lens-style scanner) | ✅ built; scan total matches `du -sk` byte-for-byte; 7 tests |
| — | Commit history | ⚠️ **nothing committed yet** (no commits on `main`) |

## Layout (`MemManagerKit/`)

```
Sources/
  CSystemStats/       C shim: host_statistics64, sysctl, proc_pid_rusage, host_processor_info
  MemManagerKit/      MemorySnapshot, MemoryReader, ProcessMemoryReader, CPUSampler, ByteFormat,
                      DiskScanner (DiskItem tree, LargeFile, VolumeInfo)
  HelperShared/       XPC protocol (version/purge only), HelperClient, signing constants
  MemManagerHelper/   privileged root daemon (runs /usr/sbin/purge)
  spikectl/           Phase-0 CLI driver (register/status/version/purge)
  memstat/            verification CLI (diff against vm_stat/top; `memstat scan <path>` vs du)
  MemManagerApp/      SwiftUI app (window + MenuBarExtra + helper install flow + SpaceView/DiskScanModel)
Tests/MemManagerKitTests/   15 XCTest cases
scripts/
  make-app.sh         build+sign MemManager.app (embeds helper + daemon plist + icon)
  make-icon.sh        regenerate Resources/AppIcon.icns (drawn in code: make-icon.swift)
  make-spike-app.sh   build+sign the Phase-0 spike bundle
  spike-manual.sh     manual launchd bootstrap of the helper (dev proof; needs sudo)
  SPIKE.md            Phase-0 spike notes
```

## Build & run

```sh
cd MemManagerKit

swift build && swift test          # library + 15 tests
swift run memstat                  # print memory/CPU breakdown (compare to `vm_stat`, `top`)
swift run memstat scan ~/Documents # disk-usage breakdown (compare to `du -sk`)

./scripts/make-app.sh              # build + sign MemManager.app (keychain prompt: "Always Allow")
cp -R build/MemManager.app /Applications/ && open /Applications/MemManager.app
```

The app must live in **/Applications** for the SMAppService daemon to register.

### Completing the in-app Free Up flow (one manual gate)

1. App → Memory panel (or menu-bar dropdown) → **Free Up…** → **Install Helper…**
2. macOS opens **System Settings → General → Login Items & Extensions** → enable **MemManager**
   under "Allow in the Background".
3. Sheet flips to **Installed and ready** → **Free Up Memory** runs the real purge.

## Verification evidence

- Memory breakdown matches `vm_stat` exactly (active/wired/purgeable/compressed page counts).
- Top consumers match `top -o mem` (`ri_phys_footprint` == Activity Monitor "Memory").
- CPU sampler matches `top` CPU usage.
- Phase-0 spine proven: XPC `version` reply + root `purge` exit 0, daemon ran as root.

## Gotchas / lessons (READ before touching signing or the helper)

- **Team ID is the cert OU, not the CN.** Apple Development cert CN shows a personal id
  (`7FQ9T77266`); the real team OU is **`B9ZTZA299S`**. The XPC code-sign pin
  (`HelperConstants.teamID` / `signingRequirement`) MUST use the OU or the helper silently
  rejects its own app. This bug cost time — see git-less history / `SPIKE.md`.
- **Ad-hoc signing breaks the helper pin.** The app must be signed with the Apple Development
  (later Developer ID) identity for XPC to connect.
- **SMAppService approval is a hard OS gate** — cannot be scripted. User must toggle in System
  Settings. First `register()` "fails" with `Operation not permitted` while flipping to
  `requiresApproval`; that's expected.
- **Auto-mode classifier blocks root-daemon installs.** Running `sudo launchctl bootstrap`
  needs Claude Code out of auto mode + a GUI askpass (`osascript`) for the password.
- **Screen recording (TCC) blocks `screencapture`** from the shell, so the agent can't
  screenshot the app — verify UI by running it.
- **macOS 13 compat:** avoid `@Observable`, `.background.secondary`; use `ObservableObject` and
  `Color(nsColor: .controlBackgroundColor)`.
- **`proc_pid_rusage` is same-user only** without root — cross-user procs (e.g. WindowServer)
  are skipped in the consumer list. Expected; a privileged path could fill this later.
- **`contentsOfDirectory(at:)` returns symlink-resolved child URLs** (`/var` → `/private/var`)
  while the parent URL keeps its given form — and `resolvingSymlinksInPath()` *strips*
  `/private` again. DiskScanner therefore rebuilds child URLs from the parent
  (`appendingPathComponent`) so every tree URL is comparable. Don't "simplify" this away.
- **Disk deletions are Trash-only** (`FileManager.trashItem`) — recoverable by design; the
  app never offers permanent deletion. Some of `~/Library` (Mail, Safari) is TCC-gated:
  scans count those as `skippedDirectories` and the UI suggests Full Disk Access.

## Recommended next steps

1. **Commit the foundation** (branch + clean history) — nothing is committed yet.
2. Battery + **Intel SMC temperature** readers → wire into the menu-bar monitor
   (see plan §"System Monitors"; SMC keys `TC0P`/`TC0D`/`TB0T`, sp78 decode).
3. Mac Health score (memory subset: pressure, low disk, uptime, swap, Trash).
4. Move process enumeration off the main thread if UI hitches.
5. Phase 5: Developer ID signing + notarization (`notarytool`) + Sparkle appcast.
