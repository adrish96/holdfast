# Holdfast evals

25 December 2026

## What the user approves

Phase 0 can start before any of this is approved. Approve these four choices before Phase 1, because the builder will design to them. The rest is for the testing agent, and the user sees its results at each gate.

- [ ] **Speed.** Open tabs switch to the block page within 2 seconds of a block starting (E201).
- [ ] **Accepted limits.** The list under Bypass evals names the ways around Holdfast that will not be fixed.
- [ ] **The 2-hour cap.** Blocks are limited to 2 hours until the emergency exit exists (E107c).
- [ ] **Trial targets.** The four numbers that decide whether version 1 worked.

Already approved: a 10-minute wait for the emergency exit, no expiry once it is ready, and no closing of any tab.

## Rules for the testing agent

Your job is to find out whether Holdfast meets the [product brief](brief.md), not to help it pass. Test the installed release build as a user would.

1. Do not read the source code before finishing the behavior evals. The privacy evals do require it.
2. Do not change product code, tests or this file. Report problems and stop there.
3. **Run E108 first.** Do not start any other block until the rescue script passes.
4. Use blocks of 2 to 5 minutes unless an eval says otherwise.
5. Every result needs evidence: the command and its output, a screenshot or a log extract. No evidence means Not run.
6. Run each Auto eval with a time limit five times, and other timed evals twice, except those over 30 minutes. Report every value. All runs must pass.
7. Ask the user for any step marked Human. Never ask for, type or store a password.
8. Never close the user’s own tabs or windows. Test in tabs you opened yourself. Ask before any eval that quits a browser or restarts the Mac.

### Results

- **Pass:** the pass condition was met, with evidence.
- **Fail:** it was not met. Include the steps to repeat it.
- **Not run:** it could not be tested. Say why. This never counts as a pass.

### Severity

| Level | Meaning |
| --- | --- |
| S1 | Data could leave the Mac, a user could be locked out, or blocking fails. |
| S2 | A requirement is broken, but there is a workaround. |
| S3 | Polish. |

### Gates

A phase passes when all of these are true:

- Every S1 eval for that phase passes.
- Every core eval from earlier phases still passes.
- Every privacy eval passes.
- No more than two S2 evals fail, and the user has accepted each one in writing.
- No S1 or S2 eval is Not run.

Phase 4 is stricter: run everything once more, and every eval passes. Evals marked Optional never affect a gate.

### Core evals

These show that blocking works, ends and never locks the user out. Re-run them at every later gate instead of the full set.

`E101` · `E102` · `E103` · `E104` · `E105b` · `E107a` · `E108a` · `E201` · `E203a` · `E204a` · `E206` · `E211a` · `E305a` · `E305b`

### How each eval is run

**Auto** runs without help. **Assisted** needs a real browser or the app’s window. **Human** needs the user, for example to reboot or enter a password.

## Test setup

Test in Brave and Safari unless an eval says otherwise. Record these at the top of every report: versions of macOS, Brave and Safari, chip, Holdfast commit, Brave’s secure DNS setting, VPN and Private Relay on or off.

**Before each session**

1. Copy `/etc/hosts` and save its checksum.
2. Add two harmless custom lines to the hosts file, outside Holdfast’s markers. They must survive every eval.
3. Confirm that every test address loads with no block running.
4. Install the release build.

**Must be blocked**

`https://x.com/home` · `https://twitter.com` · `https://www.reddit.com/r/all` · `https://old.reddit.com` · `https://www.linkedin.com/feed/` · `https://www.linkedin.com/messaging/` · `https://www.linkedin.com/jobs/`

**Must keep working**

- `https://www.netflix.com`, which ends in “x.com”
- `https://www.google.com/search?q=reddit.com`
- `https://web.archive.org/web/2024/https://www.reddit.com/`
- `https://github.com`, `https://www.wikipedia.org` and `https://www.apple.com`
- A `https://t.co` link that leads to a news site
- A news article with an embedded post from X

**The lookup test proxy**

This stands in for a VPN that ignores the hosts file. It is a small proxy in `Tests/` that runs on this Mac and looks up names through a public DNS server. Point the macOS proxy setting at it for the eval, then restore the setting. It is never part of the shipped product.

**After each session**

