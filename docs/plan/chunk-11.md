# Chunk 11: the menu becomes a panel

The first of three chunks that build the look in `look.md`. A PM agent wrote what it must do and an engineer agent wrote how, on 28 December 2026. The engineer changed 10 of the tests, because they could not run as written or proved nothing. The tables hold the final versions.

## What the user gets

Clicking the hand opens a panel directly under the menu bar. It says one plain sentence, large. The times sit below it, smaller, each with its end time. During a block, adding time takes one click less. Everything the menu did still works.

## Must do

**Look**

1. Follow the sizes in `look.md`. The panel is 340 wide. The heading is 28 and the times are 17.
2. Follow the Mac's light or dark mode, also while open. Do not follow the menu bar's own shade, which depends on the wallpaper. The background is opaque.
3. Cut off no word. The one exception is a long site name in the "just added" rows: shorten it in the middle, and give the full name in the tooltip and spoken name.
4. The tallest state (setup unfinished, site just added, Undo, exit waiting) is at most 600 points high at normal text size.

**Opening and place**

5. Open when the mouse button goes down on the icon, with left, right or Control-click. The icon stays highlighted while the panel is open.
6. The panel's top edge equals the menu bar's bottom edge: 0 points between them. Use the real height of that screen's bar, which is taller beside a camera notch.
7. Line up the panel's left edge with the icon's, within 4 points. If it would not fit, move it sideways until it is 8 points from the screen's edge.
8. With several screens, open on the screen where the icon was clicked.
9. With an auto-hiding menu bar or in full screen, open on the same Space, touching the bar while it shows. If macOS then hides the bar, the panel stays put and keeps working.
10. Do not bring Holdfast to the front. The app in use stays active. After closing, typing goes back to the field that had it.
11. Ask for no macOS permission.

**Closing**

12. Close on: a click outside, a click on the icon, Escape, choosing something, switching Space or app, another window or Spotlight taking the keyboard, screen sleep, sleep, and a change of screens.
13. A click on the icon closes the panel and does not open it again.
14. Choosing closes the panel first, then acts. A window that opens comes to the front.
15. A click on plain text, empty space or a disabled control does nothing, and the panel stays open.

**Mouse and keyboard**

16. Only one control is highlighted at a time, by mouse or keyboard. Nothing is highlighted on opening, so Return cannot start a block by accident.
17. Up and Down move through the rows and stop at the ends. Left and Right move within the Add time buttons and within the bottom row. From nothing, Down goes to the first control and Up to the last. Disabled controls are skipped.
18. Tab and Shift-Tab reach every enabled control in reading order and wrap round, with macOS's default keyboard setting.
19. Return and Space choose the highlighted control. Escape closes.
20. The icon can still be reached and opened with macOS's own shortcut for status menus (Control-F8).

**VoiceOver**

21. The icon keeps today's spoken names. The panel is called "Holdfast". The sentence is one item and is read first.
22. Every control has a spoken name that contains its visible words. See the table.
23. Do not announce each new minute. Do not move VoiceOver's place when only the words change.

**While it is open**

24. Update the minutes, end times, exit countdown, Undo, list and block, including changes made from Terminal. Keep the highlight on the same control. If that control goes away, highlight nothing.
25. When rows appear or go away in an open panel, ignore clicks, Return and Space for half a second. Otherwise a late click on Undo could land on "15 min", which cannot be undone. The first drawing after opening does not count.
26. When nothing is blocked, never contact the service, however long the panel is open. The app may only redraw once a minute. When the panel closes, that timer stops.
27. In a block, ask the service once per opening, as today.

## Exact words

Bottom row in every state: `Your list…`, `Status…`, `Help`, `Quit`.

| State | Sentence | Rows, in order |
| --- | --- | --- |
| Nothing blocked | `Block 4 sites for` | `25 minutes` with `until 14:33`, `50 minutes` with `until 14:58`, `90 minutes` with `until 15:38`, `Other length…` |
| 1 site | `Block 1 site for`. In a block, `Blocking 1 site until 14:50. 42 min left.` | As that state |
| Empty list | `Your list is empty.` | `Add a site…`, then the three times and `Other length…`, disabled and without end times |
| Setup unfinished | As the state below it | `Finish setup…` in a card above the sentence |
| First 30 seconds | As Blocking | `Undo` first, then as Blocking |
| Blocking | `Blocking 4 sites until 14:50. 42 min left.` | `Add time` with `15 min`, `30 min`, `60 min`; `Add a site…`; `Emergency exit…` |
| Site just added, in a block or not | As that state | In a card at the very top: `Added example.com.`, `Undo adding example.com` |
| Exit waiting | As Blocking | The last row is `Emergency exit: ready in 7 min…` |
| Exit ready | As Blocking | The last row is `Emergency exit: ready…` |
| Ending | `The block has ended. Holdfast is still cleaning up.` | None |
| Service unreachable | `Holdfast can't reach its service.` | `How to fix this…` |
| No room for more time | As Blocking | Each time that does not fit is disabled. `Add time` turns grey when none fits |

