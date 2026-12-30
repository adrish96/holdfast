# Security review 3

**Commit:** `da68a3e` on `main`. **Date:** 26 December 2026.

**Result:** no Serious finding, 1 Moderate, 9 Low, 9 Notes. The Moderate one is in the uninstaller and the installer, not in the service. Fix it before installing.

## Scope and method

I had not seen this code before. I read the brief sections I was given, then all of `Sources`, `Extension`, `Resources`, `scripts` and the `Makefile`. I searched `docs/decisions.md` for a few words. I did not open `docs/plan`. I listed the names of the earlier reports but did not open them.

The working copy had an uncommitted change in `scripts/measure.sh` from someone else. I reviewed the committed version.

All experiments ran as an ordinary user, on a copy of the commit in a scratch folder. I never used sudo and did not touch the real hosts file, `/Library`, `/usr/local`, `/Applications` or the user's Brave profile.

| Experiment | Result |
| --- | --- |
| `/bin/rm -rf` on a folder while another program swaps a subfolder for a link | Files outside the folder were deleted in 773 of 2,741 runs |
| The project's `uninstall.sh`, with only its paths block changed, on a scratch tree with the same attack | Files outside were deleted in 126 of 344 runs |
| Adding a line to a bash script while it runs | The new line ran |
| `holdfastd.sb` with a probe program | See “What is sound” |
| The service on a full disk image | The exit could not be requested. Confirming an earlier request opened the sites |
| Throwaway Brave with the extension, two blocked visits | Brave's history kept the block page's address with site, end time and moment |
| The debug service as a scratch login job, called by a program it does not trust | Refused, but the call started the idle service |
| `rescue.sh` on a copy with a form feed after the tag | It could not clean the file |

## Serious

None found.

## Moderate

### M1. Uninstalling or updating can delete files anywhere on the Mac

**Where:** `scripts/uninstall.sh:67`, `scripts/install.sh:92`, `:94`, and `clear_folder` at `:166` after `place_app` at `:86`.

**Scenario:**

1. `/Applications` can be written by every administrator account. A program running as such a user, without a password, moves `Holdfast.app` aside and puts its own folder there.
2. The owner later runs the uninstaller with sudo. It checks only that the top folder is a folder and not a link. Then root runs `rm -rf` on it.
3. The program keeps swapping a subfolder for a link to another folder. macOS's `rm` sometimes follows the link and deletes what is there, as root.

An update has the same problem. It moves the foreign folder into `holdfast.old` and deletes it there. That working folder is closed to others, but a program that already sits inside the moved folder can still rename things in it.

**Confirmed:** yes for the uninstaller, with its own code on a scratch tree. I also confirmed that renaming inside a folder still works after its parent is closed. For the installer this is from reading only. My test of its `clear_folder` was stopped by a safety check before it ran.

**Not tested:** whether macOS's own protection of apps stops step 1. The folder rights allow it.

**Why Moderate:** it needs a harmful program already running as an administrator user, and it needs the owner to uninstall or update. But the uninstaller is meant to be safe to run as root, and the damage has no limit.

**Fix:** never let root delete a tree that somebody else owns.

- Best: install the app in `/usr/local/libexec/holdfast/`, where only root can write. Start it from there in the launchd file. Put only a link in `/Applications`. This also fixes L1.
- Smallest: move the app into the closed working folder first. Delete it as root only if the top folder belongs to root and others cannot write to it. If not, leave it and tell the user, or delete it as the user with `sudo -u`.

## Low

### L1. A swapped app would start at login in every account

**Where:** `Resources/local.holdfast.app.plist:9`, `scripts/install.sh:21`.

The login job belongs to root and runs `/Applications/Holdfast.app` for every account that logs in. A program of one administrator user can replace that app without a password. Its code then starts by itself in another person's account. The service would not accept the swapped app, so the block is safe. But the emergency exit is gone until the app is back, which leaves only the rescue script. This is weaker than rule P05 intends.

**Confirmed:** by reading and folder rights only. **Fix:** the best fix of M1.

### L2. The emergency exit cannot be requested on a full disk

**Where:** `Sources/holdfastd/Service.swift:213`.

The request is refused when it cannot be saved. So on a full disk the 10-minute wait never starts. The block still ends on time, and the rescue script works. The app does say to check the disk.

**Confirmed:** yes, on a full disk image. An exit requested before the disk filled up did open the sites. **Fix:** keep the request in memory, answer yes, and save it when there is room. A restart then starts the wait again, which the brief already accepts.

### L3. `check-install.sh` lowers the installer's care for 12 minutes

