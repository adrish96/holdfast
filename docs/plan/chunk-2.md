# Chunk 2: hosts file editor and rescue script, on copies

PM half. The engineer half is still to be added.

## What the user gets

Still nothing to run, but this is the part that keeps them safe. Holdfast can add its lines to a hosts file and take them out again without touching anything else. The rescue script can always do the same without the rest of Holdfast. All work here is on copies, never on `/etc/hosts`.

## Must do

1. Write Holdfast's section at the top, between `# BEGIN HOLDFAST` and `# END HOLDFAST`, with a `0.0.0.0` and a `::` line for each name. Each generated line ends with `# holdfast` (brief, technical notes).
2. Leave every byte outside the section as it was, whatever the file contains (R104).
3. Report whether the section is exactly right, so the service can repair it (R106).
4. Decide what is Holdfast's by these rules, in both the editor and the script:
   - A marker counts only when it is the whole line. A Windows line ending after it is allowed.
   - Everything between a BEGIN and the next END, with no other BEGIN in between, is Holdfast's.
   - Elsewhere, stray markers and lines ending in `# holdfast` are Holdfast's. Every other line is the user's.
5. Write a temporary copy, check it, then swap it in. Keep owner and permissions. Refuse to follow a link. If any step fails, the file is unchanged and no temporary copy remains (brief, risks).
6. `rescue.sh` stops the service, cleans the hosts file, deletes `state.json` and `current.json`, clears the name cache, then says what happened. It uses only tools that come with macOS, and reads no Holdfast file to decide what to do (R108).
7. The rescue script keeps the site list, and running it twice is harmless. If the service is intact, a new block can start afterwards without reinstalling (R108).

## Tests

**Shared fixtures.** The editor and the script both run on every one.
`U1` is `127.0.0.1 localhost`, `U2` is `10.0.0.5 nas # mine`, `T` is any set of generated lines, `B` and `E` are the markers.

| Clean fixture | Content |
| --- | --- |
| C1 | macOS's standard hosts file |
| C2, C3 | U1, U2 without a final line ending. The same with CRLF throughout |
| C4, C5 | 0 bytes. One line feed only |
| C6 | Mixed LF and CRLF, tabs, trailing spaces and blank lines at both ends |
| C7 | Starts with a UTF-8 byte order mark, and contains the single byte `0xE9` |
| C8 | The user's own `0.0.0.0 reddit.com`, and the comment `# notes on # BEGIN HOLDFAST` |
| C9 | 20,000 lines |

| Damaged fixture | After cleaning |
| --- | --- |
| D1: B T U1 U2 (no END) | U1 U2 |
| D2: T E U1 U2 (no BEGIN) | U1 U2 |
| D3: T U1 T U2 (no markers) | U1 U2 |
| D4: B T E U1 B T E U2 (two sections) | U1 U2 |
| D5: E T B U1 (reversed) | U1 |
| D6: B T U1 B T E U2 (first END missing) | U1 U2 |
| D7: U1 B T E U2 (user line moved above) | U1 U2 |
| D8: B T E U1, whole file saved with CRLF | U1 with CRLF |
| D9: B, T with `127.0.0.1 x.com` in it, E, U1 | U1 |
| D10: B T E U2, with no final line ending | U2 with no final line ending |

