# Chunk 4: command, installer, uninstaller, privacy check and security review

PM half. The engineer half is still to be added.

## What the user gets

Holdfast, usable from Terminal. One command installs it, and `holdfast start --for 50m` keeps them off X, Reddit and LinkedIn until the time is up. Tabs that are already open may keep working until they are reloaded. Until chunk 6, the rescue script is the only early way out, so blocks last at most 2 hours.

## Must do

1. Provide `start`, `extend`, `add`, `remove`, `list`, `status`, `erase` and `help`, with the exact words below (R101, R107, R110, P07). `stop` only explains why it is refused. When idle, it says `Nothing is blocked.`
2. Give `status --json` four fields: state, sites, end time and health. It works when the service is stopped (R110).
3. Install with `make install`, and uninstall with `sudo /usr/local/libexec/holdfast/uninstall.sh` (R111). Neither handles the password itself.
4. Refuse to uninstall during a block. Otherwise leave no Holdfast file behind (R111). Refuse to install during a block until R402 is built in chunk 8.
5. Make every installed program file changeable only by an administrator (P05).
6. `holdfast erase` deletes all stored data when idle, and is refused during a block (P07).
7. `make verify-privacy` scans the code, watches a test block and prints PASS or FAIL. If it could not look, it does not say PASS (P08).
8. Install only after the service has passed its independent security review (P13).

### Exact words

Times are 24-hour and rounded up to the next minute, so a site is never blocked after the time shown. Pack names are shown as X, Reddit and LinkedIn. With more than three sites, say "5 sites". Success goes to standard output and exits with 0. Refusals go to standard error and exit with 1.

| Command and case | Message |
| --- | --- |
| `start --for 50m` | `Blocking X, Reddit and LinkedIn until 14:50.` then `Reload any of these sites you already have open.` |
| `start`, already blocking | `A block is already running until 14:50. To add time: holdfast extend --by 10m` |
| `start`, no length | `Say how long to block for: holdfast start --for 50m` |
| `start`, hosts file problem | `The block did not start, because the hosts file could not be changed. Nothing is blocked. Check that /etc/hosts is an ordinary, unlocked file, then try again.` |
| Length out of range | `A block can last from 1 minute to 2 hours. Try: holdfast start --for 50m` |
| Length not understood | `"abc" is not a length of time. Use minutes or hours, like 50m or 1h30m.` |
| `extend --by 5m` | `Added 5 min. Blocking until 14:55.` |
| `extend`, too long | `A block can last 2 hours in total. You can add up to 25 min. It still ends at 14:50.` |
| `extend`, already 2 hours | `This block is already 2 hours long, which is the limit. It still ends at 14:50.` |
| `extend`, 0 or less | `You can only add time, 1 minute or more. The block still ends at 14:50.` |
| `extend`, idle | `Nothing is blocked. To start: holdfast start --for 50m` |
| `add example.com`, idle | `Added example.com. It will be blocked next time you start a block.` |
| `add example.com`, blocking | `Added example.com. It is blocked until 14:50.` |
| `add`, already there | `example.com is already on your list.` Exits with 0 |
| `add`, IP address | `Holdfast blocks site names, not number addresses. Use a name like reddit.com.` |
| `add`, wildcard | `Leave out the *. Use the site's name, like reddit.com.` |
| `add`, bare ending | `"com" is only an ending. Use the full name, like reddit.com.` |
| `add`, protected | `apple.com can't be blocked, because your Mac relies on it.` |
| `add`, page address | `That is the address of a page. Use only the site's name, like linkedin.com.` |
| `add`, malformed or empty | `That is not a site name. Use a name like reddit.com.` |
| `remove example.com` | `Removed example.com from your list.` |
| `remove`, blocking | `Sites can't be removed during a block. This one ends at 14:50.` |
| `remove`, not there | `example.com is not on your list. To see your list: holdfast list` |
| `list` | `On your list:` then one site per line: `X (x.com, twitter.com)`, `Reddit (reddit.com)`, `example.com` |
| `list` or `start`, empty list | `Your list is empty. To add a site: holdfast add reddit.com` |
| `status`, idle | `Nothing is blocked. 3 sites are on your list.` |
| `status`, blocking | `Blocking X, Reddit and LinkedIn until 14:50. 42 min left.` |
| `status`, service stopped in a block | The line above, then `Needs attention: the service is not running, so the block may not end by itself. Restart the Mac. If sites are still blocked after 14:50, run: sudo /usr/local/libexec/holdfast/rescue.sh` |
| `status`, hosts file not clean | `The block has ended, but the hosts file could not be cleaned. Holdfast is still trying. To fix it now, run: sudo /usr/local/libexec/holdfast/rescue.sh` |
| `stop`, blocking | `A block can't be stopped early. This one ends at 14:50. If you are locked out of something you need, run: sudo /usr/local/libexec/holdfast/rescue.sh` |
| `erase` | `Erased all Holdfast data. Your list is back to X, Reddit and LinkedIn.` |
| `erase`, blocking | `Nothing was erased, because a block is running. Try again after 14:50.` |
| No answer from the service | `Holdfast's service did not answer, so this may not have worked. Check with: holdfast status` |
| Not installed | `Holdfast is not fully installed. In the Holdfast folder, run: make install` |
| Unknown command | `Holdfast does not know "strat". To see what it can do: holdfast help` |
| Install, blocking | `A block is running until 14:50. Nothing was installed. Run make install again after it ends.` |
| Install, done | `Holdfast is installed. To start: holdfast start --for 50m` |
| Uninstall, blocking | `A block is running until 14:50. Nothing was removed. If Holdfast is stuck, run: sudo /usr/local/libexec/holdfast/rescue.sh` |
| Uninstall, done | `Holdfast is removed, and your hosts file has no Holdfast lines.` |

