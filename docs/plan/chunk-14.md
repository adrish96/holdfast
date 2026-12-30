# Chunk 14: every page opens under the hand

A PM agent wrote what it must do and an engineer agent wrote how, on 29 December 2026. The engineer built a draft to prove the plan, broke it on purpose in 38 places to check the tests, and signed the plan off. This holds the final versions. "Page" = Your list, Status, Emergency exit, Other length, Blocked visits, Help, Message, Setup. "Panel" = the first panel. "Ordinary page" = every page except Setup.

## The report, 29 December 2026

The first panel opens just below the menu bar, but the pages after it open in the center of the screen. They work, but (a) they have to be closed by hand, and (b) they often go behind the app in use and stay there, because Holdfast is not in Command-Tab. Every page should open where the first panel opens.

## Settled with the maintainer

- **Same place.** Every page (Your list, Status, Emergency exit, Other length, Blocked visits, Help, Message, Setup) opens where the first panel opens: the top edge touches the menu bar, the left edge is at the icon, moved in from the screen's edge if needed. The same corners, ground and shadow. No title bar and no red button.
- **In front.** Pages stay above other apps' windows.
- **One at a time.** A page takes the place of the panel or of the page before it, with a small way back to the first panel.
- **No closing by hand.** A click elsewhere, another app or Escape closes a page, as it closes the panel. A click on the hand closes it too, and the same click opens nothing.
- **Setup is the exception.** It sends the user to Brave and back, so it stays open and in front until they finish or close it.
- No new permission, package or stored field. Everything the pages do and say stays. The 10 minutes and the typed-only sentence stay as they are.
- Before the install, the user tries a clickable test copy.

## What the user gets

Every page opens where the panel opens, right under the hand, and stays in front of other apps. A click elsewhere, another app, Escape or a click on the hand closes it. A small arrow at the top left goes back. If you leave Your list to copy an address, what you typed is still there when you come back. Setup stays open while you work in Brave, and you can drag it out of the way.

## Decisions

**1. The way back**

| Question | Decision | Why |
| --- | --- | --- |
| Look and place | A grey left arrow without a word, in the empty strip where the red button was. Clickable area at least 28 x 28. The tooltip is the spoken name | The rest of the page does not move, and the large sentence stays the first text |
| Where it leads | One step back. Blocked visits goes to Status. A list opened from Setup goes to Setup. All others go to the panel | That is what a back arrow means. The panel is never more than two steps away, so the settled line holds |
| Tab | The arrow is first in the Tab order. The keyboard still starts in the first field or first other button, so Shift-Tab goes back towards the arrow. In Your list and Blocked visits the table comes first | Keeps today's promise about where the keyboard starts |
| Return | As today: it presses the filled button, or does nothing. It never goes back | `R309_returnMatchesTable` stays unchanged |
| Space | Presses the arrow when the arrow has the keyboard | As for every button |
| Escape | Closes everything and does not go back. In the delete question too | Settled |
| Done, Close, Cancel, Keep blocking | They close everything, as today. Exception as today: Cancel in the delete question returns to the counts | One rule: buttons finish, the arrow goes back |
| After an action | Start and "Cancel the exit" close everything. Adding a site keeps the list open. "End the block" shows "The block has ended." | As today |

**2. What is kept.** In memory only, never on disk.

| Thing | Decision | Why |
| --- | --- | --- |
| Half-typed address | Kept for 10 minutes after the page closes, however it closed. Adding it clears it | The user leaves to copy an address. Older leftovers only confuse |
| "Added example.com. One more step in Brave…" | Kept for the same 10 minutes, and checked again on opening. If Brave now allows the site, it says `Added example.com.` | The message sends the user to Brave, which closes the page |
| Exit sentence | Lost each time the page closes | Leaving is a change of mind, and typing it whole is the pause |
| Hours and minutes | Lost | Otherwise Return could start an old length |
| Setup step | Kept until Done or Quit | Setup can take a while |
| Delete question | Forgotten. The page opens on the counts | Nothing dangerous waits for a click |
| Problem notes, scroll position | Lost | They belong to that moment. The current row of a kept list stays with it |

After a page closes, the hand always opens the panel, never the last page. Starting a block must stay two clicks (R302).

**3. The hand and Setup**

