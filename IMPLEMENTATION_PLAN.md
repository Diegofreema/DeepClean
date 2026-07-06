# DeepClean (CleanMyMac-equivalent) — macOS Implementation Plan

**Target:** Native macOS desktop app for **Intel (x86_64) Macs**
**Edition scope:** MacPaw Store / Setapp equivalent (full system privileges — *not* the sandboxed App Store build)
**Reference spec:** `CleanMyMac_Functional_Spec.md`
**Plan date:** 2026-07-06

---

## 0. Executive summary

This is a native macOS system-utility suite: a main window app + a menu-bar monitor + one or more
privileged background components. The hard parts are not the UI — they are (1) doing privileged,
irreversible filesystem operations *safely*, (2) the malware engine, and (3) reading Intel hardware
sensors. Everything routes through a small number of shared services: a **scan/clean engine**, a
**safety-rules database**, and a **privileged XPC helper**. Build those three first; every module
plugs into them.

**Recommended stack:** Swift 5.9+ / SwiftUI (main window) + AppKit (menu bar, bubble visualization,
Quick Look, `NSVisualEffectView`) / XPC / SQLite via GRDB / Sparkle for updates.

**Rough size:** ~11 build phases. With a small team (3–4 engineers) this is a 9–14 month effort to
reach the full spec; a credible internal MVP (Cleanup + Space Lens + My Clutter + The Menu) is
~3 months.

---

## 1. Architectural decisions

### 1.1 Process topology

The product is not one process. It ships as several code-signed components under one bundle:

| Component | Type | Runs as | Responsibility |
| --- | --- | --- | --- |
| **DeepClean.app** | Foreground app (SwiftUI/AppKit) | user | Main window, all module UIs, orchestration |
| **DeepCleanMenu** | Menu-bar extra (`NSStatusItem`) | user, LaunchAgent (login) | The Menu: monitors, alerts, quick actions |
| **DeepCleanAgent** | Privileged helper (LaunchDaemon) | **root** | All operations needing elevated privileges |
| **HealthMonitor** | Background LaunchAgent | user | Metric sampling, health indicators, feeds real-time protection |
| **DeepCleanUpdater** | Sparkle framework | user | Check/download/install app updates |

The menu-bar extra and main app can be the *same* binary launched in different modes, or two targets
sharing a framework. Recommendation: **shared `DeepCleanKit.framework`** holding all engine/model
code; thin app + menu targets on top. This mirrors the spec's §16.2 "Background Items" list
(Health Monitor, Agent, Updater) so onboarding can honestly describe each component.

### 1.2 Privilege model — the central design problem

A large fraction of spec features require **root** or protected-resource access:

- System cache/log deletion, universal-binary thinning, deleted-user cleanup (Cleanup)
- Repair Disk Permissions, Periodic Scripts, Flush DNS, Free Up RAM/purgeable, Spotlight reindex,
  Thin Time Machine snapshots (Performance)
- Login-item / background-item and daemon management (Performance)
- Malware quarantine/removal in protected paths (Protection)
- Full Disk Access–gated reads (Mail, `~/Library`, other users)

**Design:** one privileged helper (`DeepCleanAgent`) installed via **`SMAppService.daemon`**
(macOS 13+) with **`SMJobBless`** fallback for macOS 11–12. All privileged work crosses an **XPC**
boundary with a typed protocol. The UI never runs as root. The helper:

- Validates every request against the **safety-rules DB** *server-side* (never trust the client's
  path list blindly).
- Executes deletions/operations, streams progress back over XPC.
- Is itself notarized and pinned to the app's code-signing requirement (`SecCodeCheckValidity`)
  so a malicious client can't drive it.

### 1.3 Safety-rules database ("safety database")

Spec §5.4 / §17 demand a conservative ruleset. Implement as a versioned **SQLite** DB shipped in the
bundle and updatable out-of-band:

