# Chunk 12: every window in the new look

The second of three chunks that build the look in `look.md`. A PM agent wrote what it must do and an engineer agent wrote how, on 28 December 2026, and built the three risky parts first. This holds the final versions. "Large" means 28 semibold.

## Must do

**Look**
1. Windows are 440 wide with a clear title bar and no visible title. The title stays set for VoiceOver and macOS. Sizes, cards and buttons follow `look.md`.
2. Each state has one large text, first and top left. It is its own text item. Where today's text runs on, split it after the first sentence ("until then." and so on go to 15). No word changes.
3. At most one filled button per window. A red-worded button comes last in its row. All other buttons keep today's order.
4. Show no colour alone: marks also differ in shape, wrong letters are also underlined, and keyboard focus is visible on every custom button and row.
5. No window is higher than the usable screen. If it would be, the text scrolls and the bottom buttons stay in sight.
6. The top edge stays put when the height changes, unless the bottom would leave the screen. Then the window moves up just enough.

**Behaviour**
7. When only words change, keep the keyboard place. Today Status rebuilds each minute in a block and jumps to its first control.
8. In Your list, typed text survives every refresh: a block starting or ending, or a site added from Terminal.
9. Buttons in Your list ignore presses for half a second from the press, again when the answer arrives, and when Undo appears or goes. Otherwise a double click on Remove could take two sites, or one on Add could hit Undo. Typing is never ignored.
10. The emergency exit sentence stays typed-only. `R305_typedSentenceOnly` must pass unchanged.
11. Opening any window while idle still sends nothing to the service.
12. Setup's practice step must move on once a site is added to an empty list. From reading `facts`, it does not notice today when Brave is not connected.
13. The Add window goes. No ability goes with it.
14. Long text can be read with the keyboard: arrows, Page Up, Page Down, Home and End move it.
15. No other program can fill in the exit sentence, whichever control has the keyboard.
16. Small grey words have a contrast of at least 4.5 to 1. macOS's own grey has 3.9 in light mode, so it is used for large words only.

## Windows

Kept from today: Escape and the red button close every window. Space presses the focused button. Focus starts in the first field, or on the first button. "Main" means filled, and Return presses it. "None" means Return does nothing.

### Your list

| Part, in reading order | Words |
| --- | --- |
| Large | `3 sites are on your list.` / `1 site is on your list.` / `Your list is empty.` |
| Card, one row per site | Name, then its addresses in grey: `X` `x.com, twitter.com`. If both are the same, once: `example.com`. No card when empty |
| Current row only | `Remove`, spoken `Remove Reddit` |
| After adding | `Added example.com. One more step in Brave: click the Holdfast button and allow example.com. Until then, new visits are blocked, but open tabs do not switch.` or `Added example.com.` |
| For 30 seconds after adding | `Undo adding example.com` |
| In a block | `You can remove sites when the block ends at 14:51.` |
| Label, 15 semibold | `Paste an address or type a site` (no full stop, as pictured) |
| Field | Placeholder `example.com`, spoken `Address or site` |
| Note under the field | Today's suggestion, refusal or "already on your list" words |
| Main | `Add`, disabled, then `Add youtube.com` |

- **`Add a site…`** in the panel and in setup opens this window, in front, with the field focused. `Your list…` does the same. If it is already open, it comes forward with its typed text kept.
- **Adding:** Return or the button. The window stays open. The row appears and is scrolled into view, the field empties and keeps focus.
- **The "Added" message** sits apart from the field's note, so typing the next address does not wipe the Brave warning. It goes on the next add, on undo, when that site is removed, or on closing.
- **Undo** uses today's action and today's 30 seconds. It also stays in the panel. After it, the row and message go.
- **Removing:** pointing at a row, or Up and Down in the list, makes it current. Tab goes from the list to its Remove. One click or Space removes, with no question, as today. Afterwards no row is current. If Remove had the keyboard, it goes to the list, or to the field if the list is now empty. Otherwise it stays where it was.
- **In a block** the current row still shows Remove, disabled.
- **Problems** with removing or undoing show under the card. Problems with adding show under the field.
- **Long lists:** more than 6 rows scroll inside the card, which then shows six and a half. The field stays in sight. The limit is 200 sites.
- **Long names** are shortened in the middle, with the full name in the tooltip and spoken name.

### Status

| State | Large | Then |
| --- | --- | --- |
| Idle | `Nothing is blocked.` + grey `3 sites are on your list.` | Rows |
| Block | `Blocking X, Reddit and LinkedIn until 14:51.` + grey `42 min left.` (4 or more: `4 sites`) | Trouble row if any, then rows |
| Ending | `The block has ended, but the hosts file could not be cleaned.` | `Holdfast is still trying. To fix it now, run: …` at 15, then rows |

