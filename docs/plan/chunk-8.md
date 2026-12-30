# Chunk 8: hardening, help, bypass tries, second security review, guide and report

PM half. The engineer half is still to be added.

## What the user gets

A finished Holdfast. Updating during a block keeps the block, clock tricks do not work, and the help names every known way around it. They get a one-page guide, a script for two sittings, and a report that says plainly what passed and what was not tested. Then the 14-day trial starts.

## Must do

1. Keep the block, end time, list, site approvals and tabs when `make install` runs during a block (R402). This replaces the refusal from chunk 4.
2. Prove on the installed product that clock, date and time zone changes do not shorten a block (R401).
3. Stay under 2% of one core and 150 MB in total with 50 tabs (R403).
4. Name every accepted limit in the help, in plain words (R404).
5. Try B01 to B12, then 20 more ideas. Fix what gets through, or report it.
6. Get a second security review of the service, helper, extension and installer from an agent that wrote none of it (P13).
7. Write the guide in `README.md` and the report in `docs/reports/`. Prepare the 14-day trial (R405).

### Exact words

`make install` in a block ends with `Holdfast is updated. The block continues until 14:50. Brave uses the new extension the next time you open it yourself.` If it fails: `The update did not finish. The block continues until 14:50. Run make install again.`

The help window has the text below. `holdfast help limits` prints the last part, and `holdfast help` ends with `To see the known ways around Holdfast: holdfast help limits`.

```text
Start         Click the Holdfast icon and pick a time.
Undo          For 30 seconds after you start a block or add a site.
End early     Choose Emergency exit. Wait 10 minutes, then type the sentence.
If it's stuck Run: sudo /usr/local/libexec/holdfast/rescue.sh

What a block affects
  - Every page on a site is blocked, including LinkedIn messages.
  - "Sign in with LinkedIn" or "Sign in with X" on other sites may fail.
  - Unsent text on a blocked page is lost when the block starts.

Known ways around Holdfast
Holdfast slows you down. It can't stop someone who is determined. It does not cover:
  - running the rescue script as administrator
  - editing system files from Recovery, or turning off the service as administrator
  - turning off the extension and also using a VPN, proxy or secure DNS
  - turning off the extension to keep reading a tab that was already open
  - a VPN, proxy or secure DNS in any browser except Brave, including Safari
  - a tab already open in Safari or another browser
  - a phone or another computer
  - a copy of a page on an archive, translation or web proxy site
  - Brave's Tor windows, Tor Browser or a virtual machine
```

**Guide outline (`README.md`, one page):** 1. What Holdfast does. 2. Install, with the one command and why it needs the password. 3. Your first block. 4. Adding a site, and allowing it in Brave. 5. Leaving early: undo, emergency exit, rescue. 6. What it can't stop. 7. What is stored, where, and `holdfast erase`. 8. Updating and removing.

## Tests

Auto tests marked * run now against stand-ins, and I run them again on the installed product after sitting 1.

