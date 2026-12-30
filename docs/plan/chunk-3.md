# Chunk 3: background service and timer

PM half. The engineer half is still to be added.

## What the user gets

The part that holds a block in place and lets go on time. A block survives a crash, a restart, sleep and a changed clock. It cannot be shortened, and it always ends. Nothing is installed yet: the tests run a debug service as an ordinary user, with a fake clock and a scratch hosts file.

## Must do

1. Block the saved list within 3 seconds. With no saved list, use X, Reddit and LinkedIn (R101).
2. End within 5 seconds of the end time, and clean the hosts file before deleting the record (R104). If cleaning fails, keep trying at least every 5 seconds and report it.
3. Resume the same block after a crash, sleep, logout or restart (R105).
4. Put changed lines back within 5 seconds, every time (R106).
5. Allow only more time and more sites during a block. Total length, from the first start, is 1 minute to 2 hours (R107). A start during a block is refused.
6. Count real time. Clock and time zone changes never shorten a block. Time spent switched off counts only when automatic time is on (R401).
7. If the saved record cannot be trusted, end the block and clean the hosts file. Never guess an end time. The user must not be locked out (R104, R108).
8. Check every input in the service itself. A refused request changes nothing (P09). Accept only the installed builds and the installing user (P06).
9. Run only when needed, and stop within 2 minutes of going idle (P10), with no network and no other files (P01, P11).
10. Store only the listed fields (P02), and stay under 1,000 lines with `HoldfastCore` (P13).

## Tests

"Unchanged" means the hosts copy, `list.json`, `state.json` and `current.json` have the same checksums before and after. Checkpoints are paused while comparing `state.json`.