The idle and block sentences stay one text item each, in two colours.

Rows: a mark, the name at 15 semibold, the rest at 13 with a capital first letter. The spoken row is today's full line.

| Row | Mark |
| --- | --- |
| `Brave` `Fully covered.` | Tick |
| `Brave` or `Brave, private windows` `Needs attention. …` | Triangle |
| `Needs attention` `The service is not running, …` (and the two others) | Triangle |
| `Safari` and other browsers `Basic cover only. …` | Half circle |
| `Brave` `Not open. Holdfast checks it when you open it.` | Empty circle |
| `Brave's Tor windows` `Not covered.` | Empty circle |

Second card: `Notifications` with its switch, today's macOS refusal text under it when it applies, then `Count blocked visits` with its switch. Buttons: `Open setup`, `Blocked visits…`. Main: none.

### Emergency exit

| Step | Large | Then | Buttons | Main |
| --- | --- | --- | --- | --- |
| Start | `You can end this block in 10 minutes.` | `Sites stay blocked until then.` | `Keep blocking`, `Start the wait` (red) | None |
| Too late | `This block ends by itself at 14:12, before a 10-minute wait would be over.` | None | `Keep blocking` | Keep blocking |
| Waiting | `You can end this block in 7 min.` | `Sites stay blocked until then. You can close this window.` | `Cancel the exit`, `Close` | None |
| Ready | The sentence, in the field | See below | `Cancel the exit`, `End the block` (red) | None, see below |
| Done | `The block has ended.` | None | `Done` | Done |

**Ready, in order:** `Type this sentence.` (13, grey), the field, the note when there is one, `There is no hurry. This stays ready until the block ends.`, the buttons.

- The field shows the whole sentence large and grey. Correct letters turn dark in place, and no word moves while every letter is right.
- From the first wrong letter, typed letters are red and underlined. The grey part then shows what should come next. So dark plus grey always spells the whole sentence.
- Leading spaces, and spaces after the full stop, do not count as wrong. They are accepted today.
- The grey is only drawn. It is never in the field's value, cannot be selected, and Tab does not complete it.
- The field's spoken name stays `Type the sentence: I am choosing to stop working now.` Its value is only what was typed.
- `End the block` stays enabled, as today, and a mismatch gives today's note. Return works only once the sentence matches.

### Other windows

| Window, state | Large | Then, in order | Main |
| --- | --- | --- | --- |
| Other length | `Block 3 sites for how long?` | hours and minutes fields, `From 1 minute to 12 hours.` or the problem, `Start`, `Cancel` | Start, once the length is valid |
| Message | First sentence of the message | The rest at 15, `Done` | Done |
| Blocked visits | `Blocked visits in the last 30 days.` (new, because the title no longer shows) | Card with `Day`, `Site`, `Visits`, scrolling after 6 rows; today's note; `Delete all counts…`, `Close` | None |
| None counted | `No blocked visits counted.` | The same buttons, Delete disabled | None |
| Counting off | `Counting is off.` | `Older counts stay until you delete them.`, then the card, or `No blocked visits counted.` | None |
| Delete question | `Delete all counts?` | `This can't be undone.`, `Cancel`, `Delete` (red). The card returns after Cancel | None |
| Help | `Using Holdfast` | Its lines; the other two titles at 15 semibold, their lines at 13 in text colour; `Done` | Done |

### Setup

Main actions sit in one row. `Back` and `Skip this step` sit in a quieter row below, as today.

| Step | Large | Then | Main |
| --- | --- | --- | --- |
| Hello | `Holdfast blocks distracting sites for a time you set.` | `Setup takes about five minutes. Nothing you do here leaves this Mac.` No Back or Skip | Start |
| Brave | `Add Holdfast to Brave.` | `This lets it switch open tabs to a block page.`; steps 1 to 3 in a card; both copy buttons; today's note. When connected: `Brave is connected.` | Next, only when connected |
| Details | `Cover private windows too.` | Today's text | Next |
| Sites | `Allow the sites you added.` | Today's one line, also for "needs attention" | Next |
| Notices | `Holdfast can tell you when five minutes are left, when a block ends, and when it may be time for a break.` | `macOS will ask if that is all right.`; `Turn on notifications`, `No thanks` | Turn on notifications |
| Practice, ready | `Try it.` | `This blocks X, Reddit and LinkedIn for 2 minutes. …` | Start the practice block, then Next |
| Practice, running | `Blocking until 14:03.` | Rows as in Status | Next |
| Practice, other block | Today's sentence, all large | None | Next |
| Practice, empty list | `Your list is empty.` | `Add a site first.`, `Add a site…` | Add a site… |
| Finished, all covered | `You are set.` | `To start a block, click …`; `Done`, `Back` | Done |
| Finished, not all | `Holdfast works, but Brave is not fully covered yet.` | Rows, `You can come back to this: …`; `Done`, `Back` | Done |

