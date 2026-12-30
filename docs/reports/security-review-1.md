# Security review 1: background service and rescue script

26 December 2026. Reviewer: an agent that did not write the code.

- **Commit:** `4f7dc63`. Uncommitted work for chunk 4 was in the folder at the time. It was not reviewed.
- **Scope:** `Sources/HoldfastCore`, `Sources/holdfastd`, `Sources/HoldfastClient`, `Resources/holdfastd.sb`, `Resources/local.holdfast.daemon.plist`, `scripts/rescue.sh`, `scripts/sign.sh`.
- **Method:** read all of it, then ran small experiments on a copy of the commit, as an ordinary user, on scratch files. Service tests used launchd jobs in the user's own session with the shipped profile. Nothing ran as root. The real hosts file was not touched.

**Result: no Serious finding. 2 Moderate, 8 Low, 7 Notes.** No way was found for an ordinary user to gain root, or to end a block early.

## Serious

None.

## Moderate

### M1. With a full disk, the block does not end and the rescue script fails too

- **Where:** `Sources/HoldfastCore/HostsFile.swift:72` and `:118`; `scripts/rescue.sh:82` and `:107`.
- **Scenario:** The disk fills up during a block. Any program can do this without administrator rights. At the end time, the service must write a new copy before it can swap it in. That fails on every try, so the sites stay blocked. The user runs the rescue script. It also needs a new copy, so it fails. It then says "Restart the Mac", which does not help. R108 says the script always ends the block.
- **Confirmed:** Yes, on a full 6 MB APFS image. The editor failed 20 times out of 20 with "no space left" (error 28). The rescue script exited with 1 and left the lines in place. The service keeps the record and ends the block once space is free, by reading and by the project's own test.
- **Fix:** In the rescue script, if the copy fails, fall back to writing the cleaned text over the existing file, then shortening it. The cleaned text is always shorter. On the same kind of full image, this worked. Hold the cleaned text in memory and check it first. At least, tell the user to free some space. The service could use the same fallback, only when cleaning and only for "no space left".

### M2. A file that cannot be read is treated as a file that is not there

- **Where:** `Sources/holdfastd/Service.swift:33`, `:102` and `:105`; `Sources/holdfastd/Store.swift:20`; `Sources/HoldfastCore/HostsFile.swift:94`.
- **Scenario:** At launch, `state.json` fails to open for a passing reason, such as a disk error or too many open files on the whole Mac.
  - If only the record fails, a valid block ends early and its record is deleted.
  - If the hosts file fails too, line 102 takes it for "not Holdfast's to clean". The service deletes the record, reports idle and healthy, and exits. Holdfast's lines stay in the hosts file. This breaks the rule at `Service.swift:6`: never delete the record while the lines are there.
- **Confirmed:** The logic, yes. Making both files unreadable for one launch gave: idle, record deleted, lines still there, ready to exit. A real disk error or full file table was not tested. It is unlikely, and no way was found for an ordinary user to cause it at the right moment. The next launch of the service cleans the lines.
- **Fix:** Let `Store.read` tell "not there" (`ENOENT`) from every other failure. On another failure, change nothing and try again on the next tick. In `HostsEditor.open`, report "not an ordinary file" only for `ELOOP` or a wrong file type, and give other errors their own case. Use the exception at line 102 only for the first.

## Low

### L1. An edit at the wrong moment switches blocking off unnoticed

- **Where:** `Sources/holdfastd/Service.swift:186` to `:190`, and `:84` to `:87`.
- **Scenario:** The service changes the hosts file, then records what the file looks like. If another program with administrator rights, such as VPN software, replaces the file in between, the service records the replaced file as correct. During `add`, the gap includes one or two saves to disk. The lines do not return until the file changes again, and health says `ok`. This breaks R106.
- **Confirmed:** Yes, with the test hook. After 100 seconds the sites were not blocked and health was `ok`.
- **Fix:** Let `update` return the identity of the file it put in place, and compare with that. Also check the contents at every 30-second checkpoint.

### L2. The profile allows more than the service needs

- **Where:** `Resources/holdfastd.sb:4` and `:31`.
- **Scenario:** A hijacked service could:
  - Send SIGHUP to any process. Many programs stop when they get it, including ones that run as root.
  - Talk to about 20 system services that `system.sb` allows, such as `trustd`, `analyticsd` and `cfprefsd`. `trustd` can fetch certificates from the internet, so it might carry data out. That was not tested.
  - Read `/etc/passwd`, `/etc/master.passwd` and system folders. P11 says "any file except its own data and the hosts file".