| Question | Decision | Why |
| --- | --- | --- |
| Hand during an ordinary page | Lit if the page came from the panel. A click closes the page and opens nothing | Settled. Lit means "a click closes this" |
| Hand during Setup | Not lit. A click opens the panel, and Setup steps aside | Setup's last step says "click the Holdfast icon in the menu bar and pick a time". That must work in one click |
| Panel or page opened while Setup is open | Setup steps aside and comes back, at its step and place, when that closes. It never takes the keyboard then, except through the arrow | One rule covers the hand, "Add a site…" and messages |
| Setup's last step | A click on the hand counts as Done | Otherwise "You are set." comes back after the first block |
| Closing Setup | Its arrow (opens the panel), Escape while it has the keyboard, or Done | Clear without a title bar |
| Getting back to Setup | `Finish setup…` in the panel, or Status, then `Open setup`, as today | No new words |
| Moving it | Drag it by any empty place or text. Only Setup can be dragged. It stays there until closed, then opens under the hand again | It covers the top right of Brave, where step 2 and the Holdfast button are |
| Telling the user | One small grey line on the Brave step | Nobody guesses that something without a title bar can be dragged |

**4. Pages opened without a click on the hand**

| Case | Decision | Why |
| --- | --- | --- |
| Finder or Spotlight | Opens under the hand and takes the keyboard. Otherwise an ordinary page (or Setup) | The user asked for it |
| Installer | The same, without the keyboard. Suggestion: `open -g` in the Makefile, and take the keyboard only if macOS made Holdfast active | `check-install.sh` asks for a password right after. Today the page takes the keyboard there |
| Late problem message (the answer to a choice in the panel) | Never takes the keyboard. VoiceOver speaks it | Otherwise typed letters vanish and Return closes it unread |
| Closing a late message | For 10 seconds, clicks elsewhere, app or Space changes and sleep do not close it. After that, the next one does. Done and a click on the hand always close it | It cannot vanish unseen, and never needs closing by hand |
| The panel or a page is open when it comes | It waits until that closes. Several wait in turn. The same words show once | It must not replace something the user is typing in |
| "How to fix this…" | An ordinary page with the keyboard | The user asked for it |
| A page's own request fails after the page closed | Shown as a late message. | Today the window is still there to say it |

**5. Size and place**

| Case | Decision |
| --- | --- |
| 440 against 340 wide | Same left edge as the panel. Moved left only if needed, to 8 points from the screen's edge. Back in the panel, it stands where it stood |
| Icon grows ("50 min") | Nothing open moves. The place is fixed when the hand is clicked. "Click on the hand" uses the icon's current size |
| Page changes height | The top edge never moves |
| Low screen | At most from the menu bar's bottom to the Dock. The middle scrolls, the bottom buttons stay in sight |
| Dragged Setup that grows | Moves up just enough, as today |
| Two screens | The screen where the hand was clicked. Without a click, the screen with the menu bar in use |
| macOS hides the icon | Top right of that screen, touching the menu bar, 8 points from the side |
| Space, full screen, sleep, screens change | Ordinary pages close. Setup stays, shows on every Space and over full-screen apps, and goes back under the hand if a change of screens hides part of it |

**6. macOS questions, the delete question and copying**

| Case | Decision |
| --- | --- |
| Notification permission | macOS's question must show above our pages. In Status, clicking Allow counts as a click elsewhere and closes the page. That is fine: the switch is already saved. Setup stays |
| Delete question | Part of the page, so it takes nothing away. Leaving deletes nothing |
| Copying out of a page | Text cannot be selected today, and that stays. Setup's two copy buttons must work with the first click while Brave is in front |
| Pasting | Command-V and the field's right-click menu must work in the address field, and must not close the page. The app has no main menu, so please check this for the new window kind |

**7. Late clicks.** When the panel, a page or Setup takes the place of another, its buttons and rows ignore clicks, Return, Space and VoiceOver's press for half a second. A press begun before the change does nothing. Typing, Escape and the two switches in Status always work. A panel opened from the hand has no such pause. Changes inside one page keep today's rules. **Why both ways:** a double click on "Emergency exit: ready in 7 min…" could land on "Cancel the exit" and lose the wait.