`help`:

```text
Holdfast blocks distracting sites for a time you set.

  holdfast start --for 50m      Block your list. 1 minute to 2 hours.
  holdfast extend --by 10m      Add time to the running block.
  holdfast add example.com      Add a site. Works during a block.
  holdfast remove example.com   Remove a site when nothing is blocked.
  holdfast list                 Show your list.
  holdfast status               Show what is blocked. Add --json for scripts.
  holdfast erase                Delete all Holdfast data when nothing is blocked.

A block can't be stopped early. If you are locked out of something you need, run:
  sudo /usr/local/libexec/holdfast/rescue.sh
```

## Tests

| Test | What it does | Passes when | Kind |
| --- | --- | --- | --- |
| R101_exactMessages | Run every row above against the debug service, with the clock fixed | Text, output stream and exit code match exactly | Auto |
| R101_lengthForms | `50m`, `1h`, `1h30m`, `2h`, `120m`; then `0`, `0m`, `30s`, `50`, `1.5h`, `-5m`, `121m`, `13h`, `abc`, empty | The first five work. The rest are refused, and nothing starts | Auto |
| R101_shownTimeRoundsUp | A block ending at 14:49:01, 14:50:00 and 23:59:30 | Shows 14:50, 14:50 and 00:00 | Auto |
| R101_strangeInputIsSafeToPrint | `add` a name with a colour code, a bell or 5,000 characters | Refused. No control character is printed, and the message is under 200 characters | Auto |
| R107_refusalsKeepEndTime | `stop`, `start --for 1m`, `extend --by -5m`, `remove x.com`, `erase` in a block | All refused. `status --json` is identical before and after | Auto |
| R109_everyRefusalByCommand | `add` each E109 input | All refused with the right row. `list` is unchanged | Auto |
| R110_jsonWhenIdle | `status --json` | `{"state":"idle","sites":[],"end":null,"health":"ok"}` | Auto |
| R110_jsonWhenBlocking | The same in a block | State `blocking`, sites as stored domains, end as ISO 8601 with a time zone, health `ok` | Auto |
| R110_jsonServiceStopped | Stop the debug service in a block, then lock the hosts copy at the end of another | Still valid JSON. State is `blocking` both times, because sites are still blocked. Health is `service not running`, then `hosts file not clean` | Auto |
| P07_eraseIdle | Create all six stored files on scratch paths, then `erase` | All are gone. The next start uses the default list | Auto |
| P07_eraseRefused | `erase` in a block | Refused. Every file is unchanged | Auto |
| R111_stagedInstall | Install to a scratch folder | The file list matches the plan exactly. No file is writable by group or others | Auto |
| R111_reinstallKeepsList | Add `example.com`, then install again | The list is unchanged | Auto |
| R111_stagedUninstall | Uninstall from the scratch folder, idle | The folder matches a listing taken before the install. Other files in shared folders remain | Auto |
| R111_uninstallRefused | Try it with `state.json` present, with it damaged, and with only Holdfast's section in the hosts copy | Refused each time. Nothing is removed. After the rescue script, it works | Auto |
| R111_interruptedInstall | Stop the installer after each step, then run it again | The second run completes. No hosts file is changed | Auto |
| R111_scriptsNeverCloseBrowsers | Search the install and uninstall scripts | They name no browser process (R211) | Auto |
| V01b_noNetworkCode | Search code and programs for network functions and web addresses | None is used to connect. Each remaining address is explained | Auto |
| V08_scan | Run the scan on the project, then on a scratch copy with a `URLSession` call, and one with `socket()` | PASS, FAIL, FAIL | Auto |
| V08_neverPassesBlind | Run the watch without the rights to see the service's sockets | It says what it could not check, and does not print PASS | Auto |
| V13_reviewCurrent | Compare the reviewed commit with the service code | No change since the review. No open serious finding | Auto |
| E108a, E108b, E108c | Rescue during a block; with the service deleted; with a damaged state file. **Run first** | The block ends, and the hosts file matches the saved copy. Afterwards a new block starts, after reinstalling for E108b | User |
| E101, E102, E103 | As in the evals, in Brave, with a Safari check | As in the evals. Skip cases that need the extension | User |
| V05 | Check owners and modes, and try to change each file without a password | Only the service runs as root. Every change is refused | User |
| E110, E111a, E111b, V01a, V01c, V02, V03a, V07, V08, and the User tests in chunk 3 | As in the evals | As in the evals | User |
| Gate 1 use | Two working days of normal use | No stuck block and no wrongly blocked site | User |