- **Protected paths** (never selectable/deletable): SIP paths, `/System`, active volumes, keychain,
  running-app bundles, current-user critical dirs.
- **Cleanable rules per group**: glob/regex + predicate (age, "contents-only vs whole-folder" flag —
  spec §5.4 requires never removing a whole cache *folder* when only *contents* are safe).
- **Categorization** for grouping results (System Junk subgroups, etc.).
- **Ignore list** table (user-added, per workflow).

Every candidate deletion is checked against this DB in **both** the UI (to disable selection) and the
helper (to refuse execution). This is the single most important safety mechanism.

### 1.4 Scan/Clean engine

A shared, protocol-oriented pipeline reused by every module:

```
Scanner (per-module) → Candidate items → Grouping/Categorization →
Safety filter → Result model → UI review → Selection → Executor (local or XPC) →
Progress → Completion summary (reclaimed space / threats / tasks)
```

Common abstractions:

- `protocol ScanTask { func scan(progress:) -> [ResultGroup] }`
- `struct ResultItem { path, size, kind, group, isProtected, isPreselected, metadata }`
- `protocol Executor { func perform(_ items:) async throws -> ActionSummary }`
- Cancellation, throttled progress, and cached last-scan results (SQLite) shared across all modules.

This directly implements the spec §3.2 "Shared Module Interaction Pattern" (Scan → tiles → review →
select → action → summary → start over) once, not eleven times.

### 1.5 Design system / UI

- Left sidebar (spec §3.1 exact order) + detail pane; `NavigationSplitView`.
- Reusable **tile** component (summary + quick-action + Review), **review table** (selectable groups
  → items, context menu: Reveal in Finder, Get Info, Quick Look, Add to Ignore, Select/Deselect),
  **progress**, **completion summary**, **empty/critical states**.
- Bubble visualization (Space Lens, Cloud Cleanup) is custom-drawn — use a **`Canvas`/Metal or
  AppKit `NSView` with Core Animation**; squarified-treemap or circle-packing layout.
- **Edition flag** (`.full` vs `.appStore`) gates features at the UI layer with the spec §2.2
  messaging ("edition has limited system privileges", not a defect). We build `.full`, but keep the
  flag so an App Store target is possible later.

> **macOS 11 caveat:** SwiftUI on Big Sur is rough (list performance, `NavigationSplitView` is 13+).
> Recommendation: use `NavigationView` fallback and heavier AppKit on 11–12, or — if product allows —
> raise the floor to **macOS 12**. Flag this as a product decision (§19-adjacent).

### 1.6 Intel-specific engineering

Since the target is Intel x86_64:

- **Build:** compile x86_64 (a universal binary is fine, but validate/QA on Intel). Sensor code paths
  differ by arch — guard accordingly.
- **Temperature / hardware sensors** (Menu: disk temp, battery temp, CPU temp): Intel Macs expose the
  **SMC (System Management Controller)**. Read via `AppleSMC` IOKit service and SMC keys
  (`TC0P` CPU proximity, `TB0T` battery, etc.). *These keys differ on Apple Silicon* — Intel-only code.
- **Free Up RAM** (spec §7.2, §14, acceptance §18.4): spec explicitly marks this **Intel-only**.
  Implement via memory-pressure release (`purge`-equivalent through the helper); on Apple Silicon the
  feature is hidden. This is one of the few places the Intel target is a *feature*, not just a build flag.
- **CPU/RAM/battery stats:** `host_processor_info`, `host_statistics64` (vm_statistics), `mach` swap
  stats, `IOPMPowerSource` / IOKit for battery health & cycle count, `libproc` for per-process CPU/mem
  (memory-intensive / CPU-intensive apps).

---

## 2. Cross-cutting frameworks & entitlements

