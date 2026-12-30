# Chunk 6: menu bar app with start, list, undo and emergency exit

PM half. The engineer half is still to be added.

## What the user gets

Holdfast in the menu bar. They start a block in two clicks, see the minutes left, and add time or sites. A mistake can be undone for 30 seconds. After that, the emergency exit takes a 10-minute wait and a typed sentence. Blocks can now last up to 12 hours.

## Must do

1. Show whether a block is running and the minutes left, the same number as `holdfast status` (R301). Learn it from `current.json`, without waking the service.
2. Start 25, 50 or 90 minutes in two clicks, or a custom time (R302).
3. Suggest the whole site from any pasted address, and add it only after the user confirms (R303). Remove is disabled during a block.
4. Undo a start or an added site for 30 seconds, measured by the service (R304). Adding time does not reopen the window. Undoing a start ends the block and keeps the list.
5. Run the emergency exit in the service: 10 minutes on the continuous clock, no expiry, cancel at any time, and a full new wait after a restart (R305). Asking twice does not restart the wait. A crash of the service does not either.
6. Accept only the typed sentence. Paste, drag, Services and text replacement do not work in that field (R305).
7. Make every action work by keyboard and VoiceOver, in light and dark mode (R309).
8. Raise the limit to 12 hours in the service, command and app together (R107).
9. Start at login. Quitting the app leaves the block and its end time alone (R207). A crash or force-quit brings it back, and Quit does not.

### Exact words

| Menu | Items, in order |
| --- | --- |
| Idle | `Block 3 sites for:` (label), `25 min`, `50 min`, `90 min`, `Other length…`, line, `Your list…`, `Status…`, `Help`, line, `Quit Holdfast` |
| First 30 seconds | `Blocking until 14:50.` (label), `Undo`, then as Blocking |
| Blocking | `Blocking until 14:50. 42 min left` (label), `Add time` with `15 min`, `30 min`, `60 min`, then `Add a site…`, `Emergency exit…`, line, `Your list…`, `Status…`, `Help`, line, `Quit Holdfast (the block continues)` |
| A site was just added | `Added example.com.` (label), `Undo adding example.com`, above the Blocking items |
| Exit wait | As Blocking, with `Emergency exit: ready in 7 min…` |
| Exit ready | As Blocking, with `Emergency exit: ready…` |
| Empty list | `Your list is empty.` (label), `Add a site…`. The lengths are disabled |
| Not installed or no answer | `Holdfast can't reach its service.` (label), `How to fix this…` |

`Status…` opens a small window with the words of `holdfast status` until chunk 7. The menu bar shows the icon alone when idle, and the icon with `42 min` in a block. Its spoken name is `Holdfast, nothing blocked` or `Holdfast, blocking, 42 minutes left`.

| Window or message | Text and buttons |
| --- | --- |
| Other length | `Block 3 sites for how long?` Fields `hours` and `minutes`. `Start`, `Cancel`. Below: `From 1 minute to 12 hours.` |
| Your list | One row per site, `Add a site…`, `Remove`. In a block, below Remove: `You can remove sites when the block ends at 14:50.` |
| Add a site | `Paste an address or type a site.` Then `This adds all of linkedin.com to your list.` `Add linkedin.com`, `Cancel` |
| Added | `Added example.com. One more step in Brave: click the Holdfast button and allow example.com. Until then, new visits are blocked, but open tabs do not switch.` `Done` |
| Name refused | The words of `holdfast add` in chunk 4 |
| Exit, start | `You can end this block in 10 minutes. Sites stay blocked until then.` `Start the wait`, `Keep blocking` |
| Exit, block ends sooner | `This block ends by itself at 14:50, before a 10-minute wait would be over.` `Keep blocking` |
| Exit, waiting | `You can end this block in 7 min. Sites stay blocked until then. You can close this window.` `Cancel the exit`, `Close` |
| Exit, ready | `Type: I am choosing to stop working now.` Below: `There is no hurry. This stays ready until the block ends.` `End the block`, `Cancel the exit` |
| Exit, typed wrongly | `That does not match yet. Check the capital letter and the full stop.` |
| Exit, tried to paste | `Please type the sentence. Pasting is turned off here.` |
| Exit, done | `The block has ended.` `Done` |
| Undo too late | `Undo works for 30 seconds only. You can still use the emergency exit.` |
| How to fix this | `Holdfast may not be fully installed. In the Holdfast folder, run: make install. If sites are stuck, run: sudo /usr/local/libexec/holdfast/rescue.sh` |