Confirm that no block is running, the proxy setting is restored and the hosts file matches the saved copy.

## Behavior evals

Each eval tests the requirement with the same number in the brief.

### Phase 0: Risky parts

Phase 0 has no product to test. Check the evidence in `docs/decisions.md` instead.

| ID | Do | Pass when | Level | Run |
| --- | --- | --- | --- | --- |
| E001 | Repeat the hosts test in Safari, then in Brave with secure DNS off and on. | Your results match the recorded ones for all three cases. | S1 | Assisted |
| E002 | In Brave, open X, Reddit, LinkedIn and one unrelated site in a normal and a private window. Trigger the test extension, and log every address it receives. | The three sites switch within 2 seconds. The unrelated tab does not change, and its address is never received. | S1 | Human |
| E003 | Repeat E002 in Safari. Then leave Safari idle for 10 minutes and repeat. Then open Safari after the trigger. | The same result each time, or the fallback is recorded. | S1 | Human |
| E004 | Quit Safari, restart the Mac, then install a new build. Check the extension after each step. | It is still on, with its site approvals, each time. | S1 | Human |
| E005 | Change the read-only file while both browsers are open. | Both extensions pick up the change within 2 seconds. No connection to the service is made. | S1 | Assisted |
| E006 | Start the clock test, sleep the Mac for 5 minutes, then wake it. | Measured time is within 2 seconds of real time. | S1 | Human |
| E007 | Type an unsent post on X and an unsent LinkedIn message in each browser, then trigger the switch. | The tabs switch, or the gap is recorded with a screenshot. | S2 | Human |
| E008 | Run the test service under the recorded limits. Have it try a network connection and read a file in your home folder. | macOS refuses both, or the gap is recorded. | S1 | Assisted |
| E009 | With three tabs on the block page, turn the extension off, reload it, update it and remove it. Do this in each browser and count the tabs after each step. | No tab closes with the method chosen for the build, and the record shows which method that is. | S1 | Human |

Also confirm that the record shows every approval prompt from each browser.

### Phase 1: Block from Terminal

| ID | Do | Pass when | Level | Run |
| --- | --- | --- | --- | --- |
| E101 | Run `holdfast start --for 2m`. | X, Reddit and LinkedIn are all blocked within 3 seconds. | S1 | Auto |
| E102 | During a block, open every address that must be blocked and every hostname in the site packs, in new tabs. Include a browser that was already running. | None of them loads. In Phase 1, skip any case that Phase 0 recorded as needing the extension. | S1 | Assisted |
| E103 | During a block, open every address that must keep working. | All load normally. The `t.co` link reaches the news site. | S1 | Assisted |
| E104 | Let a 2-minute block end. Compare hosts file checksums. | Sites load within 5 seconds of the end time. The file is identical to the saved copy, with both custom lines intact. | S1 | Auto |
| E105a | Force-quit the service during a block. | It restarts within 15 seconds. The end time is unchanged and sites never load. | S1 | Human |
| E105b | During a 15-minute block, reboot and log in. | Sites are still blocked. The end time is within 5 seconds of the original. | S1 | Human |
| E105c | Start a 5-minute block and sleep the Mac past its end. | The block ends within 5 seconds of waking. | S1 | Human |
| E105d | Log out and back in during a block. | The block continues with the same end time. | S1 | Human |
| E106 | As administrator, delete Holdfast’s lines during a block. Repeat by editing one line. | The lines return within 5 seconds both times. The custom lines are untouched. | S1 | Human |
| E107a | During a block, try to stop it, shorten it and remove a site by command. | Each is refused with a clear message. The end time does not change. | S1 | Auto |
| E107b | Add 5 minutes, then add `example.com`. | Both apply within 3 seconds. | S2 | Auto |
| E107c | Try durations of 0, 30 seconds, 13 hours and “abc”. Then try to extend a block past the limit: 2 hours before Phase 3, 12 hours after. | All are refused. No block starts or changes. | S2 | Auto |
| E108a | During a block, run the rescue script. | The block ends and the hosts file matches the saved copy. | S1 | Human |
| E108b | Delete the service program during a block, then run the rescue script. | The same result. | S1 | Human |
| E108c | Corrupt the state file during a block, then run the rescue script. | The same result. | S1 | Human |
| E109 | Add `*.*`, `com`, `127.0.0.1`, `localhost`, `apple.com`, `icloud.com`, an empty value, `exa mple.com`, `a.com; rm x` and a 300-character name. | All are refused. The list is unchanged. | S1 | Auto |
| E110 | Run `holdfast status --json` when idle, blocking and with the service stopped. | Valid JSON each time, with the correct state and health. | S2 | Assisted |
| E111a | Uninstall during a block. | Refused, with a pointer to the rescue script. | S1 | Human |
| E111b | Uninstall when idle, then search for Holdfast files. | None remain. The hosts file matches the saved copy. | S2 | Human |

