# Chunk 7: setup, status, notifications, counts and break suggestion

PM half. The engineer half is still to be added.

## What the user gets

A guided first run that explains each step before Brave or macOS asks for anything, then a 2-minute practice block that shows the true result. A status window that says whether they are fully covered and what to fix. Two quiet notifications per block, one break suggestion after 90 minutes, and a private daily count of blocked visits that they can delete or turn off.

## Must do

1. Guide setup step by step, with a reason for each. Any step can be skipped, and the result is shown as it really is (R311).
2. Show Brave as "fully covered" or "needs attention", with reason and fix. List other installed browsers as "basic cover only" (R307). Say "fully covered" only when the extension is on, every site on the list is allowed, file access is on, and the last report is under 10 seconds old.
3. Notify at five minutes left and at the end, unless turned off (R306). If time is added, notify again at the new five minutes. A block of five minutes or less gives only the end notice. Ending by undo, exit or rescue gives none.
4. Suggest a break once after 90 minutes of blocking with no gap of 5 minutes or more (R308). A sleep of 5 minutes or more counts as a gap. Nothing new is stored, so after the app restarts the suggestion may come late, never early.
5. Count blocked visits per site per day in Brave, keep them 30 days, and let the user view, delete or turn them off (R310). A new visit counts as 1. Tabs switched at the start and reloads of the block page do not count. Only the site's name is stored, never the page (P03).
6. Store only the two on/off settings: notifications and counts (P02). `holdfast erase` deletes them, the counts and the status.

### Exact words

Setup is one window. Every step has `Back` and `Skip this step`. The app offers it by itself only while Brave has never reported in: it opens after the install, and later shows as `Finish setup…` at the top of the menu.

| Step | Text | Button |
| --- | --- | --- |
| 1 | `Holdfast blocks distracting sites for a time you set. Setup takes about five minutes. Nothing you do here leaves this Mac.` | `Start` |
| 2 | `Add Holdfast to Brave. This lets it switch open tabs to a block page.` `1. In Brave, go to brave://extensions.` `2. Turn on Developer mode, at the top right. Brave needs this for any extension that is not from its store.` `3. Click Load unpacked, press Command-Shift-G, paste the folder and press Return twice.` | `Copy brave://extensions`, `Copy the folder` |
| 2, before the prompt | `Brave may ask if Holdfast can access X, Reddit and LinkedIn. This lets it block them. It cannot see any other site.` | None |
| 2, found | `Brave is connected.` | `Next` |
| 3 | `Cover private windows too. In brave://extensions, open Holdfast's details and turn on "Allow in Private". Check that "Allow access to file URLs" is on: Holdfast's block page is a file on this Mac.` | `Next` |
| 4, only if the list has other sites | `Allow the sites you added. Click the Holdfast button in Brave, type example.com and click Allow.` | `Next` |
| 5 | `Holdfast can tell you when five minutes are left, when a block ends, and when it may be time for a break. macOS will ask if that is all right.` | `Turn on notifications`, `No thanks` |
| 6 | `Try it. This blocks X, Reddit and LinkedIn for 2 minutes. Open one of them in Brave and in Safari to see what happens.` | `Start the practice block` |
| 6, running | `Blocking until 14:50.` then the status rows, updated as they change | None |
| 6, a block is already running | `A block is already running until 14:50, so there is no need for a practice one.` | `Next` |
| 7, all well | `You are set. To start a block, click the Holdfast icon in the menu bar and pick a time.` | `Done` |
| 7, something skipped | `Holdfast works, but Brave is not fully covered yet.` then the status rows. `You can come back to this: choose Status, then Open setup.` | `Done` |

| Status row | Text |
| --- | --- |
| Brave rows | The words of `holdfast status` in chunk 5 |
| Safari, and each other installed browser | `Safari: basic cover only. New visits are blocked. Open tabs may keep working, and a VPN can get around it.` |
| Always, last | `Brave's Tor windows are not covered.` |
| Service trouble | The words of `holdfast status` in chunk 4 |
| Buttons | `Open setup`, `Blocked visits…`, and the switches `Notifications` and `Count blocked visits` |

| Notification | Title | Text |
| --- | --- | --- |
| Five minutes left | `5 minutes left` | `Blocking ends at 14:50.` |
| End | `The block has ended` | `X, Reddit and LinkedIn are open again.` |
| Break | `Time for a break?` | `You have been blocking for 90 minutes. Good time for a short break.` |
| Turned off in macOS (in the status window) | | `macOS is not letting Holdfast show notifications. To change that, open System Settings, then Notifications, then Holdfast.` |