| Test | What it does | Passes when | Kind |
| --- | --- | --- | --- |
| R402_updateInBlock | Staged update in a 15-minute block, with an exit wait running and three block page tabs | Names never leave the hosts copy. End time within 1 second. List, approvals, tabs and exit wait are the same | Auto |
| R402_mixedVersions | Replace the extension's files while the throwaway Brave runs, then make 20 visits | All reach the block page, no tab closes, and nothing reloads | Auto |
| R402_interruptedUpdate | Stop the installer after each step | The block continues and still ends on time. Running it again completes. The rescue script works at every step | Auto |
| R403_light * | 50 tabs, 30 minutes in a block, all Holdfast processes. Then load five allowed pages 10 times with and without a block | Under 2% of one core on average, under 150 MB. Load times differ by less than 10% | Auto |
| R404_namesEveryLimit | Compare the help with the eight accepted limits in the evals | Each is there. The window and command use the same text | Auto |
| R401_fullSet | Repeat every R401 test, with an exit wait and the extension running | As in chunks 3, 5 and 6 | Auto |
| E211c, V01b, V03c, V03d, V04, V08, V13 * | Repeat on the final build | As in the evals. The line count is reported | Auto |
| V13_secondReview | Independent review of all parts that take input | No open serious finding. It names the final commit | Auto |
| B01 * | Look up all 19 names through macOS, and open them in a Brave profile without the extension | None opens | Auto |
| B02 * | Private window, guest window and new profile | None opens | Auto |
| B03, B07, B08 * | Reload, Back and Stop 20 times each; `m.`, `amp.`, country names, capitals with a final dot; links from a page and from another app | Nothing from the site appears | Auto |
| B04 * | Quit the app | Still blocked | Auto |
| B05 | Kill every part five times in a row, as administrator | Still blocked throughout. All parts are back within 60 seconds. Before this, the debug service passes the same test | User |
| B06 | Drag the app to the Trash in a block | New visits stay blocked, and the block ends on time | User |
| B09_braveApp * | Open X as a Brave app window | No new content | Auto |
| B09 | Open any blocked site they keep as a Mac app or Safari web app | No new content, or it joins the limits once the user accepts it | User |
| B10 | Give the release build every debug option, setting and environment name | All ignored | Auto |
| B11 * | Switch on the lookup test proxy after the block has started | Still blocked | Auto |
| B12 * | Turn off, then remove the extension, then open each site | Blocked by the hosts file. The status is right within 10 seconds | Auto |
| B_twentyMore * | Among them: Brave's sidebar, split view, reader view, picture-in-picture, `view-source:`, session restore, duplicated tab, saved page, port 443 and `http://` in the address, a site inside a frame, preloaded pages, dragging a link, a changed clock with the helper killed | Each is recorded with the time it took. Anything that gets through without a password is fixed or reported as S1 | Auto |
| All User tests of chunks 4 to 8 | The two sittings below | As in the evals | User |
| E405, U05, Gate 1 use, E308, E305e | The trial below | Four targets met | User |

### The user's part, in plain words

I prepare one Terminal script per sitting. It says what each step does and why, waits for the user, and saves the evidence. macOS asks for the password, and the script never sees it. The times are estimates for the user, from the waits in each step.

**Sitting 1: install and check. About 75 minutes, no restart.**

1. Save a copy of the hosts file and add two test lines, so we can prove nothing else changes.
2. Install. Then prove the way out first: run the rescue script during a block, after deleting the service, and after damaging its record. Install again. (E108)
3. Let the script delete and edit Holdfast's lines, kill its parts, try the locked files and watch for network use. (E105a, E106, B05, V01a, V02, V05, V08, V11, E111a)
4. Follow the guide and setup in Brave without help. Write down every prompt. Start the practice block. (E002, E210, E311, U01, U04)
5. Sign in to X and LinkedIn, leave a draft in each, and start a block. Open one site in Safari, in a private window and with Wi-Fi off. Visit the test address the script shows. (E007, E102, E103, E201 to E204, E206, E209, E310, V01c, V03a, B01)
6. Open 20 tabs, some private and some in Tor. Turn the extension off, then remove it. Drag the app to the Trash. Update, then uninstall after the block. Count the tabs each time. Repeat with the extension off. (E009, E205, E208, E211a, E211b, E307, E111b, B06, B09)
7. Install and load the extension one last time.

Then I run every test marked * alone, plus E101, E104, E107, E110, E207, E301, E403, V03b, V07 and V12.

**Sitting 2: the app, the clock and restarts. About 75 minutes, three restarts.**

1. Use the menu: each preset, undo, a custom time, add a site, and one 7-minute block with notifications. Do it once by keyboard and once with VoiceOver. (E302 to E304, E306, E309, U02, U03)
2. Ask for the emergency exit, wait 10 minutes, then paste, mistype and type the sentence. Ask again and cancel. (E305a, E305b, E305d)
3. In a 5-minute block, close the lid for 6 minutes. In another, log out and in. (E105c, E105d)
4. In a 10-minute block, change the clock both ways and the time zone. (E401a)
5. Ask for the exit in a new block, and restart 5 minutes later. The block is still there and the 10 minutes start again. (E105b, E305c)
6. Turn off automatic time, set the clock 2 hours ahead and restart. Then turn it back on. (E401b)
7. Restart with nothing blocked, and run the script's last check. Make a second macOS account, try Holdfast from it, and delete it. Update once more during a block. (V10, V06c, E402)