If the practice block cannot start, the reason shows above the buttons.

## Tests

| Test | Steps | Expected | Kind |
| --- | --- | --- | --- |
| R303_addOpensList | Choose `Add a site…`, then `Your list…`, idle and in a block. Type half an address in between | One window, field focused, text kept, 0 requests when idle | Auto |
| R303_listWords | 0, 1, 3 and 200 sites, idle and in a block | Exact words. Rows match the list. Field and Add are inside the window | Auto |
| R303_addTwice | Add example.com, type a second address, add it | Both on the list. The Brave warning stays while typing. The field is empty and focused after each | Auto |
| R303_typedTextStays | Type half an address. Start and end a block, and add a site from the command | Text, cursor and focus unchanged | Auto |
| R303_doubleClickRemove | Press Remove twice at the same place, then again after 0.6 s with a row made current | One site gone, then two | Auto |
| R303_doubleClickAdd | Press Add, then at once `Undo adding…` | The site stays. After 0.6 s Undo works | Auto |
| R303_removeByKeyboard | Tab, arrows and Space only | The chosen site goes. A second Space does nothing | Auto |
| R303_rowNames | A pack, a plain site and a 247-character name | Spoken names and tooltip are complete | Auto |
| R304_undoInList | Add when idle and in a block. Undo at 10 s. Add again and look at 31 s | List and hosts file as before. At 31 s the button is gone and the message stays | Auto |
| R305_sentenceColours | Type nothing; `I am cho`; `I am chosing`; `i`; two leading spaces; the whole sentence plus a space; then delete back | Dark, red and grey parts are exact. Dark plus grey is always the whole sentence | Auto |
| R305_greyIsNotTyped | Before and while typing, read the editor, the field's value and its spoken value. Press Tab. Select all and copy | Only typed letters are ever there | Auto |
| R305_wordsDoNotMove | Type the sentence letter by letter. Compare where each letter stands in the editor with where it stands in the whole sentence | Never more than 1.5 points apart. The height never changes | Auto |
| R305_returnOnlyWhenRight | Press Return in every step and after each typed letter | It ends the block only on the full sentence, and starts or cancels nothing | Auto |
| R307_marks | Every row kind | The mark matches the table. A tick appears only for `Fully covered.` | Auto |
| R307_spokenRows | Every row kind | The spoken row equals the line today's app shows | Auto |
| R307_troubleRows | Service gone, hosts file not blocking, cannot save, ending | Exact words, triangle, in place | Auto |
| R310_deleteIsDeliberate | Press Space twice, then Return, on `Delete all counts…` | Counts are still there | Auto |
| R311_emptyListMovesOn | At practice with an empty list and Brave closed, add a site | The step changes to `Try it.` | Auto |
| R309_windowSizes | Read fonts, widths and buttons in every state | They match `look.md`. One large text each, first. At most one filled button. The bottom buttons are not in the part that scrolls | Auto |
| R309_returnMatchesTable | Read what Return does in every state | It matches section 2 | Auto |
| R309_fitsTheScreen | Pretend the screen is 600 high. Open Help, Status with 8 browsers, a list and a message. In Help press Down, Page Down, End and Home | At most 600 high. Each control scrolls into view. Bottom buttons are in sight. The keys move the text | Auto |
| R309_keyboardStays | Focus `Blocked visits…` in Status during a block, then pass a minute. Do the same in setup | Same control focused, top edge unmoved | Auto |
| R309_windowContrast | Compute the contrast from the colours, not from pictures: red, grey and marks on card and ground, both modes, with the default accent colour | Text at least 4.5 to 1. Large grey text and marks at least 3 to 1 | Auto |
| R305_onlyTheEditorCounts | Set the value on the field and on its cell, with and without the keyboard there | Nothing counts as typed. `End the block` does nothing | Auto |
| R303_mouseMovesRow | Focus Remove, move the mouse to another row, press Space | Nothing is removed | Auto |
| E303, E304, E305b, E307, E311 | Installed app | As in the evals | User |
| E309 | Every window by keyboard, then VoiceOver, light and dark | As in the eval | User |

If macOS's own grey misses 4.5 to 1 at 13, report it. Do not lower the number quietly.

**How the tests press keys.** In a window that is not shown, macOS does nothing with Tab, Space on a button, or Return. So the tests make the call that macOS makes for them. Real keys belong to E309.

### Existing tests that change