**8. VoiceOver.** When a page replaces the panel, VoiceOver reads the page's name, then the control with the keyboard, as with today's windows. Back in the panel it starts at the sentence with nothing highlighted. A late message is read once in full.

## Must do

1. All eight pages open as decided above: top edge on the menu bar's bottom edge, corner 22, same ground and shadow, 440 wide, no title bar, no red button.
2. Pages stay above other apps' windows, and below open menus and macOS's own questions and notifications.
3. Opening a page does not bring Holdfast to the front. After closing, typing goes back to the field that had it. If Finder made Holdfast active, the earlier app comes back.
4. Only one of panel and pages shows at a time.
5. Ordinary pages close on everything that closes the panel. Holdfast becoming active itself does not count.
6. A click on the hand closes an ordinary page, and the same click opens nothing.
7. Every page has the way back.
8. Late clicks do nothing for half a second.
9. Keep and forget as in decision 2.
10. Setup stays, steps aside, comes back and can be dragged. Its updates never take the keyboard.
11. Late messages follow decision 4.
12. A closed or kept page causes no looks and no requests. Going back to the panel in a block asks the service once. When idle, nothing is ever asked.
13. The exit keeps its 10 minutes and typed-only sentence in the new window kind.
14. No new permission, package or stored field. No watch on keys.

## Each page

"Elsewhere" = a click outside, another app, Space or screen change, sleep, or Spotlight.

| Page | Opened from | Arrow leads to | Its closing buttons | Also closed by | Kept |
| --- | --- | --- | --- | --- | --- |
| Your list | Panel, Setup | Panel, or Setup | None | Elsewhere, Escape, hand | Address and "Added" message, 10 minutes |
| Status | Panel, Finder, installer | Panel | None. `Open setup` and `Blocked visits…` replace it | Same | Nothing. Switches are saved as today |
| Emergency exit | Panel | Panel | Keep blocking, Close, Done close all. Cancel the exit cancels, then closes all | Same | Nothing. The wait runs in the service |
| Other length | Panel | Panel | Cancel closes all. Start starts, then closes all. If refused, it stays and says why | Same | Nothing |
| Blocked visits | Status | Status | Close closes all | Same | Nothing |
| Help | Panel | Panel | Done closes all | Same | Nothing |
| Message, asked for | Panel | Panel | Done closes all | Same | Nothing |
| Message, late | An answer | Panel, or Setup if it was open | Done closes it | Hand. Elsewhere only after 10 s. Escape if it has the keyboard | Nothing |
| Setup | Panel, Status, Finder, installer | Panel | Done | Escape if it has the keyboard. The hand at the last step | Step, until Done or Quit |

When any of these closes over an open Setup, Setup comes back.

## Exact words

| Where | Words |
| --- | --- |
| Arrow, spoken and tooltip | `Back to Holdfast`, `Back to Status`, `Back to setup` |
| Exit, waiting | `Sites stay blocked until then. The wait goes on when this closes.` replaces `… You can close this window.` |
| Setup, Brave step, small grey line right after `This lets it switch open tabs to a block page.` | `If this is in the way, drag it aside.` |

- No other words in the app change. Setup's own `Back` button stays and means the step before.
- `README.md` line 103 becomes `Setup opens under the hand in the menu bar.` `scripts/check-install.sh` line 66 becomes `Setup will open at the end, under the hand in the menu bar. Leave it for later: this script says when.`
- Also update `look.md` (the "clear title bar" line), `decisions.md`, `manual-checks.md`, and the state lines in `CLAUDE.md` and `docs/plan/README.md`.

## Tests

All Auto tests are in `PageTests.swift`. "Ordinary" means every page except Setup. "Every way" means Space, another app, sleep, screen sleep, screens change, click elsewhere, lost keyboard.