| Command words that change | New text |
| --- | --- |
| Length out of range | `A block can last from 1 minute to 12 hours. Try: holdfast start --for 50m` |
| `extend`, too long, or at the limit | As in chunk 4, with `12 hours` in place of `2 hours` |
| `stop`, blocking | `A block can't be stopped at once. For a way out, choose Emergency exit in the Holdfast menu. It takes 10 minutes.` |
| `help`, last lines | `To end a block early, choose Emergency exit in the Holdfast menu. It takes 10 minutes.` and `If Holdfast itself is stuck, run:` then the rescue command |

## Tests

"The service refuses" is tested by sending the request straight to the debug service, as well as through the app.

| Test | What it does | Passes when | Kind |
| --- | --- | --- | --- |
| R301_matchesCommand | Compare the menu bar with `holdfast status` at 10 moments, including 61, 60, 59 and 1 seconds left | The same number each time | Auto |
| R301_doesNotWakeService | Leave the app running idle for 3 minutes, then open the menu | The service does not start | Auto |
| R302_twoClicks | Choose each preset, then a custom 1 h 15 min | One menu choice starts each preset. The lengths are 25, 50, 90 and 75 minutes | Auto |
| R302_customLimits | 0 min, 1 min, 12 h, 12 h 1 min, empty, `-5`, letters | Only 1 minute and 12 hours start | Auto |
| R303_suggestsWholeSite | `https://www.linkedin.com/messaging/`, `https://m.youtube.com/watch?v=1`, `bbc.co.uk/news`, `http://user@old.reddit.com:443/r/all?x=1#y`, ` X.com ` | `linkedin.com`, `youtube.com`, `bbc.co.uk`, `reddit.com`, `x.com` | Auto |
| R303_neverSuggestsAnEnding | `foo.co.uk`, `www.foo.com.au`, `co.uk`, `https://com/`, `support.apple.com`, `127.0.0.1/x`, `javascript:alert(1)`, a paragraph of text | The first two give `foo.co.uk` and `foo.com.au`. The rest are refused | Auto |
| R303_nothingWithoutConfirming | Paste an address, then cancel or close the window | The list is unchanged | Auto |
| R303_addDuringBlock | Confirm `example.com` in a block | In the hosts copy and `current.json` within 3 seconds | Auto |
| R303_removeDisabled | Try Remove in a block by mouse, keyboard and direct request | Disabled, disabled, refused | Auto |
| R304_undoStart | Undo at 10, 29, 31 and 35 seconds | The first two end the block at once and clean the hosts copy. The rest are refused, and the item is gone | Auto |
| R304_undoAddedSite | Add `example.com` at minute 5, undo at 10 seconds. Add again, undo at 31 seconds | First: gone from list, block and hosts copy. Second: refused | Auto |
| R304_cannotReopenUndo | At 40 seconds add time, add a site, change the clock and restart the service. Try to undo the start each time | Always refused | Auto |
| R305_blocksThroughWait | Request the exit. Check the hosts copy and `current.json` every minute | Unchanged for the full 10 minutes | Auto |
| R305_earlyConfirmRefused | Send the confirm with no request, at 5 minutes and at 9 min 59 s | Refused. Everything is unchanged | Auto |
| R305_typedSentenceOnly | Paste, drag, use Services, use text replacement, type it without the full stop, in lower case, then correctly | Only the last ends the block. Spaces at either end are ignored | Auto |
| R305_staysReady | In a 1-hour block, wait 40 minutes, close and reopen the app, then type it | The block ends | Auto |
| R305_cancel | Cancel at 5 minutes, and when ready. Then confirm | The end time is the original. The confirm is refused. A new request waits the full 10 minutes | Auto |
| R305_restart | New boot session at 5 minutes, and again when ready | A full 10-minute wait each time | Auto |
| R305_serviceCrash | Kill the service at 5 minutes. Ask for the exit again at 6 minutes | Ready at 10 minutes from the first request | Auto |
| R305_clockChange | Move the clock forward 2 hours during the wait | Still 10 real minutes | Auto |
| R305_timerEndsFirst | Request the exit with 10 min 30 s left, and wait | Once the block ends, the exit window says `The block has ended.` The next block has no exit waiting | Auto |
| R107_twelveHours | 720 and 721 minutes; extend an 11-hour block by 60, then 1 | Accepted, refused, accepted, refused | Auto |
| R207_appQuitOrKilled | Quit the app in a block. Then run it as a temporary login job and kill it | The block is unchanged. It is back within 15 seconds after the kill, and not after Quit | Auto |
| R309_everyControlNamed | Walk every menu and window through the accessibility tree | Each control has a spoken name and can be reached with Tab. Escape closes each window, and Return never ends a block unless the sentence matches | Auto |
| R309_lightAndDark | Save a picture of every window in both modes | Only system colours are used. No text is cut off, including at the largest text size | Auto |
| R301_exactMessages | Open every row of the tables above with a fixed clock | Words match exactly | Auto |
| P06_appIsChecked | Call the service from a copy of the app that has been changed | Refused | Auto |
| R211_appOnlyTouchesItself | Search the app and the installer | They stop only Holdfast's own app and service | Auto |
| E301 to E305e | On the installed product, one round with a real 10-minute wait | As in the evals | User |
| E309 | Start, add time, add a site and request an exit by keyboard, then with VoiceOver | As in the eval | User |