- "Blocking N sites" counts the sites in the block. "Block N sites for" counts the list.
- End times use the same rounding as the block, so the row and the later sentence agree.
- In the first 30 seconds the sentence now includes the minutes. The menu bar already shows them.
- `Add a site…` still opens today's window. It moves into "Your list" in chunk 12.

| Control | Spoken name | Tooltip |
| --- | --- | --- |
| A time | `25 minutes, until 14:33` | None |
| Add time buttons | `Add 15 min` | None |
| Quit, nothing blocked | `Quit Holdfast` | The same |
| Quit, in a block | `Quit Holdfast (the block continues)` | The same |
| Quit, block ended and still cleaning up | `Quit Holdfast` | The same |
| Others | Their visible words | None, except a shortened site name |

The Quit tooltip must appear even though Holdfast is not the active app. Quitting never ends a block, so a missed tooltip cannot weaken one.

## Tests

`menu()` in the test helper must open the panel as a click does, and read the drawn text, not the model.

| Test | Steps | Expected | Kind |
| --- | --- | --- | --- |
| R301_opensUnderMenuBar | Give the placement code bars 24, 30, 33 and 37 high, an icon in the middle, far right and far left, and screens with negative coordinates | The top edge equals the bar's bottom exactly. The panel is fully on that screen, 8 points from the side when moved | Auto |
| R301_iconClickCloses | Press the icon while the panel is open. Lose the keyboard in the same click. Press again 0.4 seconds later. Test `isIconClick` alone | Closed at once and not opened again by the same click. The next click opens it | Auto. The real click is the user's |
| R301_closesWhenLeft | Open, then post each notification inside the test, lose the keyboard, and call the outside click handler | Closed each time. No block changed. Lock and Spotlight are the user's | Auto |
| R301_updatesWhileOpen | Keep it open: pass a minute idle; add a site and start a block from the command; let the exit count down; let the block end | Words match the table after each step, with no reopening | Auto |
| R301_panelSameNumber | At the 10 moments of `R301_matchesCommand` | Sentence, menu bar and `holdfast status` show the same minutes | Auto |
| R301_openIdleDoesNotWake | Read `nextLook` at 14:00:00.4, open and idle, then closed. Leave it open for 3 minutes | 59.65 seconds, then none. 0 requests | Auto |
| R301_asksOncePerOpening | In a block, keep it open for 60 seconds | 1 request | Auto |
| R301_everyPanelState | Build every row of the words table with a fixed clock | Words, order and disabled controls match exactly | Auto |
| R302_endTimes | At 14:00:00.0, 14:00:00.4 and 13:59:59.7, read each time's row, then choose it | "until" equals the end time in the block's sentence | Auto |
| R302_returnAloneStartsNothing | Open when idle, press Return and Space | No block. Panel still open | Auto |
| R304_undoGoesWhileOpen | Open at 25 seconds with Undo highlighted. At 31.0 seconds press Return, and click the control now at the height where Undo was, at the centre of `15 min`. Click again at 31.6. Also press the mouse before the change and let go after it | Undo is gone, nothing highlighted. Nothing happens at 31.0. At 31.6 the end moves by exactly 900 seconds. The press across the change does nothing | Auto |
| R207_quitKeepsItsMeaning | Read Quit when idle and in a block | Spoken name and tooltip match the table | Auto |
| R309_panelKeyboard | In every state, use only arrows, then only Tab and Shift-Tab, then choose each control with Return and with Space. The test records what was chosen | Every enabled control is reached, and gives exactly one action. Disabled ones are skipped. Escape closes | Auto |
| R309_panelNamed | Walk every state through the accessibility tree | Names match the table. The sentence is first and is one item | Auto |
| R309_highlightStays | Highlight `Emergency exit…`, pass a minute, start the exit wait | The same row stays highlighted | Auto |
| R309_panelLightAndDark | Save pictures of every state, light and dark, at normal and 1.5 times text size. Include 100 sites, `720 min left.` and a 247-character site name | Nothing is cut off except that name. At normal size 340 wide and at most 600 high. At 1.5 exactly 510 wide, any height | Auto |
| R309_panelSizes | Read the drawn fonts | Times are smaller than the heading. All sizes match `look.md` | Auto |
| R309_redIsReadable | Compute the contrast of the red row on its card, at rest and highlighted | At least 4.5 to 1 in both modes | Auto |
| R309_oneHighlight | Hover one row, press Down, then move the mouse away | One highlight, then none. Return then does nothing | Auto |
| R309_highlightNeedsEnabled | Highlight `60 min`, then let the room for more time shrink | Nothing is highlighted | Auto |
| R301_panelIsNotAWindow | Open the panel | `app.panels` stays empty | Auto |
| R301_noKeyWatching | Search the source for a watch on keys in other apps, `AXIsProcessTrusted` and `CGEvent` | None | Auto |
| E301, E302, E304 | Installed app, real mouse | As in the evals. No gap under the menu bar | User |
| E309 | Start, add time, add a site and ask for the exit by keyboard, then with VoiceOver | As in the eval | User |