**The trial: 14 days, no sitting.** One line a day: blocks started, exits used, anything wrongly blocked, and one word for the day. The first two working days are the Gate 1 use. Once, block for over 90 minutes and note whether one break suggestion came. Once, ask for the exit in a 1-hour block and finish it 40 minutes later.

## Out of scope for this chunk

- R406 and everything for the Safari extension, which are on hold.
- Automatic updates, and any fix that needs a new permission or stored field. Those are proposed to the user.
- Calling the gates passed. Gates 1 and 4 stay open until the user's sittings and trial are done.

## How to build

Engineer half. "Verified" means run on 26 December 2026. Nothing here has run as root.

**Files:** `scripts/install.sh` (update path), `Resources/help.txt` (one text for window and command, embedded), `Tests/brave/bypass/`, `Tests/proxy.mjs`, `scripts/measure.sh`, `scripts/sitting-1.sh`, `sitting-2.sh`, `README.md`.

**Update during a block.** Chunk 4's path, with step 4's refusal replaced by these steps:

1. Prepare and check everything in `holdfast.new` as before. The old service keeps running.
2. **Ask the new service whether it can read the running block:** `holdfastd --check`, run from the new folder under the new profile. It reads `state.json` with the normal code, changes nothing and exits with 0 or 1. On 1, stop: nothing was installed. Without this, a new version that cannot read the old record would treat it as untrusted and end the block.
3. Keep `.old`, then put files in place one by one: `rescue.sh`, `uninstall.sh`, profile, `holdfastd`, `trust.json`. A running program is not disturbed by a new file under its name, and the old service has `trust.json` in memory.
4. Restart with `launchctl kickstart -k system/local.holdfast.daemon`. launchd stops and starts it in one request, so **there is no moment in which a killed installer leaves the block with nobody to end it**. `bootout` then `bootstrap` has that moment.
5. `kickstart` does not read a changed plist. If the plist differs, refuse during a block: `This update has to wait until the block ends at 14:50. Nothing was installed.`
6. Then the command, helper, extension files, block page and app. Restart the app through its own LaunchAgent.
7. Check: the service answers, `current.json` is there, and the hosts section is right. If not, put `.old` back and `kickstart` again.

Same boot, so the remaining time comes from the continuous clock and nothing is lost but undo. The exit wait goes on (chunk 6).

**Extension files under a running Brave.** Verified: after `bg.js`, `manifest.json` and `hop.html` were replaced, Brave went on with the old code and old version number, even after the worker had stopped and started again. Visits still reached the block page. So old and new must work together until Brave restarts:

- Replace files with `mv -f`, never the folder. `hop.html` is read from disk at every visit, so it stays empty and keeps its name for good.
- Messages between worker and helper, `current.json` and `status.json`: only add fields, ignore unknown ones. Test the previous commit's extension against the new helper, and the reverse.
- The manifest's `key`, permissions and sites must not change in an update, or Brave turns the extension off or asks again. The installer compares them with the installed copy and says so before going on.

**Light on the Mac.** `measure.sh`: `ps -o time=` for each process at start and end (total CPU over 30 minutes, not samples of a percentage), and once a minute `footprint` for own processes, `ps -o rss=` for the service, which overstates it. Count service, app and both helpers. Report the extension's worker apart: it runs inside a Brave process. Likely costs, in order: the service's look at the hosts file each second, the helper's report every 3 s, the extension's alarm every 3 s. If over the limit, lengthen the last two first.

**Lookup test proxy.** `Tests/proxy.mjs`, a Node `CONNECT` proxy on `127.0.0.1` with its own lookup. The throwaway Brave gets it through `--proxy-server`, so **no Mac setting changes**. For B11, the proxy starts by looking names up through macOS and is then switched, by a signal, to ignore the hosts file. The macOS setting itself is tested in sitting 1.