**Where:** `scripts/check-install.sh:62`, `:37`, `:121` to `:128`.

- The script keeps the sudo permission alive from step 2 to the end. Bash reads the script piece by piece, so a line added meanwhile runs too, and it can use sudo without a password.
- Line 123 builds test code from the project folder in the same Terminal tab while that permission is alive. By default macOS shares it within one tab.
- Line 37 can run `scripts/rescue.sh` from the project folder as root.
- Line 125 runs `chown -R` as root on a folder the user owns. It could be raced like `rm` in M1. Files elsewhere could then become root's. I did not test this one.

**Confirmed:** only that a running script picks up new lines. **Why Low:** almost all of it needs write access to the project folder. A program with that access can already change `install.sh` before the password is typed.

**Fix:** put everything in a `main` function called on the last line with `exit`. Build the probe before the password. Make the work folder as root, with `sudo mktemp -d` and `sudo install`. Drop the project copy of the rescue script.

### L4. Stopping `check-install.sh` at a bad moment leaves no service

**Where:** `scripts/check-install.sh:75` to `:78`, `:88`, `:95`.

- Control-C between lines 75 and 78 leaves `holdfastd` under another name. `finish` cleans the hosts file but does not put the program back. Later blocks do not start. `make install` repairs it, but the extra file stays, and the uninstaller then says it kept a folder.
- Line 88 does not check that the block started. If it did not, line 95 really uninstalls Holdfast.

**Confirmed:** by reading. **Fix:** move the program back in `finish`. Leave out line 95 unless `is_blocking` is true.

### L5. After a killed install, a second failed install leaves the wrong state

**Where:** `scripts/install.sh:197` to `:206`, and `undo` at `:140` to `:152`.

- Without a block: line 198 stops the service but does not set `service_stopped`. If the run then fails early, for example on a changed file, nothing starts the service again. Commands get no answer until a restart or a good install.
- During a block: line 199 puts the old files back, but the new service may already be running. If the run then fails, that service accepts only the new app. The old app is on disk, so the emergency exit does not work until the Mac restarts. The block still ends on time.

**Confirmed:** by reading. **Fix:** set `service_stopped=yes` at line 198. During a block, restart the service right after line 199.

### L6. An install from a second administrator account takes over the exit

**Where:** `scripts/install.sh:178` and `:269`.

If another administrator runs `make install` during a block, the new trust file names that person. The first user can no longer read the block or use the emergency exit. The sites stay blocked until the end time.

**Confirmed:** by reading. **Fix:** during a block, refuse when the user differs from the one in `trust.json`.

### L7. Brave's history keeps a record of blocked visits

**Where:** `Extension/core.js:71` and `:72`, `Extension/page/blocked.js:1`.

The comments say that nothing after the `#` is stored. That is not so. Brave's history gets the block page's address with the site, the end time and the moment of the visit. It also gets the stop page. This stays when counting is off and after `holdfast erase`. `counts.json` was made to avoid exactly this detail. Brave also keeps the address the user opened, as it would without Holdfast. Private windows were not checked.

**Confirmed:** yes, in a throwaway Brave. **Fix:** correct the two comments, and say in the help and the brief that Brave's own history shows blocked visits. Asking for access to the history to clean it would be worse.

### L8. The extension can be given sites that are not on the list

**Where:** `Extension/popup.js:36` to `:48`, `Extension/bg.js:71` and `:92` to `:98`.

The popup asks Brave for any valid name the user types, on the list or not. Access to a site that is not on the list, or was removed from it, is given back only when the next block starts. Rule P03 says only sites on the list. The user has to approve each one in Brave, and the extension does nothing with the extra access.

**Confirmed:** by reading. **Fix:** let the helper also pass the saved list, which this user may already read. Then ask only for names on it, and give back the rest at once. This changes what the helper reads, so it needs the owner's yes.

### L9. A form feed after the tag stops rescue, install and uninstall

**Where:** `scripts/rescue.sh:48` against `:61`, `scripts/install.sh:109`, `scripts/uninstall.sh:24`.

The search pattern allows any white space after `# holdfast`. The cleaning allows only space, tab and return. With a form feed there, the rescue script finds a line but cannot remove it, and says sites may still be blocked. The installer and uninstaller refuse for the same reason. Only an administrator could write such a line, and Holdfast never does.

**Confirmed:** yes for the rescue script. **Fix:** allow only space, tab and return in all three patterns. `grep` needs the real characters there, not `\t`.

## Notes