**Tests of chunk 3 that change with the limit.** This is the planned change of rule, not a weaker test. `R107_lengthLimits` uses 43,200 and 43,201 seconds. `R107_extendWithinCap` uses 11 h 30 min. `R104_untrustedRecordEnds` uses 13 hours. `R107_noEarlyEnd` still refuses stop and erase, and expects undo and exit to follow the rows above.

## Out of scope for this chunk

- Notifications, counts, the full status screen and first-run setup (chunk 7).
- Changing the three presets. No requirement asks for it.
- An emergency exit from Terminal. Pasting cannot be prevented there.
- A message when the exit becomes ready. The brief lists two block notifications only.

## How to build

Engineer half. "Verified" means run on 26 December 2026 as an ordinary user. LaunchAgent and menu bar behaviour are untested.

**Service, at most 100 new lines.** New commands: `undoStart`, `undoAdd(site:)`, `requestExit`, `cancelExit`, `confirmExit(sentence:)`, and `details(reply: (undoStartLeft, undoSite, undoSiteLeft, exitLeft))` in seconds, where `exitLeft` is -1 for none and 0 for ready.

| State | Kept in | After a service crash | After a restart |
| --- | --- | --- | --- |
| Undo a start: one deadline. Undo an added site: name and deadline, last one only | Memory, on the continuous clock | Lost, so refused | Lost |
| Exit wait | `state.json`, the brief's exit-wait field: the continuous time at which it is ready | Continues | Set to now + 600 s |