| Test | Steps | Expected | Kind |
| --- | --- | --- | --- |
| R309_pageUnderIcon | Pages opened by an action, 3 icon places, one on a screen with negative coordinates. No icon. Full screen with a tall page | Top on the bar's bottom, left at the icon or moved in, never past the Dock. Without an icon: top right. In full screen it stays below the bar | Auto |
| R309_pageKeepsPlace | Panel, page, wider icon, taller page, arrow, open again | Top and left never move. The next opening reads the icon again | Auto |
| R309_touchesTheRealBar | The measured heights of the icon's button under a bar of 30. A hidden bar. macOS asks to move the window | Everything starts at the bar's own edge, and macOS moves nothing. Added after the first manual try | Auto |
| R309_pageHeights | 400 high screen, Help, Status, 200 sites, Setup. Setup dragged low, then grows | Fits, top fixed, bottom buttons in sight. Setup moves up just enough | Auto |
| R309_pageInFront | Read the window's settings and the code | No title bar, does not activate, can take the keyboard, level above 0 and below 20. Only Setup drags and is on every Space. Buttons take the first click. No `NSApp.activate` | Auto |
| R309_onePageAtATime | Panel to every page and back. Status to Blocked visits to Status to Setup | Exactly one window on screen each time | Auto |
| R309_pageClosesWhenLeft | Every ordinary page, every way. Holdfast itself activates | Closed, nothing on screen, nothing changed. Own activation keeps the page | Auto |
| R309_pageIsGone | Close Help | The page has left the memory | Auto |
| R309_iconClosesPage | Click the icon on each ordinary page, both orders of macOS's answers, again after 0.4 s | Closed and nothing opens. Then the panel opens | Auto |
| R309_iconStaysLit | Panel, page, arrow, page, leave. Panel to Setup, icon | Session kept until all is closed. Ended for Setup, and then the icon opens the panel | Auto |
| R309_wayBack | Arrow on every page, idle and in a block. From Blocked visits, and from a list opened by Setup | Right place, exact names, 28 x 28, nothing highlighted, 0 requests idle and 1 in a block | Auto |
| R309_backByKeyboard | Tab through every state, first focus, Shift-Tab, Return, Space | Top to bottom. Focus never starts on the arrow. Return does not press it, Space does | Auto |
| R309_escapeFromAnywhere | Escape from every control of every page, and from the exit sentence | Closed | Auto |
| R303_editKeys | Command-V, C, X, A, with Shift, without Command, without a field | Each does its one job, else nothing. A stand-in editor, so the real clipboard is not touched | Auto |
| R305_pasteKeyIsRefused | Type "I am", press Command-V | Still "I am", and the refusal note | Auto |
| R305_lateClickOnPage | Choose the waiting exit's row, press `Cancel the exit` and the arrow at once, then after 0.6 s | The wait stands, then is cancelled | Auto |
| R304_lateClickOnPanel | Arrow from Status, `15 min` at once by click and VoiceOver, then after 0.6 s. Panel from the icon | Unchanged, then exactly 900 s. From the icon it works at once | Auto |
| R303_addressComesBack | Type, leave by every way, Escape, icon and arrow, open after 9 and 11 min. Also after adding | Text and cursor at 9, empty at 11 and after adding | Auto |
| R303_addedMessageComesBack | Add, leave, return with Brave not allowing, then allowing, then after 601 s | Full message, short message, none | Auto |
| R305_nothingElseIsKept | Leave the length, delete question and exit sentence by every way | Empty, counts still there, only `.` counts, block runs | Auto |
| R305_waitGoesOn | Start the wait, leave, 10 min | Exact new words, end time same, exit ready | Auto |
| R311_setupStays | Every way. Brave connects. 60 s. Screens change | Same step, never asks for the keyboard, back under the icon only if partly hidden | Auto |
| R311_setupStepsAside | Panel, list and message over a dragged Setup, closed by icon, Escape and elsewhere | Setup alone on screen, same step and place, without the keyboard | Auto |
| R311_placeIsReadAgainOverSetup | Setup open. The icon moves, then changes screen. Icon, page, leave | Panel and page open at the icon's new place. Setup is where it was. Added in review: the draft used the old place | Auto |
| R311_setupKeepsStep | Escape and arrow, open again. Done. Icon at the last step, then `25 minutes` | Same step, under the icon. First step after Done. Setup does not come back | Auto |
| R311_openedFromFinder | New and later, active or not, activation afterwards, Escape and elsewhere | Right page. Keyboard only when active. The earlier app returns only after Escape | Auto |
| R301_lateProblem | Answer held back: nothing open, a half-typed address open, two problems, same words twice, same icon click | No keyboard, spoken once, waits its turn, address kept, same words once | Auto |
| R301_lateProblemStays | Every way at 5 s and 10.1 s. Done, icon and Escape at 1 s. `How to fix this…` | Open, then closed. Closed at once. The last is an ordinary page | Auto |
| R302_problemAfterLeaving | Start, Add, Remove and the exit fail after leaving. Add works after leaving | Message each time. Nothing said, and the address is gone | Auto |
| R301_closedPagesRest | Idle, leave the list and Setup | No next look, 0 requests | Auto |
| P02_nothingKeptOnDisk | Type, leave, drag, return | Files and settings the same | Auto |
| R302_doubleClickStartsOnce | Press Start in Other length, and the practice block in Setup, twice before the answer | One request, no false problem. Added after the review | Auto |
| R303_oldProblemIsGone | Adding fails. Leave, come back | The address is there, the old problem is not. Added after the review | Auto |
| R301_lateProblemFollows | Read a late message's window | It shows on every Space. Added after the review | Auto |
| E301, E303, E305, E309, E311 | Installed app | As in the evals | User |