| Test | What it does | Passes when | Kind |
| --- | --- | --- | --- |
| R101_startBlocksWithin3s | Start 2 minutes with no `list.json`, five times | 19 names are in the hosts copy within 3 seconds each time. The reply gives the end time | Auto |
| R101_failedStartLeavesNothing | Force a failure when saving the state, the hosts file, then `current.json` | Refused each time. Everything is unchanged, and the state is idle | Auto |
| R101_emptyListRefused | Start with an empty saved list | Refused. Everything is unchanged | Auto |
| R104_endsOnTime | Run a real 1-minute block twice and a 2-hour block on the fake clock | The hosts copy equals the original within 5 seconds of the end. `state.json` and `current.json` are gone | Auto |
| R104_cleanFailureRetries | Lock the hosts copy before the end, then unlock it 60 seconds later | The state file stays and health reports it. The copy is clean within 5 seconds of unlocking | Auto |
| R105_killedServiceResumes | Kill the service with `SIGKILL` at five moments, including mid-start and mid-end, then start it again | The end time is within 1 second. The names stay in the copy while blocking. A half-finished start or end finishes or is undone, and is never stuck | Auto |
| R105_launchdRestarts | Run it as a temporary job in the user's own session, kill it, then remove the job | It is running again within 15 seconds | Auto |
| R105_sleepPastEnd | Move the continuous and real clocks on by 10 minutes in a 5-minute block | It ends within 5 seconds of "waking" | Auto |
| R105_restartKeepsEnd | New boot session, 90 seconds off, automatic time on | The end time is within 5 seconds of the original | Auto |
| R105_restartAfterEnd | The same, off for longer than the block | The copy is clean within 5 seconds of starting | Auto |
| R104_untrustedRecordEnds | Start with `state.json` empty, cut in half, random bytes, a missing field, a length of 3 hours, an end before the start, or a site `a.com\n0.0.0.0 b.com` | Each time the copy is clean within 5 seconds, the state is idle and the service does not crash | Auto |
| R104_missingRecordCleans | Start with Holdfast's section in the copy and no `state.json` | The section is removed within 5 seconds | Auto |
| R105_recordDamagedWhileRunning | Overwrite `state.json` with random bytes during a block | The block and end time continue. The file is valid again within 30 seconds | Auto |
| R106_linesReturn | Delete the section, edit one line, empty the file, replace it by saving a new file over it, delete it. Do all five in a row | The section is right within 5 seconds each time. User lines still in the file are untouched | Auto |
| R106_keepsUserEdits | Add `10.0.0.9 printer` below the section during a block, then let the block end | The line is there during and after | Auto |
| R107_lengthLimits | Start with 0, 30, 59, 60, 7,200 and 7,201 seconds, 13 hours, a negative length and the largest whole number | Only 60 and 7,200 are accepted | Auto |
| R107_extendWithinCap | In a 90-minute block, wait 60 minutes, add 30 minutes, then add 1 more | The first is accepted: total 2 hours. The second is refused, even though 60 minutes remain | Auto |
| R107_neverShorter | Send an extension of 0, minus 5 minutes and the largest whole number. Send a start of 1 minute and of 2 hours | All refused. Everything is unchanged | Auto |
| R107_addSite | Add `example.com` during a block, then again | Both its names are in the copy within 3 seconds, and in the list. The second try changes nothing | Auto |
| R107_removeRefusedDuringBlock | Remove `x.com`, then a site not in the list | Both refused. Everything is unchanged | Auto |
| R107_noEarlyEnd | Send stop, undo, request exit, confirm exit and erase during a block | All refused. Undo and exit are unknown until chunk 6 | Auto |
| R401_clockForwardAndBack | In a 10-minute block, move the real clock forward 2 hours, back 2 hours, then change the time zone | It ends after 10 minutes of the continuous clock, within 5 seconds. The shown end follows the Mac's new time | Auto |
| R401_restartManualTime | Automatic time off, real clock forward 2 hours, new boot session | Remaining time equals the last checkpoint | Auto |
| R401_settingUnreadable | The same, with the automatic time setting missing or unreadable | Treated as off | Auto |
| R401_clockBehindAfterRestart | Automatic time on, new boot session, clock 1 hour before the checkpoint | Remaining time equals the checkpoint. It is never longer | Auto |
| R401_jumpThenQuickRestart | Move the clock forward 2 hours, turn automatic time on and restart 2 seconds later | The jump was saved at once, so only the time switched off is credited | Auto |
| R401_checkpointEvery30s | Run for 5 minutes | No gap between checkpoints is over 30 seconds | Auto |
| V02_onlyListedFields | Start, add a site, extend and end, reading every file at each step | Only the brief's three service files exist, with only its fields. `current.json` has sites and end time, and exists only during a block | Auto |
| P02_fileModes | Read the modes of the three files | `state.json` and `current.json` are 0600, with one read entry for the user on `current.json` | Auto |
| V06a_strangersRefused | Call from an unsigned program, the same program signed differently, and a copy altered after signing | None gets a reply. Everything is unchanged | Auto |
| V06b_noRememberedApproval | Call from the real command, alter a copy, then call from the copy | Refused | Auto |
| V06c_olderBuildRefused | Call from a build that differs only in its version text. Call with another user ID through the test hook | Both refused | Auto |
| V06c_secondAccount | Call from a second macOS account | Refused | User |
| V09a_badMessages | Send 1,000 from a fixed seed: malformed data, 10 MB, unknown commands, file paths, `$(touch /tmp/x)`, line breaks in names | The same process is still running. No new process or file appears. Everything is unchanged | Auto |
| V09b_everyRefusalChangesNothing | Send every refused command, idle and blocking | Each is refused with its own reason. Everything is unchanged | Auto |
| V10_stopsWhenIdle | End a block, make a refused start, ask for status | The process is gone within 2 minutes each time | Auto |
| V11_limitsHold | Under the real sandbox profile with scratch paths, try to connect out, listen, read a home file, write another file and run `/bin/sh` | macOS refuses all five. A normal block still works under the same profile | Auto |
| V01a_noSockets | List the service's network sockets once a second through a 1-minute block | None | Auto |
| V13_shortEnough | Count all lines in `HoldfastCore` and `holdfastd` | Under 1,000, including comments and blank lines | Auto |
| P09_releaseIgnoresTestHooks | Give the release build other paths, a fake clock and short waits | All ignored. The words used for the hooks are not in the program | Auto |
| V13_review | An agent that did not write the code reviews it for security | No open serious finding. The review names the commit | Auto |
| E104, E105a to E105d, E106, E107a to E107c | As written, on the installed product | As in the evals. Run after chunk 4 is installed | User |
| E401a, E401b, V10 with a restart, V11 as administrator | As written, on the installed product | As in the evals. E401 is due in chunk 8, but run it here | User |