- Compare `exitWait` with the checkpoint's boot session before using it: the continuous clock starts again at each boot, so an old number could already look "ready". If it is not between 0 and `cp.continuous + 600`, treat it as a fresh full wait, never as ready and never as a bad record.
- Save the record before replying to `requestExit`. A second request changes nothing. `cancelExit` clears the field.
- `undoStart` and `confirmExit` call the same ending as the timer: hosts, cache, `current.json`, state. If cleaning fails, the reply says so and the tick keeps trying.
- `undoAdd` takes the site out of list, block and hosts file. It is refused if the site was already in the block before, even if the user "added" it again.
- The service compares the sentence itself, spaces at both ends removed. This is a habit check, not a lock: any program can control the app through Accessibility if the user has allowed it to.
- The limit is one constant in Core: 43,200.

**Shared target `HoldfastClient`** (command and app, not the helper, not counted in the 1,000 lines): connection, all words, `minutesLeft(end, now)` rounded up, status rule, `suggest(_:)`.

`suggest`: trim, add `https://` if there is no scheme, `URLComponents`, only `http` and `https`, take `host`, run `Site.init`. Then keep the last two labels, or three when the last two are a bare ending by chunk 1's rule. Check protected names before and after shortening. Shared hosts (`github.io`, `blogspot.com`, `wordpress.com`, `substack.com`, `tumblr.com`) keep one label more, or a blog's address would suggest blocking everybody's.

**App without Xcode.** `scripts/bundle.sh` makes `Holdfast.app/Contents/` with `Info.plist` and `MacOS/Holdfast`, then `codesign --force --sign - --options runtime Holdfast.app`, on the bundle and not only the program, or `Info.plist` is not covered. Keys: `CFBundleIdentifier local.holdfast.app`, `CFBundleExecutable`, `CFBundlePackageType APPL`, `LSUIElement`, `LSMinimumSystemVersion`, `LSMultipleInstancesProhibited`, version. No storyboard: `main.swift` sets the delegate and calls `NSApp.run()`.

**The service's sandbox must be able to read the whole app to check it.** Verified with `SecCodeCheckValidity`: reading only the program gives "invalid Info.plist", and reading the bundle alone gives "bundle format is ambiguous". This works, and is needed in `holdfastd.sb`:
`(allow file-read* (subpath "/Applications/Holdfast.app")) (allow file-read-metadata (path-ancestors "/Applications/Holdfast.app"))`

**Structure**

```swift
struct AppState { block: (sites, end)?; details: Details?; list: [Site]; installed: Bool; now: Date }
enum Action: Equatable { case start(Int), extend(Int), undoStart, undoAdd(Site), openExit, openList, … }
struct Item: Equatable { title: String; action: Action?; enabled: Bool; key: String; spoken: String? }
func menu(for: AppState) -> [Item]; func title(for: AppState) -> (text: String, spoken: String)   // pure
enum ExitStep { case tooLate, start, waiting(Int), ready, wrong, pasteTried, done }              // pure
```

A thin AppKit layer turns `[Item]` into `NSMenu` and windows into views. Watch the `Holdfast` folder as the helper does, and redraw at each change of the minute. Call `details` only when a block runs, on opening the menu, and once a second while the exit window is open. When idle, never open a connection: that alone starts the service.

**Sentence field.** A window delegate returns its own field editor (`windowWillReturnFieldEditor`), an `NSTextView` subclass. Verified:

- `keyDown` sets a flag around `super`. `insertText` accepts only one character, and only with the flag set. This alone stops dictation, text replacement, the emoji panel and text expanders.
- `paste`, `pasteAsPlainText`, `pasteAsRichText` refuse and show the message. `readSelection` returns false, `readablePasteboardTypes` and `acceptableDragTypes` are empty, `validRequestor` returns nil (Services).
- **Setting the editor's accessibility value put a whole sentence in.** Override `setAccessibilityValue` on the editor and the field to refuse it. VoiceOver typing arrives as key presses and still works.
- Turn off spelling correction, replacement, inline prediction, Writing Tools and undo.

**Keyboard.** With macOS's default setting, Tab skips buttons. A small `NSButton` subclass with `canBecomeKeyView` true makes Tab reach them. Verified. Escape is Cancel or Close. `End the block` has no Return key until the sentence matches.