## Out of scope for this chunk

- The extension, block page and menu bar app. Their files are not installed, so V01d, V03b, V03c, V03d and V12 are not applicable yet.
- Undo, the emergency exit, the 12-hour limit, and suggesting a site from a page address (R303). All are in chunk 6.
- Updating during a block (R402) and the full list of ways around Holdfast (R404), both in chunk 8.
- A question before `erase`. The brief asks for one command.

## How to build

Engineer half. Nothing here has run as root, so every root and launchd step is untested until the user runs it.

**Files:** `Sources/holdfast/main.swift` (arguments, exit code), `Client.swift` (connection), `Text.swift` (every message above), `scripts/install.sh`, `uninstall.sh`, `verify-privacy.sh`. None counts toward the 1,000 lines.

```swift
struct Output { let out: String; let err: String; let code: Int32 }
func run(_ args: [String], client: Client, files: Files, now: Date, zone: TimeZone) -> Output   // pure, so rows are tested as a table
func parseLength(_ s: String) -> Int?      // ASCII digits only; m, h, or h then m; checked multiplication
func clockText(_ end: Date, _ zone: TimeZone) -> String   // rounded up to the minute; Calendar and "%02d:%02d", never a locale format
final class Client { func call(_ body: (HoldfastCommands) -> Void, timeout: 5) -> Result<Reply, NoAnswer> }
```