## Out of scope for this chunk

- The `holdfast` command, its messages and the installer (chunk 4).
- Undo and the emergency exit (chunk 6). The record has an exit-wait field in the brief, but it is not written yet.
- The 12-hour limit. It replaces 2 hours only when the emergency exit ships.
- Real restarts, the real `/etc/hosts` and running as administrator.

## How to build

Engineer half. "Verified" means run on the test Mac on 26 December 2026, as an ordinary user, on scratch files. No launchd job was loaded, so everything marked "launchd" is untested.

**Files:** Core: `Records.swift` 70, `Messages.swift` 35. `holdfastd`: `Service.swift` 230, `Clock.swift` 50, `Store.swift` 80, `main.swift` with the listener 75. Not counted: `Resources/holdfastd.sb`, `Resources/local.holdfast.daemon.plist`.

```swift
@objc public protocol HoldfastCommands {                  // the whole fixed list; Reply = @Sendable (Int code, Double end, String detail) -> Void
  func start(seconds: Int, reply: @escaping Reply); func extend(seconds: Int, reply: @escaping Reply)
  func add(site: String, reply: @escaping Reply);   func remove(site: String, reply: @escaping Reply)
  func erase(reply: @escaping Reply);               func status(reply: @escaping Reply)
}
struct BlockRecord: Codable { sites: [String]; start, end: Double; checkpoint: Checkpoint }  // Checkpoint: wall, continuous, boot
struct Clock { var wall, continuous: () -> Double; var boot: () -> String }
struct Store { func read(_ f: File) -> Data?; func write(_ f: File, _ d: Data) throws; func delete(_ f: File) throws }  // File: list, state, current
final class Service: NSObject, HoldfastCommands, @unchecked Sendable { func resume(); func tick(); private func commit(_ new: Block?) throws }
```

One serial queue runs every command, `tick` and the exit. No other locking.

**Timer.** Clocks: `clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)` (runs during sleep), `gettimeofday`, `kern.bootsessionuuid`. All readable in the sandbox. Verified. Not `CLOCK_MONOTONIC`, which follows clock changes.

- Remaining, same boot: `end - cp.wall - (continuousNow - cp.continuous)`. The checkpoint's wall time is only a label here, so clock changes cannot matter.
- At each checkpoint: `cp = (wall: end - remaining, continuous: now, boot)`. That wall time is the *expected* one, so many small clock changes cannot add up. If the Mac's real time differs from it by more than 1 s, move `start`, `end` and `cp.wall` by the difference, in whole seconds. Otherwise `end` never changes, so two status replies are identical.
- `start` is the present time rounded up to a whole second, and `end = start + seconds`. So `end - start` **is** the granted length, and the 2-hour cap is `seconds <= 7200 - length`, with no extra field. Compare by subtracting, or the largest whole number overflows and crashes.
- After a jump or a restart, `start` is therefore a shifted value, not the historical start. Nothing may display it.
- New boot: `off = max(0, wallNow - cp.wall)`, always. The automatic time setting is not read, so P11 stays literal, `remaining = end - cp.wall - off`, then move `start` and `end` as above, so that `end = wallNow + remaining`. It can never exceed the checkpoint's value.
- Checkpoint every 30 s, and at once when that 1 s difference appears. The check runs once a second, which is what R401_jumpThenQuickRestart needs. Rewrite `current.json` too, because its end moved.
- Trust a record only if it is under 1 MB, every site passes `Site.init`, there are 1 to 200 sites, all numbers are finite, `60 <= end - start <= 7200` (0.5 s tolerance), `cp.wall` is not after `end` or more than 1 s before `start`, and within the same boot the continuous clock has not gone back. Check **before** any `Int(…)`, which crashes on large numbers.