Helper `words`: reads one browser row as `Name: Detail`, from the two drawn texts. It skips site rows, which get their own helper. "Split" means one expected string becomes two, with the same characters and an exact match.

| Test | Change | Why it is not weaker |
| --- | --- | --- |
| R301_otherMenus, R304_undoFromMenu | Message split after the first sentence | Same words, exact |
| R303_nothingWithoutConfirming | `ListPanel`. First words: `3 sites are on your list.`, `You can remove sites when the block ends at 14:51.`, `Paste an address or type a site`, `Add`. With YouTube, the suggestion line and `Add youtube.com`. `press("Cancel")` becomes Escape | Still a full exact list. Nothing changes without confirming |
| R303_addDuringBlock | `ListPanel`. Words: `4 sites are on your list.`, the same long "Added" text, `Undo adding example.com`, the remove note, the label, `Add` | The warning is still checked in full. Undo from the panel stays |
| R303_removeDisabled | Only the row reading: `X` and `x.com, twitter.com` instead of `X (x.com, twitter.com)` | Same facts. All remove checks stay |
| R305_everyStep | Start and waiting split. Start's buttons are `Keep blocking`, `Start the wait`. Ready is `Type this sentence.`, the "no hurry" line, `Cancel the exit`, `End the block`, plus a check of the drawn sentence | Order follows the approved picture. The sentence is still checked |
| R307_everyState | A capital after the browser name. Tor is `Brave's Tor windows: Not covered.` | All combinations stay. Today's lines are checked in `R307_spokenRows` |
| R310_window | "Counting is off" and the delete question split | Same words |
| R311_everyStep | Hello, Brave, notices, `Try it.` and `You are set.` split. `Brave: Fully covered.` | Same words and order |
| R311_skippingEverything | `desk.app.browserRows` becomes the rows written out | Stronger: the words no longer come from the app |
| R311_practiceBlock | The empty-list text split | Same words |
| AppAccess.everyPanel | `AddPanel` becomes `ListPanel`. Add these states: list empty, list with a site just added, exit half typed, exit with a wrong letter, exit too late, exit done, counts question, status in a block with trouble | More states are checked |

All others stay as they are, above all `R305_typedSentenceOnly`, `R301_doesNotWakeService`, `R302_twoClicks`, `R302_customLimits`, `R305_endsFirst`, `R307_switches`, `R208_wordsForSites`, `R404_namesEveryLimit`, `R309_everyControlNamed`, `R309_escapeCloses`, `R309_lightAndDark` and `R309_systemColoursOnly`.

| R309_everyControlNamed | Reads `spokenName`, from the control's cell | VoiceOver meets the cell. The old check passed for controls whose cell had no name |
| R309_lightAndDark | Takes out the second copy of each label for the picture | macOS draws labels twice in such pictures, which made grey look darker than on the screen. The checks stay |

## How to build

`Panel` stays the only framework. Its middle scrolls and its bottom buttons do not.

| File | What it holds |
| --- | --- |
| `Pieces.swift`, new | The round button, card, row, frame around a field, marks |
| `Panel.swift` | `sentence`, `card`, `line`, `box`, `buttons`, `rest` (the half second), `fit`. `rebuild` gives the keyboard back to the control with the same name |
| `ListPanel.swift`, new | The list and the field that adds a site |
| `ExitPanel.swift`, new, and `SentenceField.swift` | The exit. `TypedOnlyEditor` keeps what came from key presses and throws out any other text. This was added after security review 5 |

- **Buttons:** filled exactly when Return presses it, so the picture and the keyboard cannot disagree. macOS's own round buttons come in other heights.
- **The grey sentence** is drawn by the field behind the editor. It is never in the editor, the value or a selection.
- **A hole, now closed.** Other programs meet a field's cell and not the field. While another control had the keyboard, one could set the cell's value to the whole sentence, and `End the block` accepted it. Now only what was typed with keys counts.
- **List:** one table, and one Remove button that follows the current row.

## Accepted limits

- Remove shows only on the current row. Someone may need to point at a row to find it.
- The notices step has a large text of about five lines, because today's words are kept.
- Help's large text is a heading, not a sentence. Help shares its words with `holdfast help limits`.
- "Not open" and "Not covered" share the empty circle. The words tell them apart.
- With private windows left off, that row stays a triangle and setup never says `You are set.`
- "One more step in Brave" does not vanish by itself once Brave allows the site, as today.
- VoiceOver does not announce a wrong letter as it is typed. It reads the note after `End the block`, as today.
- Contrast of white words on the user's own accent colour is macOS's choice.

- The half second ignores presses without saying so.
- Grey and typed letters are laid out by two parts of macOS. They match today. A test compares them.
- In tests, switches look grey although they are on, because the window is not in front.