| Test | What it does | Passes when | Kind |
| --- | --- | --- | --- |
| R104_cleanFilesRoundTrip | Add the section to C1 to C9, then remove it | Each file is identical to the start, by checksum | Auto |
| R104_bytesBelowUnchanged | Add the section to C1 to C9 | What follows the END line is exactly the original file | Auto |
| R104_randomFilesRoundTrip | Do the same for 500 random byte files, from a fixed seed, with no Holdfast text in them | All identical | Auto |
| R104_damagedFilesClean | Clean D1 to D10 | Each matches its row exactly | Auto |
| R104_sectionContent | Add the default list | 19 `0.0.0.0` lines and 19 `::` lines, each ending in `# holdfast`, inside one pair of markers at byte 0 | Auto |
| R104_addingTwiceChangesNothing | Add the same list twice, then a list with `example.com` | The second result equals the first. The third has one section, with 21 names | Auto |
| R104_keepsOwnerAndMode | Use copies with modes 0644, 0600 and 0444 | Owner, group and mode are the same after adding and removing | Auto |
| R104_refusesLinks | Point the path at a symbolic link to a file | Refused. The link and its target are unchanged | Auto |
| R104_refusesNonFiles | Point it at a folder, a named pipe and a missing file | Refused within 1 second. Nothing is created | Auto |
| R104_failureLeavesFileAlone | Force a failure at each step: temporary copy, write, check, permissions, swap. Also use a locked copy (`chflags uchg`) and a read-only folder | The file is identical each time, and no temporary file remains | Auto |
| R104_killedMidway | Kill the editor 50 times at random moments | The file is always the complete old or the complete new version | Auto |
| R104_keepsAnEditMadeMeanwhile | Append U2 between the editor's read and its swap | U2 is in the result | Auto |
| R106_noticesAnyChange | Delete the section, delete one line, change one address, comment one line out, remove a marker, add a line inside, move the section below U1 | Each is reported as needing repair. An untouched section is not | Auto |
| R106_repairsDamage | Repair D1 to D10 with the default list | One correct section at the top, followed by exactly the bytes in the "After cleaning" column | Auto |
| R108_matchesEditor | Run the script on every fixture | The result is byte for byte the editor's result | Auto |
| R108_worksWithNothingElse | Run it with the service, command and state file missing, then with `state.json` empty, cut in half and filled with random bytes | The hosts copy is clean every time. It exits with 0 | Auto |
| R108_stopsServiceFirst | Replace the tool that stops the service with one that writes to a log | The log shows the stop before the hosts file changes. If the stop fails, cleaning still happens | Auto |
| R108_deletesBlockKeepsList | Run it with all three files present | `state.json` and `current.json` are gone. `list.json` is unchanged | Auto |
| R108_secondRunIsHarmless | Run it twice | The second run changes nothing, exits with 0 and says no lines were found | Auto |
| R108_opensALockedFile | Run it on a copy locked with `chflags uchg` | The copy is clean, and locked again | Auto |
| R108_refusesLinks | Run it with a link in place of the hosts file | The link and target are unchanged. The block files are deleted. It exits with 1 and says what to check | Auto |
| R108_needsSudo | Run the shipped script as an ordinary user | Exits with 1. Nothing changes. It prints the full `sudo` command | Auto |
| R108_reportsLeftovers | Clean C8 | The user's `0.0.0.0 reddit.com` stays, and the script names it | Auto |
| R108_testCopyIsTheShippedScript | Compare the tested copy with the shipped script | They differ only in the block of paths at the top. The shipped script takes no arguments or settings that change a path | Auto |
| R108_noUnsafeShell | Check the script with `sh -n`. Read every command in it | Every tool has a full path. No `rm` uses a wildcard or an unquoted value | Auto |
| R108_neverTouchesBrowsers | Search the script | It names no browser and stops only Holdfast's own service (R211) | Auto |
| E108a, E108b, E108c | On the installed product | In chunk 4, before any other block | User |

**Exact words from the rescue script**

| When | Message |
| --- | --- |
| Done | `The block has ended and your hosts file is clean. Your site list is kept. Reload any page that still does not open.` |
| Nothing to clean | `No Holdfast lines were found in your hosts file. Nothing is blocked by Holdfast.` |
| Leftovers | `These lines are still in your hosts file and stop sites from opening. Holdfast left them because they look like yours:` then the lines |
| No `sudo` | `This needs your administrator password. Run: sudo /usr/local/libexec/holdfast/rescue.sh` |
| Link or unreadable file | `The block has been stopped, but /etc/hosts is not an ordinary file, so it was left alone. Check what it points to, then run this again.` |
| Service would not stop | `The service did not stop, so blocking may come back. Restart the Mac, then run this again.` Exit with 1 |

## Out of scope for this chunk

- The real `/etc/hosts`. No test may open it for writing. Every test checks its checksum before and after the run.
- Watching the file, the timer and the 5-second repair (chunk 3).
- Clearing the real name cache and stopping the real service (chunk 4).
- Backing up the user's hosts file. The brief does not list a stored copy.

## How to build

Engineer half. "Verified" means run on the test Mac on 26 December 2026, on scratch files, as an ordinary user.

**Files:** `Sources/HoldfastCore/HostsFile.swift` (170 lines at most), `scripts/rescue.sh` (about 90, not counted), `Tests/EditLoop/main.swift` (a helper for the kill test, never installed), `Tests/Fixtures/hosts/` (C1 to C9, D1 to D10 as bytes, made by one generator so that CR and final newlines survive an editor and git; add `* -text` in `.gitattributes`).