**`tick`, once a second** (`DispatchSource` timer, `.strict`, leeway 100 ms; it also fires within a second of waking): end if due, checkpoint if due, then `lstat` the hosts file and compare inode, size and `st_ctimespec`. If different, or the last repair failed, `HostsEditor.update(sites, createIfMissing: true)`. Polling is used because a file watch loses the file each time it is replaced.

**`commit`** writes state, hosts, `current.json`, then the list if it changed. On an error it writes the old values back in reverse. Ending is hosts, clear cache, `current.json`, state. **One rule covers every half-finished case: never delete the record while Holdfast's lines remain.** If undoing a failed start cannot clean the hosts file, keep the record with `end = now` and retry each tick.

| Found at launch | Action |
| --- | --- |
| Valid record, time left | Resume: checkpoint, hosts, `current.json`. A start killed midway therefore completes |
| Valid record, no time left, or not trusted | End it |
| No record | Clean the hosts file, delete `current.json` and `.tmp` files |
| `trust.json` missing or bad | Run the block to its end anyway. Accept no callers |

**Files.** Write `<name>.tmp` with `O_CREAT|O_EXCL|O_NOFOLLOW_ANY`, 0600, `fsync`, `rename`. Before the rename, `list.json` and `current.json` get one entry: `mbr_uid_to_uuid(trust.uid)`, `acl_init`, `ACL_EXTENDED_ALLOW`, `ACL_READ_DATA`, `acl_set_fd_np(fd, acl, ACL_TYPE_EXTENDED)`. Verified in the sandbox: it shows as `user:<name> allow read` with mode 0600, and survives the rename. The app and `status` read both directly, so asking when idle never starts the service. An unreadable `list.json` means the default list. A single entry that no longer passes the rules is dropped alone.

**Sandbox profile.** Phase 0's, plus the literal paths of the three data files and their `.tmp` names, `trust.json`, and:

- `(allow signal (signal-number SIGHUP))`. Verified: SIGHUP to another process works and SIGTERM is refused. **Adding `(target others)` inside `require-all` silently refuses everything.** The service finds the process through `sysctl(KERN_PROC_ALL)` by name `mDNSResponder` and user 65 (verified in the sandbox), then `kill(pid, SIGHUP)`. Whether this clears the cache is untested. `mDNSResponder` also watches the file itself.
- `(allow file-read* (literal …))` for each accepted caller's program file. **Without it, Apple's signature check of another process fails inside the sandbox** (verified with `SecCodeCheckValidity`: error 100001, and 0 with the rule). Phase 0 tested the sandbox and the caller check separately, never together. Test this first.

**Listener.** `trust.json` is `{"uid":501,"hashes":["…"]}`. Require owner root, and each hash to match `^[0-9a-f]{40}$`, since a malformed requirement raises an exception that Swift cannot catch. Then `setConnectionCodeSigningRequirement("cdhash H\"a\" or cdhash H\"b\"")`, and `effectiveUserIdentifier == uid` in `shouldAcceptNewConnection`. Start the block engine before the listener.

**launchd plist:** `Label`, `MachServices`, `ProgramArguments` (`/usr/bin/sandbox-exec -D … -f … holdfastd`), `RunAtLoad`, `KeepAlive = {SuccessfulExit: false}`, `ProcessType = Interactive` (the default throttles CPU), `Umask = 63`. Leave `ThrottleInterval` at 10, inside the 15 s limit.

- `exit(0)` happens in one place: idle, and 20 seconds since launch or the last accepted command. The 20 seconds must exceed the 10-second throttle, or a start just after an exit waits too long for R101.
- **Do not handle SIGTERM.** A clean exit after `sudo kill` would never be restarted, and the block would never end. Death by signal is restarted.
- If the program or profile is missing, launchd retries every 10 s until rescue or reinstall. `PathState` on `state.json` would avoid that, but its manual page warns that it is prone to races. Accepted.