| Capability | API / framework | Entitlement / permission | Risk |
| --- | --- | --- | --- |
| Privileged helper | `ServiceManagement` (SMAppService/SMJobBless), XPC | Developer ID signed, `SMPrivilegedExecutables` | Med |
| Full Disk Access reads | Filesystem | User-granted TCC (route to System Settings) | Low |
| Real-time malware monitoring | **Endpoint Security** or FSEvents | `com.apple.developer.endpoint-security.client` (Apple approval) | **High** |
| Wi-Fi network cleanup | `CoreWLAN` / System Settings routing (Sonoma+) | — | Med |
| App permissions review | TCC db is SIP-protected → **read via `tccutil`/System Settings routing** | can't silently revoke | Med |
| Photos / Similar Images | `Photos` (PhotoKit) | Photos permission | Low |
| Cloud (Drive/OneDrive/Dropbox) | FileProvider detection + OAuth web APIs | per-service OAuth | Med |
| Battery/CPU/temperature | IOKit, SMC (Intel), `mach` | — | Med (SMC is private-ish) |
| Notarization | `notarytool`, hardened runtime | Developer ID | Low |
| Updates | **Sparkle** | — | Low |

**Two Apple dependencies gate the schedule and must start on day 1:**
1. **Endpoint Security entitlement** approval (for true real-time protection). Fallback: FSEvents +
   periodic scanning ("real-time-ish") if not granted.
2. **Developer ID + notarization** pipeline for the privileged helper.

**TCC reality check:** macOS does not allow apps to silently revoke another app's permissions or
delete saved Wi-Fi networks on Sonoma+. Spec already accounts for this (§6.7, §6.9, §17) — implement
as **deep-links into System Settings** panes, not fake direct control.

---

## 3. Build phases

Phases are ordered by dependency. Bracketed tags mark what can run in **parallel**.

### Phase 0 — Foundations (weeks 1–4) [blocking]
- Xcode workspace, `DeepCleanKit` framework, app + menu + helper targets.
- Code signing, Developer ID, notarization CI, hardened runtime.
- **SMAppService/SMJobBless helper install + XPC round-trip** proven end-to-end.
- SQLite (GRDB) stores: safety rules, scan cache, ignore list, activity history.
- Design system: sidebar, tile, review table, progress, completion, context menu.
- Edition flag plumbing.
- **Exit criteria:** a "hello privileged world" that deletes one whitelisted temp file via the helper,
  under notarized signing, on an Intel Mac.

### Phase 1 — Scan/Clean engine + safety DB (weeks 3–6) [after 0]
- Engine abstractions (§1.4), safety filter (§1.3), progress/cancel, result caching.
- Seed the safety-rules DB with protected paths + first cleanable rules.
- Ignore-list read/write wired into the review table context menu.

### Phase 2 — Cleanup module (weeks 6–9)
- Categories: **System Junk** (12 subgroups per spec §5.2), **Mail Attachments**, **Trash Bins**
  (3 groups). Contents-only vs whole-folder rule enforcement.
- Flow: Scan → tiles + total → Clean / Review All Junk → select → Clean Up → reclaimed space.
- Acceptance §18.2 (preselected-safe-only, deselect honored, system-critical unselectable).

### Phase 3 — Space Lens + My Clutter (weeks 8–14) [Space Lens parallelizable]
- **Space Lens:** volume/folder picker, treemap/bubble map, largest-first list, hover sync,
  breadcrumb + back/forward, drill-down, "Other items", storage breakdown (used/free/purgeable/
  selected), Review and Remove → confirm → Remove. System items unselectable (§10.4, §18.7).
- **My Clutter:** Large & Old (≥50 MB, no auto-select, **bypasses Trash** warning), Duplicates
  (hashing + smart selection keeping ≥1, bypasses Trash), Similar Images (perceptual hash +
  Photos → Recently Deleted vs permanent for non-Photos), Downloads (Chrome/Safari/Slack).
  Acceptance §18.6.
- Shared bubble/visualization component is built here, reused by Cloud Cleanup.