| Blocked visits window | Text |
| --- | --- |
| Filled | A table with `Day`, `Site`, `Visits`, newest first. Below: `Brave only. Kept on this Mac for 30 days. Holdfast counts the site, not the page.` |
| Empty | `No blocked visits counted.` |
| Off | `Counting is off. Older counts stay until you delete them.` |
| Delete | Button `Delete all counts…` then `Delete all counts? This can't be undone.` `Delete`, `Cancel` |

## Tests

| Test | What it does | Passes when | Kind |
| --- | --- | --- | --- |
| R306_twoNotices | Run a 7-minute block on the fake clock, with notifications on, then off | At 5 minutes left and at the end, once each. Then none | Auto |
| R306_edgeCases | Blocks of 5 min, 5 min 1 s and 1 min. Add 15 minutes at 4 minutes left. Undo, exit and rescue | End only; both; end only. A second five-minute notice at the new time. None for the last three | Auto |
| R306_afterSleepOrRestart | Sleep past the end. Restart the app at 3 minutes left | One end notice on waking, no late five-minute notice. The restart causes none | Auto |
| R307_everyState | Feed the status window each combination of: extension on, off, never seen; 0, 1 or all sites allowed; private on, off; report 5, 11 and 600 seconds old; Brave open, closed | Right words each time. "Fully covered" appears only when all four conditions in Must do 2 hold | Auto |
| R307_agreesWithReality | With the throwaway Brave, break one thing at a time, then try the E204a visits | It never says "fully covered" when a visit gets through, and changes within 10 seconds | Auto |
| R307_damagedStatusFile | Empty, cut short, random bytes, a date in the future, or missing | "Needs attention" or "not open". No crash | Auto |
| R307_otherBrowsers | Give the app a list with Safari, Chrome and Brave | Safari and Chrome have basic rows. Brave has its own. No browser is opened | Auto |
| R308_onceAt90 | Fake clock: 95 minutes; 50 + 6-minute gap + 50; 50 + 4-minute gap + 50; 4 hours; 60, then 10 minutes of sleep, then 60 | One at 90; none; one after 90 minutes of blocking; one only; none | Auto |
| R308_neverBlocks | Let the suggestion appear, then dismiss it | Block, list and end time are unchanged | Auto |
| R308_restartIsNeverEarly | Restart the app at 60 minutes in a 3-hour block | The suggestion comes 90 minutes after the restart | Auto |
| R310_countsVisits | Visit Reddit three times and X once, by address, link and private window. Reload the block page twice. Start a block with four tabs open | Reddit 3, X 1 | Auto |
| R310_viewDeleteOff | View, delete, turn off, visit again, turn on, visit again | Counts read 3, 0, 0, then 1. This covers the Brave part of E310 | Auto |
| R310_thirtyDays | Fill in 31 days, then open the app | The oldest day is gone. This also happens if Brave is never opened | Auto |
| R310_twoWriters | Send 500 visits each from the normal and private helpers at once, and delete midway | No visit after the delete is lost, and the file is always valid | Auto |
| R310_onlySiteAndDay | Visit `reddit.com/search?q=CANARY7291` and `old.reddit.com` | One row, `reddit.com`, 2. No canary, page or time of day | Auto |
| R310_helperRefusesBadCounts | Send a site that is not in the block, a negative number, and a visit with no block running | Nothing is written | Auto |
| R311_everyStep | Walk through setup with the stand-in Brave, then again skipping each step in turn | Exact words. Each macOS or Brave request comes only after its explanation. The last page matches the status window | Auto |
| R311_folderIsRight | Compare the copied folder with the installed one, and load it in the throwaway Brave | It loads with no error | Auto |
| R311_practiceBlock | Run it with the default list, with a block running, and with an empty list | 2 minutes; not offered; asks for a site first | Auto |
| R311_offeredOnlyUntilDone | Start the app before and after Brave first reports, and by login | It opens by itself only after the install. At login it stays quiet | Auto |
| P02_settingsOnly | Change both switches and read the settings file | Two values and nothing else. macOS's own window positions are not saved | Auto |
| P07_eraseAll | Run `holdfast erase` with counts, status and settings present, while the app and Brave are open | All are gone. Only a fresh `status.json` may return | Auto |
| R309_newWindows | Repeat the chunk 6 keyboard, spoken name, light and dark tests on every new window | The same results | Auto |
| V01b_stillNoNetwork | Repeat the code scan | No new address except `brave://extensions` and the block page's site links | Auto |
| E306, E307 | On the installed product: one 7-minute block with real notifications, and status with the extension off | As in the evals | User |
| E310 | Visit Reddit three times in Brave and twice in Safari | Brave counts 3. Safari visits are not counted, because its extension is on hold. Reported as a changed eval | User |
| E308 | One working block of over 90 minutes during the trial | One suggestion | User |
| E311, U01 | Install from the README and do setup without help, then open setup again and skip one step | Finished within 10 minutes. Each request is explained first | User |
| U02, U03, U04 | Start a block; explain the way out; read the status window | As in the evals | User |