**Debug runs.** `#if DEBUG` reads `HOLDFAST_TEST_ROOT` and `HOLDFAST_TEST_SERVICE` in one `Config` type. Logic tests call `Service` directly with a fake `Clock`. XPC, signing and sandbox tests write a plist with a unique label, use `launchctl bootstrap gui/$UID`, run the **shipped** profile with other `-D` values, and `bootout` in a `defer`. A mach service name cannot be registered without launchd, so they need a logged-in session.

**Order:** Clock and records, `Store`, `Service` on fakes, profile, listener, debug job, then the slow tests.

## Challenges to the tests

| Test | Problem | Do instead |
| --- | --- | --- |
| P02_fileModes, V02 | `list.json` must be readable by the user | It gets the same single read entry as `current.json`. `state.json` has none |
| R401_restartManualTime, R401_settingUnreadable | Decided after this plan: the service does not read the automatic time setting. The brief's timer note still says that time off counts only when it is on | R401_restartManualTime: a 2-hour jump, then a new boot 90 s later, credits 90 s. Drop R401_settingUnreadable. The user needs to approve the changed line in the brief. What remains possible: changing the clock from Recovery, or killing the service, changing the clock and restarting. Both need the administrator password, as rescue does |
| V06a_strangersRefused | An unsigned or altered program is killed by macOS before it can call, so "no reply" passes for the wrong reason | Assert that it was killed. The real case is the same source signed differently: assert that it ran and was refused. Also call from an accepted build in the same test, or a dead service passes |
| R104_untrustedRecordEnds | A valid record with a far-off checkpoint is missing | Add: checkpoint after the end, same boot with the continuous clock going back, 1e308, 100,000 sites |
| R105_killedServiceResumes | Five random moments will miss the short steps | Debug stop points after each write in start and end, one kill at each |
| R106_linesReturn, "delete it" | Contradicts chunk 2's missing file rule | See chunk 2: repair recreates it, start refuses |
| R107_addSite | No limit on sites, so a trusted caller could fill the hosts file | Refuse the 201st site with its own reason |

**Add**

| Test | Passes when | Kind |
| --- | --- | --- |
| P06_acceptedCallerUnderSandbox | The accepted build gets a reply under the shipped profile. **Run first** | Auto |
| R104_blockEndsWithoutTrustFile | `trust.json` is deleted or damaged in a block: the block still ends on time, and callers are refused | Auto |
| R105_termIsRestarted | SIGTERM to the service in a block: running again within 15 seconds | Auto |
| R104_diskFull | On a small full disk image: a running block continues in memory, health reports it, and it ends within 5 seconds of space being freed | Auto |
| R101_startRightAfterIdleExit | Start 1 second after the service exits: blocked within 3 seconds | Auto |
| R104_removedListEntry | A list with one entry that is now protected blocks the others | Auto |
| V11_onlyHangup | Under the profile, SIGTERM and SIGKILL to another process are refused | Auto |

## Agreed

All the engineer's challenges and added tests are accepted, except these:

- **The service does not read the automatic time setting.** P11 is a fixed rule, and the timer does not need it: a clock change while the Mac runs is saved within a second and changes nothing, so after a restart only the time the Mac was really off is credited. The tests that depended on the setting (R401_restartManualTime, R401_settingUnreadable) are replaced by R401_jumpThenRestart and R401_clockBehindAfterRestart.
- **R105_killedServiceResumes** copies the files at every step of start, extend, add and end, and starts a new service from each copy. That is every possible moment, not five.
- The service gained one more health value, for a hosts file it cannot repair during a block.

**Found while building:** the first version crashed at its first tick, because Swift ties timer code in `main.swift` to the main thread. launchd hid it by starting the service again. "Stops when idle" passed for the wrong reason. The tests now also check how often launchd started the service and how it ended.