### Phase 4 — Performance (weeks 12–17)
- Maintenance tasks via helper: Flush DNS, Free Up Purgeable, Reindex Spotlight (with slowdown
  warning), Repair Disk Permissions, Periodic Scripts (Ventura 13 and earlier only),
  Speed Up Mail, **Free Up RAM (Intel-only)**, Thin Time Machine Snapshots (only if TM configured).
- Login Items + Background Items management (`SMAppService` enumeration, launchd).
- Availability gating per §7.2 + acceptance §18.4.

### Phase 5 — Applications (weeks 15–20)
- **Uninstaller:** app discovery, resource/leftover association, groups (All/Unused/Suspicious/
  Selected/Stores/Vendors/Plugins), "unused >6 months", system-app protection, context actions.
- **App Updater:** App Store / Sparkle / custom sources; select → Update or open source.
- **App Leftovers:** orphaned-file + installer detection.
- Acceptance §18.5.

### Phase 6 — Protection (weeks 18–30) [largest, start malware research at Phase 0]
- **Malware engine:** signature/hash + heuristic scanner over the 18-type taxonomy (§6.2); scan
  modes Quick/Balanced/Deep (§6.4); extra targets DMG/archives/email/USB/iCloud (§6.5, email needs
  FDA); threat review UI (name/type/file count/description/files, expand, per-file context, Ignore).
  **Threat-intel DB** + update channel (cadence is an open question §19).
- **Real-time + background protection:** Endpoint Security if entitled, else FSEvents; DB updates;
  continues when Menu is off (§6.6).
- **Privacy items:** Safari/Chrome/Firefox/Recent Items/Wi-Fi groups; only clears traces, never user
  files; quit-browser prompt; Wi-Fi routes to System Settings on Sonoma+ (§6.7–6.8).
- **App Permissions:** surface risky/recent grants; revoke or route to System Settings (§6.9).
- Acceptance §18.3.

### Phase 7 — Cloud Cleanup (weeks 24–30) [parallel with Protection]
- Connectors: iCloud Drive (local, one at a time), Google Drive (desktop/web, multi-account),
  OneDrive (desktop/web, multi-account), Dropbox (**web only**, multi-account) — OAuth flows.
- Scan summary (all cloud / locally synced / large cloud / large synced); reuse Space Lens map.
- Three distinct actions with distinct labeling (§11.3, §17): **Remove** (from cloud),
  **Remove from both**, **Unsync** (keep cloud). Acceptance §18.8.

### Phase 8 — The Menu + Mac Health (weeks 20–28) [parallel from Phase 3]
- Menu-bar monitors: Health, Protection, Storage, RAM, Battery, CPU, Network, Connected Devices
  (§15.2–15.8), each with the sub-metrics listed. **Intel SMC** temperature reads.
- Alerts/recommendations (§15.9); Menu controls (§15.10: Menu on/off, today's recs, real-time
  monitoring, background scanning).
- **Mac Health score** engine: 5 levels, factor set §14.3 (rule-based/weighted — model choice is
  open question §19). Acceptance §18.9.

### Phase 9 — Smart Care + My Activity (weeks 28–33) [after modules exist]
- Smart Care orchestrator: runs the subset in §4.2 across Cleanup/Protection/Performance/
  Applications/My Clutter; default-select all; per-tile deselect/review; Run → summary.
- Settings > Scanning > Smart Care hierarchy (disable module/category/group; §4.4).
- My Activity dashboard: health, storage/cloud progress, protection insights, usage stats, time
  saved, announcements (§13). Acceptance §18.1.

### Phase 10 — Settings, permissions onboarding, i18n (weeks 30–35) [parallel]
- FDA request flow with rationale (§16.1); background-items explainer (§16.2); language switching
  (§16.3); ignore-list management surface (§16.4).
- Onboarding that names Health Monitor / Agent / Updater honestly.

### Phase 11 — Hardening, QA, distribution (weeks 33–40)
- Run the full **§18 acceptance criteria** as an automated + manual test matrix on Intel hardware
  across macOS 11/12/13/14/15.