- **N1.** Any program of the same user can run `holdfast start --for 12h`, and can fill the list up to 200 sites first, a bank included. It can start again after each exit. The brief accepts this.
- **N2.** Any program that calls the service starts it for about 20 seconds, even when it is refused. So another account can keep it running while idle, against the aim of P10. Confirmed.
- **N3.** The typed sentence is not a security barrier. A program with macOS's Accessibility permission could press the buttons and type it. The service still enforces the 10 minutes, so nothing is gained by hijacking the app.
- **N4.** The brief credits switched-off time only when automatic time is on. The code always does. `docs/decisions.md` explains it. Changing the clock needs an administrator password on this Mac.
- **N5.** Safe mode may not start the service. Sites would then stay blocked past the end time until a normal start or the rescue script. Not tested. If true, add it to the help.
- **N6.** `scripts/install.sh:102` compares the launchd file before it is checked. A program could swap it afterwards. The later check still allows only the listed file, so the worst case is a changed job that waits for a restart. Compare the checked copy instead.
- **N7.** `trust.json`, `created.txt` and `installed.txt` are not in the brief's table. They hold a user number, code hashes and paths. The names of the sites also appear in “The block has ended” notifications, which macOS keeps for a while.
- **N8.** The block page shows any site and name given in its address. A crafted file link could say “Open LinkedIn” and lead elsewhere. A web page could not open the file in my test.
- **N9.** Web pages can add to the visit counts by opening a blocked site. In my test one page raised the count for X by one. `verify-privacy.sh` leaves its work folder in `/private/tmp`, and 14 were there.

## What is sound

- **Hosts file.** It is replaced in one step, links are refused, the user's lines survive, and a full disk still opens the sites at the end.
- **Order of steps.** The record is written first and deleted last. A crash at any point I followed either continues the block or cleans it up.
- **Time.** The time left counts on a clock nobody can change. A changed clock moves the shown end, not the time left.
- **Requests.** The service checks lengths, names, undo and exit times itself. I found no order of requests that ends a block early. Undo of a start works only in the first 30 seconds, and undo of a site only for the site just added.
- **Exit.** The wait is kept across a crash and starts again after a restart. A damaged value never counts as ready.
- **Callers.** The service requires the exact code hash and the right user. The release programs are signed with the hardened runtime, have no special rights and contain no test hooks. A program that was not listed got no answer.
- **Service limits.** The probe could not connect, use the system log socket, start a program, fork, read a home file, read the password file, or write in the three other places I tried. It could write the listed files. Of the ten macOS services I tried, it reached only the two that look up users.
- **Installer copies.** Files are copied to a closed folder and checked there against a list whose hash was taken before the password. The script itself is read before the password too.
- **Helper.** It accepts only the extension's address, limits message size, writes only known site names and has no way to reach the service.
- **Extension.** It asks for four permissions and three default sites. It has no code that fetches, injects or closes a tab or window. It does unload tabs, which loses unsent text, as the help says.
- **Web pages.** A page could not load the stop page by the extension's ID and could not read the address of the window it opened.

## Privacy and security rules

| Rule | Result | Reason |
| --- | --- | --- |
| P01 | Holds | No network code found. The service's limits refuse connections |
| P02 | Mostly | Extra install files (N7). Brave's own history (L7) |
| P03 | Mostly | Access can go beyond the list for a while (L8). Holdfast's code writes no full address |
| P04 | Holds | No packages. The Swift version is pinned |
| P05 | Mostly | The app in `/Applications` can be replaced as a whole (L1) |
| P06 | Holds | Exact code hash and user, on every connection |
| P07 | Holds, by reading | `erase` was not run |
| P08 | Not run | I only read `verify-privacy.sh` |
| P09 | Holds | Fixed commands, own checks, no paths, no shell |
| P10 | Mostly | It stops when idle, but any program can start it (N2) |
| P11 | Mostly | Own files and the hosts file only, plus macOS's shared system files. One of those is the list of local accounts, which an ordinary user can also read |
| P12 | Holds | The helper cannot reach the service |
| P13 | Holds | 842 lines, counting `HoldfastCore` and `holdfastd` |

## What I could not check

- Anything as root: the installed service, the real installer, and the limits when root runs them.
- Whether macOS stops one program from replacing an app in `/Applications`.
- The race in M1 inside the installer, and the `chown -R` race in L3.
- Real restarts, sleep, a power cut, safe mode and Recovery.
- The app's windows. I read their code but did not open them.
- Safari, and Brave's private and Tor windows.
- I did not run the project's own test suite.

## Fixes checked

