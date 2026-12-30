# Shared design

Technical choices that more than one chunk depends on. Reasons and rejected options are in `docs/decisions.md`.

## Checked on the test Mac, 26 December 2026

- `swift test` works with the command line tools alone. SwiftUI's `@State` does not (its macro ships with Xcode), so the app uses AppKit.
- A locally signed program accepts injected code (`DYLD_INSERT_LIBRARIES`) unless it is signed with `--options runtime`. With that option the injection is ignored. Every Holdfast program must be signed that way, or P06 is worthless.
- `/etc/hosts` is watched by the macOS name service (`mDNSResponder`), which also clears its cache on `SIGHUP`. Both were read from the program's text, not yet tested.
- The automatic time setting appears to be `TMAutomaticTimeEnabled` in `/var/db/timed/com.apple.timed.plist`, readable only by root. Read from the program's text, not yet tested.
- `/usr/local` exists, is empty and belongs to root. `/Library/Application Support` is `root:admin 0755`. `/Applications` can be written by any administrator.

## Parts

| Part | Installed at | Runs as |
| --- | --- | --- |
| `holdfastd` | `/usr/local/libexec/holdfast/` | root, under `sandbox-exec`, only during a block |
| `holdfast` | `/usr/local/bin/` | user |
| `Holdfast.app` | `/Applications/` | user |
| `holdfast-bridge` | `/usr/local/libexec/holdfast/` | user, started by Brave |
| `rescue.sh`, `uninstall.sh`, sandbox profile, `trust.json` | `/usr/local/libexec/holdfast/` | root |
| Extension folder and block page | `/Library/Application Support/Holdfast/` | |

## Rules for the code

- `HoldfastCore` plus `holdfastd` stay under 1,000 lines together. No file paths from callers, no shell and no `Process` in either.
- All service logic lives in one class with injected clock, paths and hosts file, so tests run without root.
- **Hosts file:** Holdfast's section goes at the **top** of the file, so everything below it stays byte for byte. Every generated line ends with `# holdfast`, so it can be found even if the markers are damaged. The Swift editor and the rescue script are tested against the same fixtures.
- **Order at start:** save state, then hosts file, then current block. If one fails, undo all and refuse. **At the end:** clean the hosts file first, and delete the state only when that worked.
- **Timer:** remaining time is counted on the continuous clock. Each checkpoint stores both clocks and the boot session. A jump of the Mac's clock while running moves the displayed end, never the remaining time.
- **Undo** is held in memory only, so it needs no new stored field and is lost if the service restarts.
- **`current.json`** exists only during a block. Owner root, mode 0600, plus an access entry that lets the installing user read it.
- **Callers:** hardened-runtime builds, matched by code hash and by the installing user's ID, on every connection.
- **Test hooks** (other paths, short waits) are compiled only into debug builds.