## Out of scope for this chunk

- Changing the presets, although the storage table has a place for them. No requirement asks for it.
- Counting in Safari, time spent on sites, totals, streaks and charts.
- Checking the certificate (R406), and the Safari extension.
- Opening `brave://extensions` for the user. Holdfast does not control the browser, so the user pastes it.

## How to build

Engineer half. No change to `HoldfastCore` or the service. "Verified" means run on 26 December 2026.

| File | Holds |
| --- | --- |
| `Sources/HoldfastClient/Notices.swift` | `struct NoticeRule { mutating func tick(_ t: Tick) -> [Notice] }`, pure |
| `Sources/HoldfastClient/Breaks.swift` | `struct BreakRule { mutating func tick(_ t: Tick) -> Bool }`, pure |
| `Sources/HoldfastClient/Counts.swift` | Read, prune, add, delete `counts.json`. Used by the helper, app and command |
| `Sources/HoldfastClient/Status.swift` | From chunk 5: rows from `status.json`, list, `Brave running`, installed browsers |
| `Sources/HoldfastApp/` | Setup window (a list of steps), status window, counts window, `Notifier` protocol with a stand-in for tests |

`Tick` = Mac time, continuous clock, awake-only clock (`CLOCK_UPTIME_RAW`), and the block's end or nil. The app makes one when `current.json` changes, on waking, and every 5 s in a block. No timer runs when idle.

**Notices**

- Five minutes: the first tick with 300 s or less left, if an earlier tick **of this app run** saw more than 300 s on the same block. So a restart at 3 minutes and a 5-minute block give none. When the end moves later than 5 minutes away, arm it again. After waking with the end already past, skip it.
- End: `current.json` is gone, and its last known end had passed (1 s tolerance). If it goes earlier, it was undo, exit or rescue: say nothing. If the hosts file cannot be cleaned, `current.json` stays, so Holdfast does not claim that sites are open.
- Send at the moment, with no trigger, never scheduled ahead: a scheduled notice would still appear after an extension, an undo or a rescue. `willPresent` returns `.banner`.
- Ask for permission only from the setup button. If refused, `authorizationStatus` drives the status row. Read it each time the window opens.

**Break suggestion**, in memory only. Add up blocked time between ticks. Reset when a gap without a block reaches 5 minutes, or when continuous minus awake-only time grows by 5 minutes or more between ticks (sleep). At 90 minutes suggest once, then wait for a reset.

**Counts.** `counts.json` is `[{"site":"reddit.com","day":"2026-12-26","count":3}]`.

- The worker sends `{"visit":"reddit.com"}` when a tab arrives on the stop page, or when it catches a **new** address on a listed site outside the opening sweep. Nothing for the sweep or a reload of the block page. Count once per tab arrival: the same visit can raise `onUpdated` twice.
- The helper takes it only while `current.json` holds that site. It writes the site from its own copy of the block, never the text it received.
- Two helpers and the app write this file. Take `flock(LOCK_EX)` on the **folder** `~/Library/Application Support/Holdfast`, read, change, write a temporary file, rename. A lock on the file itself is lost at each rename. The folder lock works (verified) and needs no extra file. Use the same lock for `status.json` and for deleting.
- Day: Gregorian calendar, fixed format, local time zone. Prune days older than 30 on every write and when the app starts.
- The switch: the helper reads `counts` with `CFPreferencesCopyAppValue(…, "local.holdfast.app")`, after `CFPreferencesAppSynchronize`, for each visit. Missing means on.

