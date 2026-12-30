# Security review 2: fixes, installer, uninstaller and command

26 December 2026. Reviewer: the agent that wrote review 1. It did not write the code.

- **Commit:** `85d09e7`. Uncommitted work for the next chunk was in the folder. It was not reviewed.
- **Scope, part 1:** the changes since `4f7dc63` in `Sources/HoldfastCore`, `Sources/holdfastd`, `Sources/HoldfastClient`, `Resources/holdfastd.sb` and `scripts/rescue.sh`.
- **Scope, part 2:** `scripts/install.sh`, `scripts/uninstall.sh`, `scripts/stage.sh`, the `install` rule in the `Makefile`, and `Sources/holdfast`.
- **Method:** read all of it, then ran experiments on a copy of the commit, as an ordinary user. The scripts ran on a pretend disk with only their block of paths changed, as the project's tests do. Disk tests used small APFS images. Nothing ran as root. The real hosts file was not touched.

**Result: 1 Serious finding, 2 Moderate, 7 Low, 6 Notes.** P13 asks for no open serious finding, so S1 has to be fixed before Gate 1.

## Serious

### S1. On a full disk, the new in-place write damages the hosts file

- **Where:** `Sources/HoldfastCore/HostsFile.swift:74` and `:119` to `:127`; `scripts/rescue.sh:91` to `:97`.
- **Scenario:** The disk is completely full when a block ends. The shorter text is written over the start of the file. Then the file has to be cut to its new length, and that needs disk space too. It fails, so the old rest of the file stays behind the new text.
  - **Service:** it tries again every second. Each try reads the damaged file and damages it further. In the end it can find no lines of its own, report success and delete the record.
  - **Rescue script:** it either fails with the sites still blocked, or says "your hosts file is clean" while the file is damaged. It does not look at whether the writing worked.
- **Confirmed:** Yes, on full 30 MB images. The user's own lines appeared several times, with broken pieces such as `dfast` between them.

  | Hosts file | Service's editor | Rescue script |
  | --- | --- | --- |
  | 1 kB, disk full | Damaged, then reported as done | Damaged, still blocked, exit 1 |
  | 3 MB, disk full | Damaged, then reported as done | Damaged, reported as clean |
  | 3 MB, 1.5 MB free | Right | Right |

- **Why the tests pass:** they leave a little space for the disk's own bookkeeping. Fill with several files and run `sync` before the block ends. Review 1 suggested this method after one try that worked. That advice was wrong.
- **Fix:** Do not move or shorten anything in place. Change only the first byte of each Holdfast line to `#`, for example `#.0.0.0 x.com # holdfast`. The size stays the same and the user's lines are never written.
  - This worked on both full images, and the result was still right after unmounting and mounting again.
  - The lines keep their tag, so the normal cleaning removes them later. The service must stay in "ending" until then.
  - The rescue script should say that the block is off, and ask the user to free space and run it again.
  - A crash in the middle does no harm.

## Moderate

### M1. After a killed install, `make install` can delete the rescue script during a block

- **Where:** `scripts/install.sh:117`, before the check at `:124`; also `:75` to `:77`, `:88`, `:205` to `:207`, and the message at `:64`.
- **Scenario:** The first install is killed, or the power fails, after the service has started but before the installer removes its `complete` mark. Holdfast works. Later the user runs `make install` during a block. The installer first "puts the old version back". There was no old version, so it deletes everything: service, command, launchd file and rescue script. Then it sees the block, refuses, and says "Nothing was installed".
  - The running service can still end the block. If the Mac restarts first, nothing ends it, and `rescue.sh` is gone.
  - The same happens if a kill cuts short the deletion of the old copy and leaves the mark without the files. This can follow any failed update.
  - With an old version present, the files are swapped under a running service, although the message says that nothing happened.
  - If lines are left in the hosts file and nothing is installed, the installer refuses and names a rescue script that does not exist.