**PM tests folded in or dropped:** `ownActivationStays` is in `pageClosesWhenLeft`. `lengthStartsEmpty`, `sentenceStartsEmpty` and `questionForgotten` are in `nothingElseIsKept`. `handFinishesSetup` is in `setupKeepsStep`. `setupLeavesKeyboard` is in `setupStays`. `pageSpoken` is in `wayBack` and `lateProblem`. `leavingChangesNothing` is in `pageClosesWhenLeft`, for the exit's first step only, plus `waitGoesOn`. `typingIsNeverIgnored` is dropped: the pause sits only in buttons, and every test that types right after opening covers it.

### Existing tests that change

| Test | Change | Why not weaker |
| --- | --- | --- |
| Helpers `choose()` and `menu()` | 0.6 s pass when a page is open afterwards. The PM missed `menu()`: Setup comes back there | The pause has its own tests |
| `Desk` | Records windows, keyboard, speech and session. Some links to it are now weak, because a page left open hears signs from other tests and crashed the run | Sees more than before |
| R303_removeDisabled | Opens the list again | All checks stay |
| R310_window | 0.6 s after `Blocked visits…` | Same checks |
| R305_everyStep, R311_everyStep | New words | Still exact |
| R309_escapeCloses | Close-button check gone | `R309_escapeFromAnywhere` is wider |
| R309_windowSizes | "No title bar" instead of the two title checks | Exact style |
| R305_greyIsNotTyped | Only prints the focus if it fails. Optional | Same check |

All `MenuPanelTests` pass unchanged. One warning from my own mistake: `swift test --skip-build` after a failed build runs the old program and says "passed". My first pass was such a false one.

## How it is built

`Controller.change(to:)` is the only place where anything opens or closes. `now` is nothing, the panel or one page.

| File | Change | Lines |
| --- | --- | --- |
| `Under.swift`, new | `Place` (moved here). `HandWindow`, base of both window kinds. `Open` (`.panel` or `.page`). `Signs`: the one watch on everything that means "went elsewhere", with own activation told apart | 55 |
| `Controller.swift` | `now`, `aside` (Setup while something is over it), `kept` (closed pages, and until when), `waiting` (late problems), `spot` (icon place, read once per opening). `change`, `close`, `left`, `iconChosen`, `back`, `say`, `room`. `menu`, `page` and `panels` are computed. `World` gains `icon`, `present`, `takeAway`, `speak`, `isActive`, `stepBack`, `unlight`, so tests see what macOS is told | 267 to 362 |
| `MenuPanel.swift` | Loses its place, watch and closing code. Gains `rest()` | 285 to 252 |
| `Panel.swift` | `PlainWindow` becomes a `HandWindow` with edit keys, Escape and Tab order. `Panel` gains the arrow, `way`, `staysUntil`, `keeps`, and `request`, which turns a failure after closing into a message | 216 to 250 |
| `Pieces.swift` | `BackButton`, its own class. `Ground` has corner 22 | +12 |
| `ListPanel.swift` | Kept for 600 s if there is typed text or an "Added" message, which is checked again on return | +4 |
| `MoreWindows.swift` | Setup: `staysUntil = .infinity`, kept until Done, draggable, on every Space. The drag line | +7 |
| `ExitPanel.swift`, `Windows.swift`, `main.swift` | New waiting words, `request`, one test line | -6 |