- `list` and `status` when idle read `list.json` and `current.json` directly, so they never start the service. With `current.json` present, `status` asks the service and waits 2 seconds. No answer: `service not running`. `current.json` stays until the hosts file is clean, which gives the "hosts file not clean" case.
- An XPC call has no time limit of its own. Wait on a semaphore, and handle the error handler, invalidation and interruption, each firing at most once.
- Show typed input as at most 60 characters of printable ASCII, others as `?`.
- `erase` asks the service first, and deletes the user's own files only after it agrees. Those are deleted by the command as the user, never by the service.

**Install.** `make install` refuses to run as root, builds and signs as the user, checks that `Package.swift` has not gained a dependency, writes a SHA-256 list of every file to install, then runs `sudo /bin/sh scripts/install.sh "<that list>"` once. `sudo` asks for the password.

1. Everything is inside `main() { … }`, called on the last line. **The shell reads a script as it runs, so a script edited midway would run the new text as root.**
2. Require uid 0 and a `SUDO_UID` above 500. Take the user from `SUDO_UID`, never from a name or folder.
3. Check each parent: `/usr/local`, its `bin` and `libexec`, `/Library/LaunchDaemons`, `/Library/Application Support`. Each must be a real folder, owned by root, not writable by group or others, with no access list that allows changes. Create missing ones as `root:wheel 0755` and list them in `created.txt`, so that uninstall removes only those, and only when empty.
4. Refuse if `state.json` exists or the hosts file holds a Holdfast line.
5. Copy with `cp -X` into `/usr/local/libexec/holdfast.new`, `root:wheel 0700`. **Then** check the hashes on the copies, and use only the copies from here on. Check `codesign --verify --strict`, the `runtime` flag and no entitlements. Run `holdfastd --version` under the copied profile, as proof that both load.
6. Write `trust.json` from the copies' `CDHash` and `SUDO_UID`. Set modes: 0755 programs and scripts, 0644 the rest.
7. `launchctl bootout`, wait until it is gone, then **repeat step 4**: a block may have started meanwhile. If so, load the old service again and refuse.
8. Copy the installed files to `holdfast.old`, then put each new file in place alone, as a new file plus `mv -f`, `rescue.sh` first. No moment is without a working `rescue.sh`, which chunk 8 needs. Delete files that the new list no longer has. **Never copy over an installed program:** macOS remembers the old signature for that file and kills the new one.
9. `launchctl bootstrap system …`, check with `launchctl print`, delete `.old`. Then `make`, as the user, runs `holdfast status`.

A `trap … EXIT` undoes steps 7 to 9 if any fails: old folder, command and plist back, old service loaded. At the start, leftovers of a killed run are settled: a complete `.old` is put back, and any `.new` is deleted. An `.old` counts as complete only if its file list, written last, is there.

**Upgrade:** the same path. Older builds are refused as soon as the service has restarted with the new `trust.json`. `list.json` is never touched. Later chunks only add rows to the file table. Rebuilding always changes code hashes, so the command, app and service must be installed together.

**What this cannot prevent:** a hostile program already running as the user can change the source before the build, or the script before `sudo` starts. The hash check only closes the time between the build and the copy. The guide says so.

**Uninstall:** same `main()` wrapper, since it deletes itself. Step 4's refusal, `bootout`, step 4 again, then exact names only: plist, command, data files, `holdfast` folder, folders in `created.txt` if empty. Files in the user's home are deleted through `/usr/bin/sudo -u "#$SUDO_UID"`, never as root, because the user can put links there.

**`verify-privacy`.** Scan: network words in `Sources/`, `Extension/`, `scripts/`; `nm -u` and `otool -L` on the signed release programs (`socket`, `connect`, `getaddrinfo`, `nw_`, `NSURLSession`, `Network`, `CFNetwork`); web addresses against a list with a reason each. Watch: a 1-minute block on the debug job under the shipped profile, `lsof -nP -a -i -p` once a second, for every Holdfast process. Before the block, a control program with an open socket must be seen by the same check, or the result is "could not check". It prints PASS only if both ran.