- **Confirmed:** Partly. The rules were read. A narrower profile was tested: no signals, neither password file, and only the two `opendirectoryd` names. Start, add, the caller check and the access list all still worked, as an ordinary user.
- **Fix:** After the import, add `(deny mach-lookup)` and allow only `com.apple.system.opendirectoryd.membership` and `.libinfo`. Deny the two password files. Test whether `mDNSResponder` notices the hosts file without the signal. If it does, remove the signal rule and `clearNameCache`. Then repeat the tests as root. Correct the wording of P11: system files stay readable.

### L3. A folder with the temporary name blocks the end and the rescue

- **Where:** `Sources/HoldfastCore/HostsFile.swift:117`; `scripts/rescue.sh:81`.
- **Scenario:** `/etc/hosts.holdfast-tmp` is a folder. The service cannot remove it, so the block never ends. The rescue script cannot remove it either, and fails. Only root or a hijacked service can create it. The profile allows the service to do so. A folder called `state.json` would keep the service in "ending" in the same way.
- **Confirmed:** Yes, for the temporary name, in both the service and the rescue script. The service recovered once the folder was gone.
- **Fix:** In the rescue script, use `rm -rf` on that one fixed path and on the four data paths. It does not follow links.

### L4. `trust.json` is not checked for its owner

- **Where:** `Sources/holdfastd/Daemon.swift:22`.
- **Scenario:** The plan says "Require owner root". The code does not check it, and it follows links. If an installer mistake left the file writable by the user, any program could add its own hash and be trusted.
- **Confirmed:** By reading.
- **Fix:** Open it with `O_NOFOLLOW_ANY`. Require an ordinary file, owner root, and no write permission for group or others. In test builds, require the current user.

### L5. The client does not check that it is talking to the real service

- **Where:** `Sources/HoldfastClient/Client.swift:23`.
- **Scenario:** The connection does not ask for a system service. A program of the same user can register the same name in the user's session. While Holdfast is not loaded, and perhaps also when it is, the command would talk to the fake. It would say that sites are blocked when they are not.
- **Confirmed:** Partly. The default lookup found a service in the user's session, and the `.privileged` lookup did not. Which one wins when both exist was not tested.
- **Fix:** Use `options: .privileged` in release builds. Test builds need the present behaviour. Consider requiring the service's code hash as well.

### L6. Any program can keep starting the idle service

- **Where:** `Resources/local.holdfast.daemon.plist:24`; `Sources/holdfastd/Service.swift:26`.
- **Scenario:** A program that is not trusted sends one message. launchd starts the root service, which refuses and runs for 20 seconds. Repeating this keeps it running almost all the time, against P10. The caller gains nothing else. An allowed caller that asks for status every few seconds has the same effect.
- **Confirmed:** Yes. One message from a stranger started a stopped service.
- **Fix:** None is possible for the first case while launchd starts the service on demand. Record it as accepted. The menu bar app must read `current.json` and not poll the service.

### L7. A failed start can leave lines behind

- **Where:** `Sources/holdfastd/Service.swift:195`; `Sources/HoldfastCore/HostsFile.swift:84`.
- **Scenario:** `update` swaps the new file in, finds a problem and cannot swap back. It reports an error although the lines are in place. `commit` believes the hosts file was never changed, so it deletes only the record. The lines stay until the next launch. In the same case the temporary file holds the user's own version, and the next try deletes it (`:117`).
- **Confirmed:** By reading. It needs two failures in a row.
- **Fix:** When a start fails for any reason after the record was saved, call `finish()`. It is harmless when there is nothing to clean. If the second swap fails, keep the user's version under another name.

### L8. A sudden power cut may lose the record

- **Where:** `Sources/holdfastd/Store.swift:40`.
- **Scenario:** On macOS, `fsync` does not force data out of the drive's own cache. A forced power-off just after a checkpoint could leave a damaged `state.json`. The service would then end the block at the next start. A checkpoint is written every 30 seconds, so someone could try this on purpose.
- **Confirmed:** No. Not tested.
- **Fix:** Use `fcntl(F_FULLFSYNC)` for `state.json`, and fall back to `fsync` if it fails.