In all about 170 more lines in the app.

**Rules that settle the hard cases**
- **Hand stays lit:** the session is kept while panel and pages swap. It ends when nothing is open, or when Setup opens. Otherwise a click on the hand during Setup would bring no signal.
- **Swapping:** `now` changes before the old window goes, so its lost keyboard is ignored.
- **Same click:** both orders of macOS's two answers work. For 0.3 s the click neither opens the panel nor closes a message that was waiting.
- **Presses inside Holdfast** close something only when they are on the icon, so a field's right-click menu does not close the page.
- **Setup coming back** never takes the keyboard, except through the arrow.
- **Holdfast coming to the front** gives the open page the keyboard, whichever signal comes first.
- **Tooltips** need `allowsToolTipsWhenApplicationIsInactive`. Holdfast is now almost never the active app.

### Measured first

| Question | Answer | How known |
| --- | --- | --- |
| Command-V, C, X, A, Z today | None work. There is no main menu, also after launch. The window does not handle them, and the editor gets the key and does nothing. The same in a borderless panel | Measured in both window kinds, without a real key window |
| Smallest fix | `performKeyEquivalent` in the page's window, for X, C, V, A. Not Z: undo after the app itself empties the field is risky, and nobody asked. A hidden Edit menu is rejected, because macOS may add its own items such as dictation | Measured with test key events |
| Escape | A borderless window ignores `performClose`. With a button focused, Escape reached nothing in my test. So the window handles key 53 itself | Measured |
| Tab order | macOS puts the bottom buttons before the middle. This did not show while Tab went in a circle. The arrow made it wrong, so the page now sets the order itself | Measured. Found by `R305_greyIsNotTyped` |
| Return, field editor, focus | The filled button gets Return. Same editor, text and cursor after hiding and showing | Measured |
| VoiceOver | Role window, with its title. The subrole is "system dialog", as for the panel | Role measured, speech believed |
| Session of the hand | The header has only `cancel`, so none can be started. Pages opened without a click leave the hand unlit. The session also has private watches on clicks elsewhere, so macOS may end it itself | Header read, method names measured |
| Window level | Notification Center is 23, Dock 20, menus 101, tooltips 200. Pages at `.floating` (3) are above normal windows and below all of these. The panel's level (101) would hide the notification question, which appears just where the hand is | Measured. That the question uses that window is believed |
| Above full-screen apps | Same setting as the panel | Believed |
| Title strip | 32 points today. The arrow goes there, so nothing moves. The scrolling part never reaches the round corners, so no clipping is needed | Measured, pictures looked at |
| Dragging | Words and empty places can move the window, buttons and fields cannot. The status marks do not drag either. `isMovableByWindowBackground` is enough | Measured per control, not dragged |
| First click while Brave is in front | macOS's buttons accept it already | Measured |
| `open -g` | The running app gets the request and stays in the background | Measured with a scratch app |
| Hiding Holdfast, then opening a page | Opening shows it again without activating | Measured. That hiding brings back the earlier app is believed |
| A closed page | A page that is not kept leaves the memory. A hidden window used 0.0003 s of CPU in 3 s. A shown one costs about 9 MB, not given back at once | Measured |

### What the engineer changed in the PM's part

| PM | Now | Why |
| --- | --- | --- |
| Setup returns with or without the keyboard, depending on how you left | Always without, except through the arrow | One rule |
| Arrow of a message over Setup leads to the panel | Leads to Setup | One step back, one line of code |
| Current row in Your list is lost | Kept with the page. Problem notes go | It is the same page object |
| Late wrong-sentence answer says nothing | Exception cut | The answer takes milliseconds |
| Shift-Tab reaches the arrow at once | Not in Your list or Blocked visits, where the table or other controls come first | Tab goes top to bottom |
| Half-second pause for all controls | Not for the two switches in Status | An ignored switch would show the wrong state. No panel row lies under them |
| Setup goes back under the hand if partly hidden | Only when the screens change | Dragging it partly off is the user's choice |
| `R309_returnMatchesTable` and others "pass unchanged" | True only because an empty list page is not kept | Keep that rule |

Everything else in the PM's part stays, including the 10 seconds for late messages, the 10 minutes for the address, and the hand counting as Done at Setup's last step.