**Order:** `Text` and `run`, client, install and uninstall in a scratch folder, `verify-privacy`, security review, then the user's steps, with E108 first.

## Challenges to the tests

| Test | Problem | Do instead |
| --- | --- | --- |
| R111_stagedInstall | "No file writable by others" on a scratch folder says nothing about the real parents. An install into a folder the user owns would be worthless as P05 | Add R111_refusesUnsafeParents: a parent that is a link, writable by group, owned by the user, or with an access entry. Nothing is installed. Paths and owner are in one block at the top, as in `rescue.sh` |
| V05, "every change is refused" | `/Applications` is writable by administrators, so from chunk 6 the user can move `Holdfast.app` away without a password, whoever owns it | Passes in chunk 4. For chunk 6, decide now: accept it (B06 expects it, and the code hash still guards the service), or install the app elsewhere. I recommend accepting it |
| R110_jsonServiceStopped | launchd restarts a killed service, and asking for status starts it too | Use `bootout` on the test job, not `kill` |
| R111_uninstallRefused, lines in the hosts file only | A tagged line kept in the user's own part would block uninstall for good | Correct as written, since `rescue.sh` removes tagged lines everywhere. Test that pair |
| `add twitter.com`, `remove twitter.com` | It stands for the whole X pack. `Removed twitter.com` would hide that `x.com` went too | Say `Removed X (x.com, twitter.com) from your list.` and `X is already on your list.` |
| Bare ending message | False for `reddit`: it is not an ending | `"reddit" is not a full site name. Use the full name, like reddit.com.` |
| `extend`, less than 1 minute left to add | "You can add up to 0 min" | Use the "already 2 hours" row |
| E111b | `/etc/hosts.before-holdfast` from Phase 0 will be found | Ask the user to delete it before E111b |
| V08, V01a | A look once a second misses short connections | State it in the output. The sandbox is the real protection, so also require V11 to have passed on the same profile |

**Missing words:** with `sudo`: `Run this without sudo: holdfast start --for 50m`, because the service refuses root. More than 200 sites: `Your list is full. Remove a site first.` One site: `1 site is on your list.`

**Add**

| Test | Passes when | Kind |
| --- | --- | --- |
| R111_changedFileRefused | A file is changed after the hash list is made: refused, nothing installed | Auto |
| R111_failedInstallRollsBack | Force a failure at each step over an older install: the older version is complete and works | Auto |
| R111_upgradeRefusesOldBuild | After installing a second build, the first build's command is refused, the list is kept and no old file remains | Auto, then User |
| R111_blockStartedMeanwhile | A record appears between the two checks: refused, old service running | Auto |
| R101_lengthOddities | `99999999999999999999m`, full-width digits, `1h 30m`, `1h90m`: refused without a crash | Auto |
| R105_backgroundItemNotice | macOS may announce a background item, perhaps named `sandbox-exec`, and offers a switch in Login Items. Record the exact words. If it is switched off, `status` says that the service is not running | User |

## Agreed

All the engineer's challenges and added tests are accepted. Added after security review 1:

- On a completely full disk, the service and the rescue script switch Holdfast's lines off by changing one byte of each. Sites open again, and the lines are taken out once there is room. The first fix, writing the shorter text over the file, could damage it (review 2, S1).
- A record that cannot be read is tried again for a minute, not treated as missing.
- The limits refuse about 20 system services that Apple's base profile allows. The reviewer's suggested rule for this had no effect, which a new test showed.
- `trust.json` counts only if it is an ordinary file that only its owner can change. The command talks only to a service that an administrator installed.
- The record is written past the drive's own cache.
- Accepted: any program can wake the idle service for 20 seconds (L6), and the service can send SIGHUP to any process (part of L2), because clearing the name cache needs it and macOS cannot narrow it.
- After review 2: the installer script is read before the password question, checks for a block before it touches anything left by a killed install, never deletes the rescue script, moves files back instead of copying them, and allows one install at a time.