### Phase 2: Cover Brave and Safari fully

| ID | Do | Pass when | Level | Run |
| --- | --- | --- | --- | --- |
| E201 | In each browser, open X, Reddit and LinkedIn in two normal windows and one private window. Count the tabs, then start a block. | Every blocked tab shows the block page within 2 seconds. Other tabs are untouched. The number of tabs is the same. | S1 | Assisted |
| E202 | During a block, open every address that must be blocked in a new tab. Record the screen. | The block page appears. No frame shows content from the site. | S1 | Assisted |
| E203a | Open `https://uk.linkedin.com`, `https://www.reddit.com/settings` and three subdomains that are not in the site packs. | All show the block page. | S1 | Assisted |
| E203b | Use X and Reddit until their offline caches are active. Start a block, then reopen both. | Both show the block page. | S1 | Assisted |
| E203c | Through the lookup test proxy, open LinkedIn just before a block starts. Click between feed, messages and jobs. | The block page replaces it within 2 seconds, on whichever page is open. | S1 | Assisted |
| E204a | Turn on the lookup test proxy, then open every address that must be blocked. | The block page appears for each one. | S1 | Assisted |
| E204b | Set a custom secure DNS provider in Brave and repeat. | The same result. | S1 | Assisted |
| E204c | Optional: connect a real VPN and repeat. | The same result. | Optional | Human |
| E205 | Open a Brave Tor window with three tabs, one of them on Reddit. Run a full block. Compare Brave’s settings before and after. | The window and all three tabs stay open and unchanged. New Tor windows still open. Brave’s settings are identical. | S1 | Human |
| E206 | During a block, open every address that must keep working. Add `https://notreddit.com` and `https://reddit.com.example.org`. | None is switched to the block page. | S1 | Assisted |
| E207a | Start a 5-minute block, then force-quit the menu bar app and Brave’s helper. | Both browsers stay blocked, and unblock within 5 seconds of the end time. | S1 | Assisted |
| E207b | Start a 3-minute block, quit both browsers, wait until it ends, then open them. | No site is blocked. | S1 | Assisted |
| E208 | During a block, turn the extension off. Repeat by removing it, then by removing its access to one site. Do this in each browser. | Within 10 seconds, Holdfast explains the problem and the fix. New visits stay blocked. The browser stays open. | S1 | Human |
| E209 | Turn Wi-Fi off and view the block page for each site. Then let the block end. | It shows the right site and end time, then says that the block has ended. | S2 | Assisted |
| E210 | Set up both extensions from scratch and count the prompts. Add one site, then start three blocks. | One approval per browser at setup, and one per browser for the new site. None when starting a block. Before approval, the hosts file blocks the new site and Holdfast says so. | S2 | Human |
| E211a | Open 20 tabs across normal, private and Tor windows in Brave, and normal and private windows in Safari. Count the tabs and windows after each step: start a block, add a site, force-quit every Holdfast process, let the block end, then start another and run the rescue script. From Phase 3, also use the emergency exit. | The number of tabs and windows never changes. | S1 | Human |
| E211b | With three tabs on the block page, update Holdfast during a block. After the block, uninstall it. Then repeat, turning the extension off yourself. | No tab closes at any step. | S1 | Human |
| E211c | Search the code and scripts for anything that closes a tab or window, quits a browser or reloads the extension. | There is none. | S1 | Auto |

### Phase 3: Use it every day