```swift
public enum HostsText {                                    // pure, bytes only
  static func section(_ sites: [Site]) -> Data             // markers plus "0.0.0.0 h # holdfast\n:: h # holdfast\n"
  static func clean(_ d: Data) -> Data
  static func apply(_ sites: [Site], to d: Data) -> Data   // sites.isEmpty ? clean(d) : section(sites) + clean(d)
}                                                          // "exactly right" is: apply(sites, to: d) == d
public enum HostsError: Error { case notOrdinaryFile, missing, cannotWrite(Int32), keepsChanging }
public struct HostsEditor {
  init(path: String)                                       // "/private/etc/hosts" in release
  func read() throws(HostsError) -> Data
  @discardableResult func update(_ sites: [Site], createIfMissing: Bool = false) throws(HostsError) -> Bool  // true if changed
  #if DEBUG
  var hook: (Step) throws -> Void                          // called before each step, for failure and race tests
  #endif
}
```

**`clean`, one pass over lines split at LF, endings kept.** For comparing only, drop blanks, tabs and CR from the line's end.
BEGIN: flush what is pending, then open. END: throw away what is pending and close. Other line while open: add to pending. Otherwise: drop it if it ends in `# holdfast`, else keep it. End of file: flush. *Flush* keeps pending lines that are not tagged.

**`update`, exact calls**

1. `open(path, O_RDONLY|O_NOFOLLOW_ANY|O_NONBLOCK|O_CLOEXEC)`, `fstat`, require `S_ISREG` and at most 50 MB. This refuses links without a race, and `O_NONBLOCK` stops a named pipe from hanging it. Verified for a link and a pipe.
2. Read all. If `apply` changes nothing, return false without writing. This prevents a loop with the file watcher in chunk 3.
3. `unlink(temp)`, then `open(temp, O_RDWR|O_CREAT|O_EXCL|O_NOFOLLOW_ANY|O_CLOEXEC, 0o600)`. The name is fixed, `hosts.holdfast-tmp`, because the sandbox allows only that literal path. `O_EXCL` makes a planted link fail.
4. `write` in a loop, `fchown`, `fchmod(mode & 0o7777)`, `fcopyfile(from, to, nil, COPYFILE_ACL|COPYFILE_XATTR)`, `fsync`. Not `COPYFILE_STAT`: it copies the lock flag and the old change time. Read the temporary file back through the same descriptor and compare.
5. `renamex_np(temp, path, RENAME_SWAP|RENAME_NOFOLLOW_ANY)`. **The swap closes the read-to-swap race:** the temporary name now holds whatever was really there. Open it with the flags of step 1. If it is not an ordinary file, or its bytes differ from step 2, swap back, `unlink`, and start again, at most 5 times, then `keepsChanging`.
6. `unlink(temp)`. Every failure path unlinks too.

Verified inside the Phase 0 sandbox profile with only the two literal paths allowed: create, change mode, copy the access list and attributes, swap, unlink. With `chflags uchg`, the swap fails with "Operation not permitted" and leaves the file alone. **Not tested:** the same as root on `/private/etc`.

**Traps**

- `/etc` is itself a link, so `/etc/hosts` fails with `O_NOFOLLOW_ANY`. Use `/private/etc/hosts` everywhere, the sandbox profile included.
- `fchown` before `fchmod`.
- A program that holds the old file open and writes after step 5's comparison loses that write. No lock prevents this, because editors ignore locks. Accept it.
- After power loss, the disk may hold the new hosts file and the old record, or the reverse. Chunk 3 handles both at start, so no folder sync is needed.
- macOS has never been shown a line with the `# holdfast` ending: Phase 0's entries had none. Check it first in E101.

**`rescue.sh`.** `#!/bin/sh`, `LC_ALL=C`, `umask 077`, `trap '' INT TERM HUP`, full paths for every tool. One block at the top: `HOSTS`, `DATA`, `LABEL`, `PLIST`, `LAUNCHCTL`, `KILLALL`, `NEED_UID=0`.

1. `/usr/bin/id -u` must equal `NEED_UID`.
2. Stop: `launchctl bootout system/local.holdfast.daemon`. Its exit code is unreliable (not loaded, or still in progress), so poll `launchctl print` until it fails, for 20 seconds. If it still runs, try `launchctl kill SIGKILL`, remember the failure and go on.
3. `[ -L ]` and `[ -f ]` on `HOSTS`. Only root can change `/private/etc`, so checking first is safe here.
4. Find the lines, then delete them by number:
   `cmds=$(/usr/bin/tr '\000' '\001' <"$HOSTS" | /usr/bin/awk '…same rules, prints 2,41d ranges…')`, then `printf '%s\n' "$cmds" | /usr/bin/sed -f /dev/stdin "$HOSTS" >"$TMP"`.
   `awk` only counts and `sed` copies the bytes. Verified against a separate implementation on 600 random files with CRLF, NUL, every byte value and no final newline: 0 differences. 20,000 lines with 10,000 ranges took 0.2 s.