- **Confirmed:** Yes, for the first install, for a mark without files and for the wrong advice. All installed files were gone in the first two. The time in which a kill does this is short, well under a second.
- **Fix:**
  - Run `refuse_during_block` before `put_back`, and stop the service before putting anything back.
  - Never delete `rescue.sh` in `put_back`.
  - Remove `complete` before deleting the old copy (`:88`). Remove it as soon as the new service runs.
  - When the installed rescue script is missing, name the copy in the project: `sudo /bin/sh scripts/rescue.sh`.

### M2. A program of the same user can change the installer while the password is asked for

- **Where:** `Makefile:42`.
- **Scenario:** `sudo` asks for the password first and reads `scripts/install.sh` afterwards. The user can write to that file, so any program of theirs can too. It waits for the password question, changes the file, and its commands run as root. The list of files is protected against this, because its hash is taken before the question. The script is not.
- **Confirmed:** Yes, with a stand-in for `sudo` that waits one second. The changed script ran.
- **Fix:** Read the script before the question: `sudo /bin/sh -c "$$(cat scripts/install.sh)" install.sh <stage> <hash>`. In the same test, the original ran. This closes the easy gap only. A hostile program that is already there can change the sources or the build before `make install`. Nothing in the project can stop that, so say it in the documentation.

## Low

### L1. Undoing an update fails on a full disk

- **Where:** `scripts/install.sh:69`, `:76` and `:88`.
- **Scenario:** The disk fills up during an update. Putting the old version back makes copies, which fail. The old copy is then deleted. The result is a mix of old and new files, while the message says "Nothing was installed" or "the version you had is back". If the trust file and the command do not match, the command stops working until the next install. The rescue script stays usable, because each file is replaced in one step.
- **Confirmed:** Yes. The new rescue script and profile stayed next to the old service.
- **Fix:** Move the saved files back with `mv`, which needs no space for a copy. If one fails, keep the old copy and say so.

### L2. Two installs at the same time break each other

- **Where:** `scripts/install.sh:117` to `:119` and `:128`.
- **Scenario:** The second run deletes the working folder of the first.
- **Confirmed:** Yes. Both failed, and nothing was installed. It needs the password twice.
- **Fix:** Take a lock with `mkdir` on a fixed path before touching the working folders, and handle a lock left by a killed run.

### L3. Uninstalling leaves the installer's working folders

- **Where:** `scripts/uninstall.sh:54` to `:68`.
- **Scenario:** After a killed install, `holdfast.new` and `holdfast.old` stay in `/usr/local/libexec`. The uninstaller says that Holdfast is removed. R111 says it leaves no files behind. Files ending in `.holdfast-new` can stay as well.
- **Confirmed:** Yes, for the two folders.
- **Fix:** Remove those two folders by name, with the same link check as in the installer, and the `.holdfast-new` file next to each installed path.

### L4. A power cut during an update may leave empty files

- **Where:** `scripts/install.sh:188` and `:207`.
- **Scenario:** Nothing forces the copies out to the disk. After a power cut, the mark or a replaced name may be there while the contents are not. That could include `rescue.sh`.
- **Confirmed:** No. Not tested.
- **Fix:** Run `/bin/sync` before writing `complete` and again before removing it.

### L5. A list that cannot be read is replaced by the default list

- **Where:** `Sources/holdfastd/Service.swift:191`.
- **Scenario:** `list.json` fails to open for a passing reason. `add` then saves X, Reddit, LinkedIn and the new site over the user's own list. `start` blocks the wrong sites. The state file got a fix for this, but the list did not.
- **Confirmed:** By reading.
- **Fix:** When the read throws, answer `cannotSave` and change nothing. Use the defaults only when the file is missing or damaged.

### L6. One check still cannot tell "missing" from "unreadable"

- **Where:** `Sources/holdfastd/Service.swift:116`.
- **Scenario:** `(try? store.read(.state)) == .some(nil)` is meant to be true only when there is no record. Swift flattens the result of `try?`, so it is also true when reading fails. The service can then drop a record it could not read. This needs a hosts file that is a link or a folder as well, so the effect is small.
- **Confirmed:** Yes, for the expression, in a small program.
- **Fix:** Use `do` and `catch`.