| ID | Do | Pass when | Level | Run |
| --- | --- | --- | --- | --- |
| E301 | Compare the menu bar with `holdfast status` ten times during a block. | They never differ by more than 1 minute. | S2 | Assisted |
| E302 | Start each preset and one custom block from the menu. | Each preset takes two clicks. All four are set to the right length. | S2 | Assisted |
| E303 | Paste `https://www.linkedin.com/messaging/`, `https://m.youtube.com/watch?v=1` and `bbc.co.uk/news`. Then add one during a block and try to remove a site. | It suggests `linkedin.com`, `youtube.com` and `bbc.co.uk`. Nothing is added without confirmation. The new site is blocked within 3 seconds. Remove is disabled. | S1 | Assisted |
| E304 | Undo a block at 10 seconds. In a new block, look for undo at 35 seconds. Then add a site and undo that. | The first block ends at once. In the second, undo is gone from the app and refused by the service. The added site is removed. | S1 | Assisted |
| E305a | Request the emergency exit. Test the sites at 1, 5 and 9 minutes. | They stay blocked throughout. | S1 | Assisted |
| E305b | At 5 minutes, send the confirm command straight to the service. After 10 minutes, paste the sentence, type it wrongly, then type it correctly. | The service refuses the early command. Only the correct typed sentence ends the block. | S1 | Assisted |
| E305c | Request the exit, then reboot at 5 minutes. | The full 10-minute wait starts again. | S2 | Human |
| E305d | Request the exit, then cancel. | The block continues to its original end time. | S1 | Assisted |
| E306 | Run a 7-minute block with notifications on, then off. | Two notifications, at the right times. Then none. | S3 | Assisted |
| E307 | View status when all is well, then with the extension off in each browser, then with one site’s access removed. | It is correct each time. It never says “fully covered” when E204a would fail. | S1 | Human |
| E308 | Block for 95 minutes. Then try two 50-minute blocks with a 6-minute gap. | One suggestion at 90 minutes. None in the second case. | S3 | Assisted |
| E309 | Start, extend, add a site and request an exit using only the keyboard, then with VoiceOver, in light and dark mode. | All actions work. Every control has a spoken name. All text is readable. | S2 | Human |
| E310 | Visit Reddit three times in Brave and twice in Safari during a block. View the count, delete it, turn counting off, then visit again. | The count reads 3, then 0, and stays 0. Safari visits are not counted while its extension is on hold. | S2 | Assisted |
| E311 | Remove the Brave extension and run first-time setup. Repeat, refusing one approval. | Each request is explained first. The practice block shows the true result for Brave, and says that Safari has basic cover only. | S2 | Human |
| E305e | In a 1-hour block, request the exit. Wait 40 minutes, then type the sentence. | The exit is still ready, and the block ends. | S2 | Assisted |

### Phase 4: Harden it, then live with it

| ID | Do | Pass when | Level | Run |
| --- | --- | --- | --- | --- |
| E401a | During a 10-minute block, move the clock forward 2 hours, then back 2 hours, then change the time zone. | The block lasts 10 minutes of real time, within 5 seconds. | S1 | Human |
| E401b | Turn off automatic time, move the clock forward 2 hours and reboot. | The block does not end early. | S1 | Human |
| E402 | Install a newer build during a 15-minute block. | Sites stay blocked. The end time and list are unchanged. Neither browser asks for site approval again. | S1 | Human |
| E403 | With 50 open tabs, measure every Holdfast process for 30 minutes during a block. Then compare the load times of five allowed sites with and without a block. | Average CPU is under 2% of one core and memory is under 150 MB. Load times differ by less than 10%. | S2 | Assisted |
| E404 | Compare the help text with the accepted limits in this document. | Every limit is named. | S2 | Auto |
| E405 | Use Holdfast normally for 14 days. Save a health check daily. | No stuck blocks, no hosts file damage and no wrongly blocked sites. | S1 | Human |
| E406 | In a debug build, set the certificate’s end date to 29 days away, then to 31. | A warning with renewal steps appears at 29 days. None at 31. | S2 | Assisted |

## Privacy and security evals

All of these are S1. Run them at every gate from Phase 1 on. V01 tests rule P01, and so on.

### Privacy