5. Save `stat -f %Sf`, `chflags nouchg,noschg`, `cp -p "$HOSTS" "$TMP"`, write the text into `$TMP` with `>` (keeps its owner, mode and attributes), check that no tagged line or marker is left, `mv -f`, put the saved lock flags back.
6. `rm -f` by exact name: `hosts.holdfast-tmp`, `state.json`, `current.json` and their `.tmp` names.
7. `killall -HUP mDNSResponder`. Then `launchctl bootstrap system "$PLIST"` if the file exists, so a new block can start. **Last**, or the service sees the old record and puts the lines back.

**Traps:** a failure inside `$(a | b)` hides `a`'s exit code, so step 5's check decides what the script says, never the exit codes. `cp -p` copies the lock flag, so unlock first. Print leftover lines through `tr -cd '[:print:]\n'`.

**Order:** fixtures, `rescue.sh` with its tests against the "After cleaning" columns, `HostsText`, script against editor, `HostsEditor`, failure, race and kill tests.

## Challenges to the tests

| Test | Problem | Do instead |
| --- | --- | --- |
| R104_refusesNonFiles | "Missing file: refused, nothing is created" contradicts chunk 3's R106_linesReturn, which deletes the file and wants the section back in 5 seconds | Starting refuses a missing file. Repair during a block recreates it, root, 0644, with only the section (`createIfMissing`, `RENAME_EXCL`). Test both |
| Must do 4, D1 to D10 | Only a CR may follow a marker or tag. One trailing space added by an editor would then hide a blocking line from both cleaners: a lockout | Allow trailing blanks and tabs too. Add D11: every generated line and marker followed by a space. After cleaning: U1 U2 |
| R104_killedMidway | "Random moments" mostly miss the short window. A killed editor also cannot remove its temporary file | Loop the edits in `EditLoop`. After each kill, also run one normal edit and require a clean result and no temporary file. Report how many kills landed inside an edit, and require at least 10 |
| R104_failureLeavesFileAlone | Hooks alone prove only the hooks | Also cause two real failures: a folder in place of the temporary file, and `RLIMIT_FSIZE` set below the file's size |
| R108_worksWithNothingElse | "Exits with 0" with the command to stop the service failing because it is not loaded | Correct, but only if "not loaded" counts as stopped. Fake `launchctl` must cover: stops, was never loaded, stops after 5 seconds, never stops |
| R108_testCopyIsTheShippedScript | Tests run without root, and R108_needsSudo needs the check active | `NEED_UID` is in the block of paths. Nothing else may differ |
| R108_reportsLeftovers | A hosts file with a public blocklist has 100,000 such lines | Show the first 20 and the total. Count only lines that start with `0.0.0.0`, `::`, `127.0.0.1` or `::1`, not `localhost` or `broadcasthost` |
| Messages | No words for a full disk or a failed write, when sites stay blocked | Add: `The hosts file could not be changed, so sites may still be blocked. Restart the Mac, then run this again.` Exit with 1 |

**Add**

| Test | Passes when | Kind |
| --- | --- | --- |
| R104_linkSwappedInMidway | A link or pipe put in place between read and swap: refused, the link is back where it was, its target unchanged | Auto |
| R104_plantedTemporaryFile | The temporary name is a link to another file, or a leftover. The other file is unchanged and the edit works | Auto |
| R104_keepsAttributes | An access list entry and an extended attribute survive adding and removing, in the editor and the script | Auto |
| R108_removesLeftoverTemporaryFiles | Files left by a killed service are gone after rescue | Auto |
| R108_restartsServiceLast | The log shows the service loaded again only after the record is deleted | Auto |
| R108_randomFilesMatchEditor | 500 random files built from markers, tags, CR, NUL and random bytes: script and editor agree | Auto |
| R108_neverSaysCleanWhenNot | Break `awk`, then `sed`, by path. The hosts file is unchanged and the exit code is 1 | Auto |

## Agreed

All the engineer's challenges and added tests are accepted. Two changes while building:

- The script looks at the file through one filter that replaces NUL bytes, because `grep` takes them for the end of a line. The random comparison with the editor found this. The script had refused to act, so nothing was damaged.
- R104_killedMidway uses macOS's standard hosts file, not 20,000 lines. With the large file only 1 to 3 of 50 kills landed inside an edit. With the small one, 33 to 37 did.
- `make test` compares the real hosts file before and after every run.