**Start at login.** `/Library/LaunchAgents/local.holdfast.app.plist`, owned by root (P05; the user's own folder would not be): `RunAtLoad`, `KeepAlive = {SuccessfulExit: false}`, `ProcessType = Interactive`, `LimitLoadToSessionType = Aqua`. Quit exits with 0 and stays away. A kill or crash brings it back, after at most 10 s. It loads for every account, so the app exits with 0 if the user is not the one in `trust.json`.

When opened from Finder after Quit, launchd does not look after it. So a copy that was not started by its own job (`XPC_SERVICE_NAME`) runs `/bin/launchctl kickstart gui/<uid>/local.holdfast.app` and exits.

**Installer rows:** the app, the LaunchAgent, the app's code hash in `trust.json`. Replace the app as a new folder plus rename. Stop the old app with `launchctl bootout gui/<uid>/…` only, and load it again afterwards.

**Order:** service commands on fakes, limit, client target, `suggest`, menu model, sentence field, windows, bundle, LaunchAgent, installer.

## Challenges to the tests

| Test | Problem | Do instead |
| --- | --- | --- |
| R305_typedSentenceOnly | "Use Services" and a real drag cannot be driven without taking the user's screen | Call the exact methods AppKit calls: `readSelection`, `validRequestor`, `insertText` with a whole string, `setAccessibilityValue`, and one character without a key press. The real paste, dictation and drag join sitting 2 |
| R309_everyControlNamed, "reached with Tab" | Depends on the user's keyboard setting | Test with the setting off, the harder case. Walk `nextValidKeyView` until it returns to the start |
| R309_lightAndDark, "largest text size" | macOS has no single text size for all apps | Test at 100% and with every font 1.5 times larger, set in the test. Compare each label's needed size with its frame, as well as saving pictures |
| R304_undoStart at 29 and 31 seconds | At the real service, a slow Mac could cross 30 | Fake clock for the exact edges, one real run at 10 and 35 seconds |
| R303_suggestsWholeSite | `m.youtube.com` to `youtube.com` needs a rule that also turns `someone.github.io` into all of `github.io` | Add `someone.github.io`, `news.bbc.co.uk` and `support.apple.com` (refused, not shortened) |
| R207_appQuitOrKilled | The job shows a second menu icon for a few seconds | Accept, or run it when the user is away. Use a scratch service name so that it never talks to the installed one |
| P06_appIsChecked | Altered copies are killed by macOS, as in chunk 3 | Use a copy signed again, which runs and is refused, and the real app as the control. Run it under the shipped sandbox profile |
| V05 | An administrator can move the app out of `/Applications` with no password | Accepted, as agreed. State it in the test's note |

**Add**

| Test | Passes when | Kind |
| --- | --- | --- |
| R305_oldReadyTimeAfterRestart | The saved ready time is lower than the new boot's clock: still a full wait | Auto |
| R305_damagedWaitField | Negative, 1e308 or text: the block goes on, and the exit needs a full wait | Auto |
| R305_sleepCounts | 10 minutes asleep after the request: ready on waking, and the block unchanged | Auto |
| R304_undoSurvivesNothing | After a service crash at 5 seconds, undo is refused and the app no longer offers it | Auto |
| R305_wrongSentenceToService | Send the confirm at 11 minutes with an empty, wrong and 10 MB sentence: refused, nothing changes | Auto |
| P05_otherAccount | The app started as another user leaves at once and does not come back | User |

## Agreed

All the engineer's challenges and added tests are accepted. Changes while building:

- The service's answers carry the undo and exit times themselves, so there is no separate `details` command. Every answer keeps the app up to date.
- `/Applications` can be written by every administrator, so the installer never writes into a folder there. It moves the finished, checked app into place as a whole, and moves whatever was there out of the way.
- `Help` opens a short message until chunk 8 writes the full text.
- **Not tested, because it needs the user:** the real menu bar, a real paste, drag and dictation, VoiceOver, and starting at login after a real restart.