## Security

- **The typed-only exit is not weakened.** The same editor sits in the new window, and all its tests pass unchanged. Command-V now reaches its refusal and shows the note. The sentence is never kept.
- No new permission, package or stored field. Mouse presses only, no watch on keys.
- **Review rule:** service, `install.sh` and rescue script do not change. The only installer-side change is `open -g`, after `sudo -k` and without rights. Read strictly, the rule covers it, so give that line a short review and record it.

## Review on 29 December 2026

A separate agent read the finished code. **Security: no findings.** The exit still counts only typed letters, the 10 minutes stay in the service, only mouse presses are watched, and `open -g` runs without rights. It found six bugs in how pages behave. Each got a test that failed first, and then a fix:

1. At Setup's last step, a click on the hand ended its own session, and macOS could close the panel at once.
2. A double click on Start in Other length showed a false problem.
3. A late message could stay behind on another Space and close unseen.
4. An old problem came back with a kept address.
5. A practice block that failed after Setup was closed said nothing.
6. A failed "Cancel the exit" said nothing. This one is older than this chunk.

`R311_setupKeepsStep` and `R302_problemAfterLeaving` got stricter for 1, 5 and 6. `R211_noCodeClosesTabs` also stopped the draft, because it named macOS's type for a running app. The code now reads only that app's number. The test is unchanged.

## First manual try, 29 December 2026

The maintainer clicked through the test copy. Six of the seven steps worked. In the fourth, Your list closed when they went to Brave, and the typed text was there when they came back. The log showed two more things, both fixed with a test first:

1. The icon's button is 29 points high, and 22 with the minutes next to it, but the bar is 30. The panel covered the bar's edge by 1 to 4 points, and macOS pushed the pages down to it. Now both start at the bar's edge.
2. When a page over Setup closed, macOS gave Setup the keyboard by itself. Now the page goes first, and Setup comes after it.

The log also settled what the engineer could not prove: the hand's session stays while pages take each other's place, and `DidEnd` comes during `cancel()`.

**Asked again:** should Your list stay open when the user goes to another app? They chose: "Close, keep my text." So nothing changes there. In the second try, the list stayed open through a right-click in its field, and panel and page started at the same height. The maintainer reports that all three checks pass: pasting, no jump and no gap, and typing that goes to Brave after Setup comes back. The log of that copy does not show Setup being opened, so the third is not confirmed with this fix.

## Accepted limits

- A click elsewhere closes the page and also reaches what is under it, as with the panel.
- An address can no longer be dragged from Brave into the list, because pressing in Brave closes it. Paste works.
- A stray click loses the half-typed exit sentence.
- Clicking Allow in macOS's question closes Status.
- The hand may not be lit for pages that open without a click on it.
- The half second ignores presses without saying so.
- An old address is dropped when the list is next opened, not exactly at 10 minutes.
- Setup covers part of Brave until it is dragged.

## Only a real click can prove

| Try in the clickable copy | If it fails |
| --- | --- |
| **First:** click the hand, pick `Your list…`. The page stays and the hand stays lit | If the page closes at once, macOS ended the session. Then stop closing pages on `DidEnd`. Holdfast's own watch is enough, and the hand is just not lit |
| Command-V and right-click Paste in the address field. The page stays | For keys, handle them in the window's `sendEvent`. For the menu, ignore signs while a menu is open |
| Click in Brave, Command-Tab, the hand. Each closes, and typing goes to the earlier field | The log names the sign |
| Leave for Brave with half an address, copy one, come back | |
| Setup: drag it, a copy button with one click while Brave is in front, type in Brave, click the hand, come back | |
| Double click on the exit row and on the arrow | |
| Pointing at a row shows `Remove`, tooltips appear, buttons and switches have their colours | |
| Full screen, no gap, round corners, shadow | |

**Log, one line each with the time:** `didBegin`, `DidEnd`, every sign with its kind, key window gained or lost, each `change` (from, to, with or without keyboard), whether a session exists, whether Holdfast is active, and the front app's name. Never typed text or the clipboard.

**After the install:** the notification question above Setup and Status, Finder, `make install`, a second screen, an auto-hiding bar, Control-F8, VoiceOver (also late messages), and typing the exit sentence.
