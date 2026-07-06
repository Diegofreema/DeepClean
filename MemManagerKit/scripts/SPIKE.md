# Privileged-Helper Spike (Phase 0)

Proves the app → `SMAppService.daemon` → XPC → root `purge` spine end-to-end.

## Components

- `Sources/HelperShared` — XPC protocol (`version`, `purge` only), constants, `HelperClient`.
  Both sides pin the other's code signature to team `7FQ9T77266`
  (`anchor apple generic and certificate leaf[subject.OU] = …`).
- `Sources/MemManagerHelper` — the daemon. Launched on demand by launchd **as root** when a
  client connects to `com.netpro.memmanager.helper`. Runs `/usr/sbin/purge` at a fixed path;
  no client-supplied input is ever executed.
- `Sources/spikectl` — CLI driver, shipped as the main executable of `MemManagerSpike.app`.

## Build & run

```sh
./scripts/make-spike-app.sh          # build + assemble + sign (Apple Development identity)
APP=build/MemManagerSpike.app/Contents/MacOS/MemManagerSpike
$APP register    # first time: throws "Operation not permitted" + status requiresApproval
                 # → approve in System Settings > General > Login Items & Extensions
$APP status      # expect: enabled
$APP version     # XPC health check (helper replies its version)
$APP purge       # runs purge as root, prints free-RAM before/after
$APP unregister  # remove the daemon registration
```

## Known behaviors

- **First `register` "fails" by design** — SMAppService daemons throw
  `Operation not permitted` while flipping to `requiresApproval`; the user must approve once
  in System Settings. Ship UX must explain this.
- **Keychain prompt on first codesign** — click "Always Allow" for the dev key.
- If the daemon won't launch from a user-writable location, copy the app to `/Applications`
  (`sudo cp -R build/MemManagerSpike.app /Applications/`) and register from there.
  Production installs to `/Applications` anyway.
- Production change: swap the Apple Development identity for Developer ID Application,
  keep the same OU-pinned requirement, then notarize.