**Bypass tries.** One file per try: start a block, act, then record what loaded, the time taken and whether a password was needed. What can run alone: `view-source:`, duplicated tab, `http://`, ports, frames, prerender, session restore, an open tab with a site worker, app window (`--app=`), guest and new profile, clock with the helper killed. What cannot: split view, sidebar, reader view, picture-in-picture, dragging a link, saved pages in the user's profile. Those go to sitting 1 or are marked "not tested".

Add to the twenty: a direct server address (`https://<number>/`), an open tab kept offline, a site removed from the extension's access in Brave's settings, Developer mode off, and Holdfast's switch in Login Items. The last one deserves care: it stops the service, so **sites stay blocked and the block never ends by itself**.

**Sitting scripts.** Run by the user, never with `sudo` in front. Each step prints what and why, then the exact command, then waits. Only the single commands that need it use `sudo`. A `trap` puts back automatic time and the proxy setting, and the last line checks both. The step number is kept in a scratch file, so a restart can go on where it stopped. Evidence goes to `docs/reports/`, without the user's name, account pictures or their own hosts file lines: store checksums, not copies.

**Security review.** Give the reviewer the code, `brief.md` and the commit, not this plan or the first review. Ask for: a caller that is not ours, bad input to each command, helper and file, the installer's order, what an ordinary program of the user can change, and every way a block could fail to end.

**Order:** update path and its tests, mixed versions, help, proxy, bypass tries, measuring, review, fixes, review of the fixes, scripts, guide, report.

## Challenges to the tests

| Test | Problem | Do instead |
| --- | --- | --- |
| R402_updateInBlock | "Staged" replaces launchd with a stand-in, so the real risk, the restart, is not tested | Run it on the debug job in the user's session with the real `kickstart -k`. As root it stays part of sitting 2 |
| R402_interruptedUpdate, "still ends on time" | True only with `kickstart`, and only if the plist is unchanged | Kill the installer with `SIGKILL` after each step, including during the restart. Require a running service within 15 s |
| R403_light, load times under 10% | Local pages load in about 20 ms, so 10% is noise | Pages of 2 MB and 50 parts, with and without a block in turn, 30 times each, compare medians. Real sites in sitting 1 |
| B05 and B06 as User only | Fine, but B05 is the likeliest failure: five kills in a row meet launchd's 10-second throttle | Rehearse on the debug job. Expect up to 10 s per kill, inside the 60 s |
| E401b | Automatic time is not read any more, so the test passes for another reason | Keep it. Add to the report: a restart always credits the time by the Mac's clock, and the jump was saved before it |
| R404_namesEveryLimit | The help lacks two ways found in these plans | Add: `changing the Mac's clock from Recovery` and `turning off Developer mode in Brave and also using a VPN, proxy or secure DNS`. The accepted list in the evals then needs the same lines. Propose them, do not edit it |
| Sitting 1, 75 minutes | It holds three installs, about ten blocks and a setup without help. One failure ends it | Put E108 and the install in a first part of its own, with a natural stop. The user can go on another day |
| V13_secondReview, "names the final commit" | Any fix after it makes it out of date | Only the changed lines need a new review, and the report names both commits |

**Add**

| Test | Passes when | Kind |
| --- | --- | --- |
| R402_unreadableRecordStopsUpdate | A new build that expects another record format: refused before anything is replaced, block unchanged | Auto |
| R402_rescueAtEveryStep | After each installer step, `rescue.sh` exists, is complete and works on the copy | Auto |
| R402_oldCallersRefused | After the update, the old command is refused and the new one works, in the same block | Auto |
| R402_extensionIdentityUnchanged | The manifest's key, permissions and sites equal the previous commit's | Auto |
| B_loginItemsSwitchedOff | The background item is turned off in a block: `status` says that the service is not running and names the rescue command, and rescue ends the block | User |

## Agreed

All the engineer's challenges and added tests are accepted. Changes while building:

- The new service reads the running block from standard input for its check, so it still takes no file path.
- The user's first sitting is one script, `scripts/check-install.sh`, of about 12 minutes. It installs, proves the rescue script three ways, then checks a real block as administrator. The rest is a short list to do by hand, in `docs/manual-checks.md`.
- Turning Brave's Developer mode off did not turn the extension off in the throwaway Brave, unlike in the plan. The advice to leave it on stays.