## Notes

- **N1.** Any program of the same user can run `holdfast start` or `holdfast add`. It can block up to 200 sites of its choice, again and again, including sites that carry security updates. This follows from having a command. The rescue script is the way out.
- **N2.** A hijacked service can write anything into the hosts file, so it could send a site to another address. The profile cannot prevent this.
- **N3.** `Client.swift:16`: if the service crashes after it added time but before it answered, the client asks again and the time is added twice. The 2-hour limit still holds.
- **N4.** The profile allows only the command's program file (`holdfastd.sb:14`). The app must be added when it exists, or its calls will be refused.
- **N5.** `sandbox-exec` is marked as outdated by Apple. If a macOS update removes it, the service cannot start and a running block needs the rescue script.
- **N6.** `rescue.sh:72` calls a missing hosts file "not an ordinary file". The text could be clearer.
- **N7.** `sign.sh` signs whatever is in the build folder, which the user can write to. Another program could change a build before it is installed. Review this with the installer.

## The rules

| Rule | Met? |
| --- | --- |
| P01 | Yes, for the reviewed code. It has no network calls, and the profile refuses connections, listening and name lookups. See L2 for `trustd` |
| P05 | Only the service and the rescue script need root. File ownership depends on the installer, which was not reviewed |
| P06 | Yes. The code hash is checked for each connection, and the user ID too. See L4 |
| P09 | Yes. Six fixed commands, no paths, no shell. Every input is checked in the service |
| P10 | Yes for normal use: it stopped within 24 seconds. See L6 |
| P11 | Partly. The network is denied and other files cannot be written. System files can be read, so the wording is not met literally. See L2 |
| P12 | Not yet possible to check. The extension and its helper do not exist. The helper's hash must never go into `trust.json` |
| P13 | Yes. 693 lines, and this review. The review must be repeated after changes |

## Checked and found sound

**Callers**

- The release command and service are signed with the hardened runtime and without `get-task-allow`. Code injected through `DYLD_INSERT_LIBRARIES` was ignored, while the unsigned build accepted it. A debugger was refused.
- Neither program loads a library from outside macOS.
- 2,000 open connections, 2,000 strange messages and 60 messages of 20 MB from a stranger: the service stayed at about 10 MB, answered a real caller in 0.02 seconds and did not restart.
- Hashes are checked for length and characters, so a bad trust file cannot break the requirement text. Test settings are not in the release program.

**Files**

- Under the profile, the probe could not hard-link, rename or change another file, nor write through a link.
- Setting the setuid bit on the hosts file or a data file had no effect under the profile, so a hijacked service cannot leave a root program there. Tested as an ordinary user only.
- Copying attributes worked under the profile for eight kinds, including quarantine and `com.apple.macl`.
- All temporary files are created new, with mode 0600 and without following links, in folders only root can write to.

**Lockout and crashes**

- 60,000 records with extreme or odd numbers, together with extreme clock values: no crash. No accepted block lasted more than 2 hours and 10 seconds, in steps of 10 seconds.
- Conversions from `Double` to `Int` happen only after the length was checked. Comparing with the largest whole number does not overflow.

**Ending early**

- The timer's clock matches the clock that counts through sleep and cannot be set. Clock changes while the Mac runs only move the shown time.
- After a restart, a clock that went back gives no credit and adds no time.
- An ordinary user cannot signal the root service. A killed service resumes from the record.

**Rescue script**

- It uses full paths for its tools, quotes its variables and sets its own locale and file mask. It reads no Holdfast file to decide what to do.
- It worked on copies with no final line break, with the locked flag set, and with a link at the temporary name. The link's target was not changed.

## Not checked

- Anything as root: the installed service, the real hosts file, and the profile with root's rights.
- A real restart, Safe Mode, real sleep, a power cut, and changing the clock from Recovery.
- Turning Holdfast off under Login Items in System Settings. If macOS then stops the service during a block, the sites stay blocked until the rescue script runs. Test this at Gate 1.
- What launchd does after many crashes in a row.
- A second macOS account.
- Whether `cfprefsd`, `trustd` or `analyticsd` would do anything useful for a hijacked service.
- Whether the SIGHUP clears the name cache.
- The installer, the uninstaller and the command.