### L7. The service can still reach the system log socket

- **Where:** `Resources/holdfastd.sb:5`.
- **Scenario:** `(deny network*)` has the same limit as the general `mach-lookup` rule: it does not cancel the one path that `system.sb` allows by name. A hijacked service could write to the system log. It cannot reach the network.
- **Confirmed:** Yes. Connecting to `/private/var/run/syslog` worked under the profile.
- **Fix:** Add `(deny network-outbound (literal "/private/var/run/syslog"))`. This refused it in the same test.

## Notes

- **N1.** The coordinator was right about `(deny mach-lookup)`. A refusal by prefix, `(global-name-prefix "")`, does not work either. The list of names can become too short after a macOS update. Add a test that reads the names from `system.sb` and fails when one is not in the profile.
- **N2.** A record that stays unreadable for a minute ends the block. That is a fair choice between ending early and locking the user out.
- **N3.** The in-place code in the rescue script runs after any failure, not only on a full disk. With the fix for S1 that is safe.
- **N4.** After `make install`, `sudo` may remember the password for some minutes in that Terminal window. `sudo -k` at the end of the rule would stop that.
- **N5.** If an install is killed before `installed.txt` is in place, the uninstaller says "Holdfast is not installed" although some files are there. Running `make install` again repairs it.
- **N6.** The uninstaller keeps the caller's `HOME` when it runs `defaults` as the user. With another administrator's account this may miss the preferences. `sudo -H` avoids that. The file itself is removed by its full path.

## Findings of review 1

| Finding | Now |
| --- | --- |
| M1 full disk | Not fixed. See S1 |
| M2 unreadable record | Fixed for the record, by reading. See L5 and L6 for what is left |
| L1 edit at the wrong moment | Fixed, by reading. The file's mark is taken before the check, and the contents are read again every 30 seconds |
| L2 wide profile | Mostly fixed. Of the 13 services tried, only the two needed ones answered. SIGHUP stays, by choice. See L7 |
| L3 folder in the way | Fixed. The service removes an empty folder, the rescue script any folder |
| L4 owner of `trust.json` | Fixed, by reading |
| L5 fake service | Fixed, by reading. The shipped client asks only for a system service |
| L6 strangers start the service | Accepted |
| L7 failed start | Fixed, by reading |
| L8 power cut | Fixed, by reading. Not tested |
| N3 time added twice | Fixed, by reading |

## Checked and found sound

**Installer**

- Every folder it uses must be a real folder that belongs to root, without write access for others and without an access list that allows anything. An ordinary user cannot plant links or files in them afterwards.
- Files are copied to a folder only root can open, and the copies are checked against the list. A link in the build folder only leads to a wrong hash. The originals are not used again.
- Only fixed names can be installed. `..` is refused.
- Programs must have the hardened runtime and no special rights. The new service must start before the old one is touched.
- A block that starts during the install is noticed after the service has stopped. The service is then started again.
- In an update, `rescue.sh` is replaced first and in one step, so a working one is always there. M1 is the exception.
- The script is read to its end before it does anything, so changing it while it runs has no effect.

**Uninstaller**

- Files in the user's home folder are removed as that user, with full paths. A link there gains nothing.
- The home folder comes from the system's user records and the user number from `trust.json`, which only root can change.
- It removes only names that belong to Holdfast. Folders are removed only when they are empty.
- It checks for a block before and after stopping the service.

**Rescue script**

- `rm -rf` is used only on fixed names in folders that only root can write to.

**Command**

- It runs without special rights and refuses to run as root. What the user typed is made safe before it is printed. Lengths are limited to six digits, so the sums cannot overflow.

**Size:** `HoldfastCore` and `holdfastd` together have 740 lines.

## Not checked

- Anything as root: the real install, uninstall and update, and the real `sudo`.
- A real power cut or restart in the middle of an install.
- The new tests were read in part and not run.
- `scripts/verify-privacy.sh`, beyond a look for `sudo`: it has none.
- The points under "Not checked" in review 1 are still open.