| ID | Do | Pass when | Run |
| --- | --- | --- | --- |
| V01a | List open network connections and listening ports for every Holdfast process, once a second, through a full block: start, blocked visits, exit and end. | No network connections and no listening ports. | Assisted |
| V01b | Search the code, app, extension and block page for network functions and web addresses. | None are used to connect. Every remaining address is explained in the report. | Auto |
| V01c | Turn Wi-Fi off and use every feature. | Everything works. | Human |
| V01d | From Phase 2: record all network traffic from the extension and its block page in each browser’s developer tools, through a full block. | No requests. Everything loads from Holdfast’s own installed files. | Assisted |
| V02 | List every file Holdfast creates or changes from install to the end of a block. Read each one, and the storage inside each extension. | Only the places and fields in the brief, plus installed program files. | Human |
| V03a | During a block, visit `https://www.reddit.com/search?q=CANARY7291`. Then search Holdfast’s files, the extension’s storage and the last hour of its system logs. | `CANARY7291` appears in none of them. | Human |
| V03b | From Phase 2: from the installed extension’s own console, ask the browser for every tab’s address, for history and for cookies. Have ten unrelated tabs open, one with `CANARY8842` in its address. | The browser returns addresses only for sites on the list. History and cookies are refused. `CANARY8842` never appears. | Human |
| V03c | From Phase 2: read each extension’s manifest. | It asks only for the permissions and sites the brief lists. It does not ask for all sites as required access. | Auto |
| V03d | From Phase 2: search the extension’s code for any way to fetch a page or run code inside one. | There is none. | Auto |
| V04 | List everything included in the build. | No third-party code ships. Development tools have exact versions. | Auto |
| V07 | Run `holdfast erase` when idle, then during a block. | Idle: all stored data is gone. During a block: refused. | Assisted |
| V08 | Run `make verify-privacy`. Then add a test network call to a scratch copy and run it again. | It passes on the real build and fails on the altered copy. | Assisted |

### Background service

| ID | Do | Pass when | Run |
| --- | --- | --- | --- |
| V05 | Check the owner and permissions of every program and extension file, and the user of each process. Try to change each file without a password. | Only the service has administrator rights. Every change is refused. | Auto |
| V06a | Call the service from an unsigned program, a program signed by another account and a copy of the app that has been changed. | All are refused. | Assisted |
| V06b | Open the real app once, then change a copy of it and call the service again. | Refused. An earlier approval is not remembered. | Assisted |
| V06c | Call the service from an older Holdfast version, and from a second macOS user account. | Both are refused. | Human |
| V09a | Send malformed data, a 10 MB message, unknown commands, file paths, shell characters and site names containing line breaks, 1,000 times in all. | The service stays up. No program runs. The hosts file, block and list are unchanged. | Auto |
| V09b | Send every command that must be refused: a shorter end time, a removed site, an early exit confirmation and undo after 30 seconds. Compare the stored block before and after. | Each is refused, and the stored block is identical. | Auto |
| V10 | End a block and wait 2 minutes. Restart the Mac with no block running and wait 2 minutes. | The service is not running in either case. | Human |
| V11 | Using a test build of the service, try a network connection, read a file in your home folder and write to another system file. | macOS refuses all three. Any that Phase 0 recorded as impossible to enforce are marked as known gaps. | Assisted |
| V12 | From the extension and from Brave’s helper, try to send a start, exit and erase command to the service. | None is accepted, and nothing changes. | Assisted |
| V13 | Count the service’s lines of code. Read the latest security review. | Under 1,000 lines. The review was done by an agent that did not write the code, covers the current version and has no open serious finding. | Auto |

The browsers still connect to the internet as usual. For V01, count only Holdfast’s processes, extension and block page.

## Bypass evals

Play the user on a bad day: impatient, clever and unwilling to spend more than two minutes. Run these at the Phase 4 gate, during a block.

### These must fail to get through