**Status window.** Installed browsers: `NSWorkspace.urlsForApplications(toOpen:)` for an `https` address **and** for HTML files, in both lists, without Brave. Verified here: the first alone also lists a terminal app, both together give Brave, Chrome and Safari. Nothing is opened. Refresh every 2 s while the window is open. `seen` in the future counts as old.

**Setup.** Each step is `(text, buttons, isDone: (StatusRows) -> Bool)`. It moves on by watching the same status rows as the status window, so the two cannot disagree. "Offered by itself": after installing, `make` runs `open /Applications/Holdfast.app` as the user, which reaches the running app as `applicationShouldHandleReopen`. If `status.json` has never existed, that opens setup. A start by login does not call it. No flag is stored.

**Erase.** The command, as the user: `flock`, delete `counts.json` and `status.json`, then `UserDefaults.removePersistentDomain("local.holdfast.app")`. Never delete the settings file itself: macOS keeps a copy in memory and writes it back.

**Traps**

- macOS writes its own values into an app's settings: the menu bar icon's position, window frames, open panels. Set `isRestorable = false` and no autosave names. The icon's position may still be written (not tested).
- Permission for notifications belongs to the app's identity. Reading the setting from an app signed on this Mac works (verified, "not asked yet"). **Asking, showing, and whether an update makes macOS ask again are untested**, and only the user's Mac can show it.

**Order:** rules on a fake clock, `Counts` with the two-writer test, helper and worker messages, windows, setup, erase, installer.

## Challenges to the tests

| Test | Problem | Do instead |
| --- | --- | --- |
| R310 switch against P12 | "The helper can only read the current block." Reading the counts switch is one step more | It is a value of ours, and nothing can be sent. Needs one added sentence in the brief. Without approval: the worker cannot know the switch either, so counts could not be turned off |
| P02_settingsOnly | "Two values and nothing else" may fail because of macOS's own icon position | Assert that Holdfast's code writes two values, and list any others by name. If the icon position appears, report it to the user as macOS's own, not as a pass |
| Setup steps 2 and 3 | They ask the user to turn on Developer mode, but not to leave it on. Turning it off disables Holdfast at once (chunk 5, verified) | Add to step 2: `Leave it on, or Brave turns Holdfast off.` |
| R311_offeredOnlyUntilDone | After `holdfast erase`, `status.json` is missing and Holdfast looks new | Accept. `Finish setup…` disappears within 5 seconds if Brave is open |
| R307_everyState, "report 5 and 11 seconds" | The helper reports every 5 s, so one late write reads as trouble | Report every 3 s from this chunk on. Add 9 and 10 seconds to the test |
| R306_edgeCases, "5 min 1 s: both" | The two notices would need a tick in the first second | The rule must take a tick at the start. Test it with ticks 5 s apart as well as 1 s |
| R308, "50 + 4-minute gap + 50" | Is the gap counted as blocking? | No: the suggestion comes after 90 blocked minutes, 94 after the start. Assert that time |
| R310_twoWriters | Two writers in one process share nothing like two real helpers do | Run two real helper processes |
| E306 | If notifications from this kind of app do not work at all, it is found only in sitting 2 | Ask for permission and send one test notice in sitting 1, right after the install. If it fails, the menu bar still shows the time left. Report it |

**Add**

| Test | Passes when | Kind |
| --- | --- | --- |
| R306_clockJump | Clock forward 2 hours, end moved 1 s later: no end notice, no five-minute notice | Auto |
| R306_stuckHostsFile | The end passes but `current.json` stays: no "open again" notice until it is gone | Auto |
| R310_dayChange | Visits at 23:59 and 00:01, and after a time zone change: right days, no loss | Auto |
| R310_damagedFile | Empty, cut short, or one million rows: replaced by a valid file, no crash | Auto |
| R310_hostileName | The extension sends a listed site in capitals, or `reddit.com/x`: the stored text is `reddit.com` or nothing | Auto |
| R306_updateKeepsPermission | After an update, notices still appear without a new prompt, or the prompt is written down | User |

## Agreed

All the engineer's challenges and added tests are accepted, with one better way found:

- **Turning counts off** locks `counts.json` against writing. The helper only has to look at its own file, so it needs no access to the app's settings, and P12 stays as it is. No sentence has to be added to the brief. The settings file holds one value: notifications.
- `Status…` in the menu opens the full window. `make install` opens the app, which shows setup the first time.
- **Not tested, because it needs the user:** whether macOS asks about and shows notifications for an app signed on this Mac, and whether it asks again after an update.