### Existing tests that change

| Test | Change | Why it is not weaker |
| --- | --- | --- |
| Helpers `menu()`, `choose()`, and the `NSMenuItem` extension | Read and press the panel's drawn controls. `choose` still fails if a control is missing or disabled. Separators are no longer listed | They check what is drawn. Separators have no words, and the pictures cover them |
| R301_exactMenus | Idle: `Block 3 sites for`, `25 minutes`, `until 14:26`, `50 minutes`, `until 14:51`, `90 minutes`, `until 15:31`, `Other length…`. Block: `Blocking 3 sites until 14:51. 51 min left.` at the start, `50 min left.` after 31 seconds. With example.com, `Blocking 4 sites until 14:51.` with `50 min left.`, then `49 min left.` Add time's three buttons are in the list itself. Last item `Quit`. End: `Block 4 sites for` | Still an exact full list, now with end times and site count. The submenu line goes because its three titles are in the list. The old Quit words are checked in `R207_quitKeepsItsMeaning` |
| R301_otherMenus | `25 minutes` and so on, `Block 1 site for`, `Quit`, no separators. The two service checks stay | Same states, same strictness |
| R301_matchesCommand, R302_twoClicks, addTime, R303_nothingWithoutConfirming, R303_addDuringBlock, R303_removeDisabled, R304_undoFromMenu, R305_everyStep, `ready()` in AppExit, R306_fromTheApp | Only the word used to choose a time: `50 min` becomes `50 minutes`, and the same for 25 and 90. Add time's `15 min` and `30 min` stay | One word to find a control. No expectation changes |

All other tests stay as they are, including `R301_doesNotWakeService`, `R309_systemColoursOnly` and the `Finish setup…` checks in `R311_everyStep`. The panel must not count in `app.panels`, because several tests expect that to be empty.

## How to build

**Opening.** macOS 27 has a documented way for an icon to open its own window: `NSStatusItem.expandedInterfaceDelegate`. macOS calls `didBegin` to open it and `DidEnd` to close it. Holdfast calls `cancel()` on the session when it closes the panel itself. If real clicks do not behave, the fallback is the button's action on mouse down. Never use both.

| File | Change |
| --- | --- |
| `Model.swift` | `AppState.menu` stays one flat list and the only source of words. Each item says what kind it is |
| `Look.swift`, new | Sizes and system colours of the look. Chunk 12 uses it too |
| `MenuPanel.swift`, new | The window, its rows, the position, the highlight and the update in place |
| `Controller.swift` | The `NSMenu` code goes. `openMenu`, `closeMenu` and `nextLook` come |

- **Window:** borderless, does not activate Holdfast, takes the keyboard, clear with a shadow. It is not a `Panel` and never in `app.panels`.
- **Position:** from the icon's **button**, not its window, which is taller than the bar. The top stays fixed when the height changes.
- **Second click on the icon:** the panel closes itself. The first version waited for macOS to end the session, as its documentation suggests. A manual check found on 28 December 2026 that the panel stayed open, and macOS's log showed why: such a click brings no signal at all. The panel now closes on any press outside it, the icon included. For 0.3 seconds after a press on the icon it does not open, in case macOS answers the same press by opening it.
- **Highlight:** it is the first responder, so there can only be one. One function finds the next control for arrows and Tab.
- **Update in place:** a control is known by its action. Remove controls, do not hide them: hiding the highlighted one moved the highlight to the next row.
- **Half-second guard:** set when controls appear or go away. Checked on mouse up, Return, Space and the VoiceOver press.
- **Colours:** one pair of system backgrounds is not enough, because both are the same white or black. The panel and card use `windowBackgroundColor`, with `tertiarySystemFill` over the panel in light mode and over the card in dark mode.
- **Red:** `systemRed` alone is 3.57 to 1 on the card. With macOS's own `deepPressed` effect it is 6.83 in light mode and 6.92 in dark mode.
- **Permission:** a watch on mouse clicks outside needs none. A watch on keys would. Never add one.

## Accepted limits

- Press, drag to a line and release no longer chooses it. It takes two clicks.
- Typing a letter to jump to a line no longer works.
- A click outside closes the panel and also reaches what is under it.
- In full screen, macOS may hide its bar while the panel is open. A gap may then show.
- Disabled times give no reason, as today.
- The minute can change between reading "until 14:33" and clicking. The end time may then be one minute later.

**Only the user can check:** no visible gap on the real menu bar, a second screen, full screen, an auto-hiding bar, Control-F8, VoiceOver, the Quit tooltip, and typing returning to the earlier app.

## Left to the user to see

A real click starting and ending the panel, the icon staying lit, a click outside, a notch, and a window opening in front of the current app. The engineer could not click for real.