**Commit:** `0d44128` on `main`, 27 December 2026. I reviewed only what changed since `da68a3e` in `Sources`, `Extension`, `Resources`, `scripts` and the `Makefile`.

**Result:** no open Moderate or Serious finding. Three new Low findings and five Notes, all small.

Experiments again ran as an ordinary user on scratch copies. I did not run the new installer. A safety check had refused my earlier test of `clear_folder`, so everything about `install.sh` here is from reading.

| Finding | Result | How checked |
| --- | --- | --- |
| M1 | Fixed | The app is now in a folder only root can write. Root no longer deletes any folder in `/Applications`. I ran the new uninstaller with a foreign folder and a foreign link there: both were left alone. Its own link was removed |
| L1 | Fixed | By reading. The login job and the service's limits both name the root-only path |
| L2 | Fixed | On a full disk image. The request was accepted, an early confirmation was refused, asking again did not reset the wait, and the sites opened after 10 minutes. If the service restarts while the disk is still full, the request has to be made again |
| L3 | Fixed | A line added to a script of this shape while it ran was ignored. The test program is built before the password, and its work folder belongs to root. The project copy of the rescue script is no longer used |
| L4 | Fixed | By reading. One rare leftover is in A3 |
| L5 | Mostly fixed | By reading. What is left is in A1 and A2 |
| L6 | Fixed | By reading. During a block the installing user must match `trust.json`. If that file is missing, the update is refused, which is the safe side |
| L7 | Fixed | The comments and the help now say it |
| L8 | Open | Left for the owner to decide |
| L9 | Fixed | The pattern is the same in all three scripts. The rescue script now cleans space, tab and return after the tag. It treats a line with a form feed as the user's own, leaves it and shows it |
| N6 | Fixed | By reading. The checked copy is compared again |
| N9 | Leftover folders fixed | By reading. Web pages can still add to the visit counts |

### New, Low

- **A1. The running app may not match after a killed update.** `scripts/install.sh:200`. During a block, the next run puts the old files back and restarts the service. The app from the killed run may still be running, and the restarted service refuses it. If this run then also fails early, the emergency exit does not work from that app until the user quits it and opens it again. Fix: call `stop_app` and `start_app` next to `restart_service`.
- **A2. A small gap before the clean-up is armed.** `scripts/install.sh:196` to `:204`. The service is stopped at line 196, but `undo` is armed only at line 204. If putting files back fails, or the user presses Control-C in between, the service stays off until a restart or a good install. Normally nothing is blocked then. If a block started in the moment between lines 192 and 196, its sites would stay blocked until a restart or the rescue script. Fix: start the service again before `fail` at line 197, and arm a small trap before line 196.
- **A3. An old service program can come back.** `scripts/check-install.sh:40`. If the check is killed outright between lines 84 and 87, `holdfastd.away` stays. A later run installs a new `holdfastd`. If that run ends before line 84, `finish` moves the old program over the new one. Fix: move it back only if `holdfastd` is missing, and delete it otherwise.

### New, Notes

- **B1.** `scripts/install.sh:91`. If another program puts a folder at `/Applications/Holdfast.app` between the check and `ln`, root makes the link inside that folder. With a link to a folder, it is made in the folder the link leads to. The result is one harmless link named `Holdfast.app`. I confirmed how `ln` behaves. `ln -sh` avoids the second case.
- **B2.** If something else is already at `/Applications/Holdfast.app`, the installer makes no link and does not say so. One line of text would help.
- **B3.** `scripts/check-install.sh:42`. `work` is not set at the start. A value from the user's own environment could reach `sudo rm -rf` if the script stops before line 133, and the pattern also allows `..` in it. Put `work=` at the top. Stop if `mktemp` fails too, because `cd` with an empty name stays in the project folder and line 134 would then write there as root.
- **B4.** `scripts/check-install.sh:106`. If the block is not running at that moment, the line reports a pass without trying the uninstaller.
- **B5.** `scripts/install.sh:146` and `:200`. When the old version comes back during a block, nobody checks that it understands the block's record. The record's format has not changed, so this works today. If the format ever changes, run the old program's `--check` first, or the block could end early.

### Not checked

- The installer as a whole, as root or on a scratch tree, and the project's own test suite.
- Whether notifications and opening the app work from its new folder.
- The rewritten `check-install.sh` from start to end.

### Added by the builder afterwards

A1, A2, A3 and B3 were fixed after this check, and B1's safer form of `ln` is used. The installer's own tests pass. These last lines have not been reviewed again. B2, B4 and B5 are left as they are.