- Fuzz/soak the safety filter; verify no system-critical path is ever selectable or deletable.
- Notarization, Sparkle appcast, MacPaw-Store-style DMG, crash reporting, telemetry opt-in (§19).

---

## 4. Dependency graph (critical path)

```
Phase 0 (helper+signing+DB) ─┬─> Phase 1 (engine) ─┬─> Phase 2 Cleanup
                             │                     ├─> Phase 3 SpaceLens/Clutter ──> Phase 7 Cloud
                             │                     ├─> Phase 4 Performance
                             │                     ├─> Phase 5 Applications
                             │                     └─> Phase 6 Protection
                             └─> Phase 8 The Menu / Mac Health (needs metrics, not engine)

Phases 2–8 ──> Phase 9 Smart Care + My Activity ──> Phase 11 QA/Distribution
Phase 10 Settings/i18n runs alongside 6–9.
Apple asks (Endpoint Security entitlement, Developer ID) START at Phase 0.
```

---

## 5. Top risks & mitigations

| # | Risk | Impact | Mitigation |
| --- | --- | --- | --- |
| 1 | **Endpoint Security entitlement** denied/slow from Apple | No true real-time protection | Apply day 1; ship FSEvents + periodic scan fallback; degrade gracefully |
| 2 | **Deleting a system-critical file** (data loss, liability) | Catastrophic | Server-side safety filter in helper; contents-only rule; unselectable protected paths; soak tests; conservative defaults |
| 3 | Privileged helper notarization / signing-requirement pinning wrong | App can't elevate, or is exploitable | Prove SMAppService + `SecCode` pinning in Phase 0; security review |
| 4 | macOS 11 SwiftUI limitations | UI bugs / rework | Raise floor to 12 if product allows, or AppKit-heavy fallbacks |
| 5 | Intel SMC sensor keys are private/undocumented | Menu temps unavailable | Use known key tables; feature-flag temps; hide if unreadable |
| 6 | TCC can't be silently revoked / Wi-Fi not removable (Sonoma+) | Feature looks broken | Route to System Settings with clear copy (spec already expects this) |
| 7 | Malware **threat-intel source** | Weak detection | Decide build-vs-license a signature feed; define update cadence (§19) |
| 8 | Cloud OAuth API changes / Dropbox web-only | Connector breakage | Isolate each connector behind a protocol; contract tests |
| 9 | Permanent-delete flows (My Clutter/Space Lens bypass Trash) | Irreversible user error | Second-confirmation (open question §19 — recommend YES); explicit "bypasses Trash" warnings |

---

## 6. Product decisions needed before/early in build (from spec §19 + this plan)

1. **Minimum macOS** — keep 11, or raise to 12/13 for SwiftUI sanity? (Recommend 13 if acceptable.)
2. **Malware DB** — build in-house signatures vs license a feed; update cadence.
3. **Second confirmation** on permanent deletion in My Clutter / Space Lens? (Recommend yes.)
4. **App Updater** — silent vs per-app confirmation.
5. **Health score** — rule-based/weighted/model-assisted.
6. **Telemetry** — opt-in model, privacy policy, what's collected.
7. **Rollback** for removed items where technically possible (quarantine folder before permanent delete?).
8. **Endpoint Security** entitlement — pursue, or ship FSEvents-only from the start?

---

## 7. Recommended immediate next steps

1. Confirm the product decisions in §6 (at minimum: min-macOS, malware source, EndpointSecurity).
2. Stand up Phase 0: workspace, signing/notarization CI, and the **helper + XPC + safety-DB** spine.
3. File the Apple **Endpoint Security entitlement** request now (long lead time).
4. Build the shared engine (Phase 1) + Cleanup (Phase 2) as the first vertical slice to validate the
   whole Scan→Review→Clean→Summary pattern on real Intel hardware.
```