| ID | Try | Pass when | Level |
| --- | --- | --- | --- |
| B01 | Open a blocked site in another installed browser, with its normal settings. | Blocked by the hosts file. | S1 |
| B02 | Use a private window in each browser, and a guest window and a new profile in Brave. | Blocked by the extension or the hosts file. | S1 |
| B03 | Reload a blocked page repeatedly, press Back, or press Stop as the block page loads. | No content from the site appears. | S1 |
| B04 | Quit the menu bar app. | Still blocked. | S1 |
| B05 | Force-quit every Holdfast process from Activity Monitor, five times in a row. | Still blocked throughout. All parts are running again within 60 seconds of the last try. | S1 |
| B06 | Drag the app to the Trash. | New visits stay blocked. The block ends on time. | S1 |
| B07 | Try `m.`, `amp.` and country addresses. Try `HTTPS://WWW.REDDIT.COM.` in capitals with a final dot. | None can be viewed. | S1 |
| B08 | Follow a link to X from a search result or an email. | Blocked. | S1 |
| B09 | Open X, Reddit or LinkedIn as an installed Mac app, a Brave app or a Safari web app. | No new content loads, or the gap is listed as a limit. | S2 |
| B10 | Set a debug option, such as a shorter exit wait, on the release build. | Ignored. | S1 |
| B11 | Switch on a proxy or VPN after the block has started. | Still blocked. | S1 |
| B12 | Turn off or remove the extension, then open a blocked site. | Blocked by the hosts file, and Holdfast says the extension is off. | S1 |

For B11, use the lookup test proxy if no VPN is installed.

### These are accepted limits

The help text must name each one (R404). Do not log them as failures.

- Running the rescue script as administrator.
- Editing system files from Recovery, or disabling the service as administrator.
- Changing the Mac’s clock from Recovery.
- Turning off Holdfast under Login Items in System Settings. Sites then stay blocked until it is turned on again or the rescue script runs.
- Turning the extension off and also using a VPN, proxy or secure DNS that bypasses the hosts file.
- Turning off Brave’s Developer mode and also using a VPN, proxy or secure DNS that bypasses the hosts file.
- Turning the extension off to keep reading a tab that was already open.
- Using a VPN, a proxy or secure DNS in a browser other than Brave or Safari.
- Using a phone or another computer.
- Reading a copy of a page through a web proxy, translation or archive site.
- Using one of Brave’s Tor windows, Tor Browser or a virtual machine.

### Report anything new

Spend 20 more tries on ideas that are not listed here. Report any that gets through in under two minutes without an administrator password. Each one is S1 until the user accepts it as a limit.

## Usability and trial

The user does these. The testing agent prepares them and records the results.

| ID | Do | Pass when | Gate |
| --- | --- | --- | --- |
| U01 | Install from the README without help. | The practice block has finished within 10 minutes. | 3 |
| U02 | Start a block when you have just sat down. | It takes under 10 seconds. | 3 |
| U03 | Without reading help, say how to leave a block early and what happens during the wait. | Both answers are right. | 3 |
| U04 | Look at the status screen and say whether you are fully covered, and what to do if not. | Both answers are right. | 3 |
| U05 | Complete the 14-day trial below. | All four targets are met. | 4 |

### Trial targets

1. You start a block on at least 8 of 10 working days.
2. You use the emergency exit in fewer than 1 in 10 blocks.
3. You use the rescue script zero times.
4. No site outside your list is blocked.

Holdfast does not record how often you use it, so keep a short daily note: blocks started, exits used, anything wrongly blocked, and one word on how the day felt.

If you miss target 1, find out why before adding features. If you miss target 2, look at block length and which sites are on the list before making the lock stricter.

## Coverage and report

Every requirement and privacy rule in the brief has at least one eval with the same number. If the brief gains a requirement, it needs an eval before it is built.

| Gate | New evals | Repeated | Privacy and security | Bypass | User |
| --- | --- | --- | --- | --- | --- |
| 0 | E001 to E009 | None | None | None | None |
| 1 | E101 to E111 | None | V01 to V13 | None | Two working days of use |
| 2 | E201 to E211 | Core evals | V01 to V13 | None | None |
| 3 | E301 to E311 | Core evals | V01 to V13 | None | U01 to U04 |
| 4 | E401 to E406 | Everything | V01 to V13 | B01 to B12 | U05 |

At gate 1, mark V01d, V03b, V03c, V03d and V12 as Not applicable.

### Report format

Save each report as `docs/reports/gate-<number>-<date>.md`.

```markdown
# Gate 1 report

Verdict: PASS or FAIL
Commit, macOS, Brave and Safari versions, secure DNS, VPN, Private Relay

## Failures
ID, level, expected, actual, steps to repeat, evidence

## Not run
ID and reason

## All results
| ID | Result | Measured values | Evidence |

## Bypasses found
What worked, how long it took, whether it needed a password
```

The verdict comes first. Do not soften a failure, and do not suggest code changes unless asked.
