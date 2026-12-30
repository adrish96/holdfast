# Chunk 13: the block page, Brave's small window and the icon

The last of three chunks that build the look in `look.md`. A PM agent wrote what it must do and an engineer agent wrote how, on 28 December 2026. This holds the final versions.

## Must do

**Both pages**

1. Keep every word, tab title and link target. Change only size, colour and place.
2. Make line breaks and grey parts with style only. The page's text and the heading's spoken name stay one sentence. Then the existing word tests need no change.
3. Hidden parts stay hidden. A `display` rule on a button or link defeats `hidden` and would show a dead button.
4. Follow light and dark mode, also while open. Contrast is at least 4.5 to 1, and 3 to 1 for headings of 24 or more.
5. Use the Mac's own font and one fixed blue with white text. The focus ring stays visible.
6. Nothing scrolls sideways. Names may break anywhere. The time never breaks.
7. Redraw the heading only when its words change, not every second. Otherwise VoiceOver may lose its place.
8. Load no pictures, fonts or outside addresses. Keep the block page's content policy exactly as it is. Set sizes by class, not by inline style.

**Icon**

9. Draw our own white hand on blue. Do not use Apple's `hand.raised.fill`: Apple's terms do not allow its symbols in app icons.
10. For Brave: `icon-16.png`, `icon-32.png`, `icon-48.png` and `icon-128.png`, directly in `Extension/`. A subfolder would break `R402_updateDuringBlock`, which copies files only.
11. For the app: one `.icns` in `Contents/Resources`, added before signing.
12. In the manifest, add only `icons` and `action.default_icon`.

The hand must be readable at 16 pixels, and macOS must show the app's icon full size, not shrunk inside a grey frame.

## Pages and states

### Block page

Everything sits bottom left. At 1280 × 800 the side margin is 96 and the bottom margin about 88, as in the picture. Both shrink with the window, to no less than 24.

**Heading size:** the smallest of 148, 11.6% of the window's width and 18.5% of its height, but never under 28. This gives 148 at 1280 × 800.

**Long names** make the whole sentence smaller:

| Name | Heading |
| --- | --- |
| Up to 12 characters | Full size |
| 13 to 24 | Half, at least 28 |
| 25 or more | A quarter, at least 28 |

| State | Words in order | Large | Grey | Button or link |
| --- | --- | --- | --- | --- |
| Blocking | `LinkedIn` / `is blocked until` / `14:50.` | All, on three lines | `is blocked until` | None |
| Ended, page available | `The block` / `has ended.` Then the button | Heading, on two lines | None | `Open the LinkedIn page from before`: blue, round ends, 18 semibold, about 52 high, below the heading |
| Ended, page not available, or the button led nowhere | The same heading. Then `Holdfast can't reopen the page from before. You may find it in Brave's History menu.` Then the link | Heading | The note, 18 | `Open LinkedIn`: underlined blue link, 18, below the note. Not a filled button, because it opens the home page and not the user's page |
| Nothing or nonsense after the `#` | `This is Holdfast's block page. There is nothing to show here.` | All, at quarter size | None | None |

- **Narrow window:** same order, smaller heading. The button's text wraps, left aligned.
- **Short window:** the heading shrinks first. If it still does not fit, the page scrolls down from the top of the heading. Nothing may be cut off above.
- At 640 × 400 or larger, with a name of up to 24 characters, nothing needs scrolling. 640 × 400 is also 1280 × 800 at 200% zoom.

### Popup

320 wide in total, padding 20. Today it is about 349, because the padding is added on top.

**Heading: 24 semibold, not 28.** `look.md` says 28 "elsewhere", but the approved picture measures about 24. The picture wins, because this window is narrower. Above 90 characters the sentence is 17.

Order in every state: sentence, "needs your OK", buttons, note, Brave's answer, problems.

| State | Large | Normal, 14 | Grey, 13 | Buttons |
| --- | --- | --- | --- | --- |
| Idle, none waiting | `Nothing is blocked.` | None | `To block another site, add it in Holdfast.` on its own line, by style only | None |
| Idle, some waiting | `Nothing is blocked.` | `example.com needs your OK.` in semibold, then `Without it, a block stops new visits, but open tabs do not switch.` | `Brave will ask if…` under the buttons | `Allow example.com`, one per site |
| Blocking | `Blocking 4 sites until 14:50.` | None | None | None |
| Blocking, some waiting | The same | Semibold part, then `Until then, new visits are blocked, but open tabs do not switch.` | As above | As above |
| After Brave's question | As the state | `example.com is allowed.` or `… is not allowed yet. You can allow it here at any time.` | As the state | The allowed site's button goes |
| Can't see the block, can't see the list, or can't show the block page | As the state | The existing sentence | None | As the state |
| Private windows not covered | As the state | None | The existing sentence. Grey because this user chose it and sees it every time | As the state |

- Buttons are blue, 14 semibold, at least 32 high, left aligned. They are all alike, because no site matters more. A long name wraps, with corners of 16.
- With many sites, only the buttons scroll, as today. If the rest is taller than Brave's 600 limit, the window scrolls down.

## Version and restart

**No new version and no new worker name.** The rule covers the worker and `core.js`, and neither changes. A new version would even fail `R211_workerNameFollowsVersion`, which refuses two versions with the same code. Do not set the icon from the worker, because that would change it.

**Measured:** with the same version and worker and a changed manifest, Brave kept its tabs and the block. After a restart it ran the worker, kept all access and showed the icon. This was an extension loaded from the command line. One loaded by hand, as a normal install is, was not tested.

| Part | When the user sees it |
| --- | --- |
| Block page | On the next block page. One that is already open changes when reloaded |
| Popup | At its next opening, or after a Brave restart at the latest. Check |
| Icon in Brave | After quitting and opening Brave, when it suits them |
| App icon | After the install. macOS may show the old one in notifications for a while |

The user runs `make install`. A restart of Brave is needed only for the icon. If the button still shows the old picture, use the reload arrow in `brave://extensions`, with nothing blocked.

## Tests

| Test | Steps | Expected | Kind |
| --- | --- | --- | --- |
| R209_blockPageLook | Every state at 1280 × 800, light and dark. Save pictures | Heading 148 semibold, or 37 for the "nothing" state. Left edge at 96. The three parts start at 268, 416 and 564. Only `is blocked until` is grey in the heading. Exact words | Auto |
| R209_fitsEveryWindow | Every state at 1280 × 800, 1728 × 1000, 640 × 400, 500 × 700, 1000 × 300 and 320 × 256. Names: `X`, `LinkedIn`, `example.com`, 24 characters, 24 wide letters, 253 characters | No sideways scroll. The top of the heading can be reached. Time on one line. Heading at least 28. No scrolling at 640 × 400 or larger with names up to 24 characters | Auto |
| R209_headingIsOneSentence | Read the accessibility tree. Keep the parts of the heading and wait 3 seconds. Then make the block longer | One heading with the whole sentence. Each part is still in the page after 3 seconds. The new time shows within 2 seconds | Auto |
| R210_popupLook | Every popup row, light and dark. Save pictures | 320 wide. Sizes and greys as in the table. Hidden parts take no space. Exact words | Auto |
| R210_popupLongNames | The real window under the button, with and without scroll bars that always show. Three names of 243 characters, blocking and waiting | 320 wide. No sideways scroll. Every button and line can be reached | Auto |
| R309_pagesReadable | Compute the contrast of each text, button and focus ring, light and dark | At least 4.5 to 1. Headings and rings at least 3 to 1 | Auto |
| R309_popupKeyboard | Real Tab key to a button, wait 3 seconds, real Return | The ring shows, the focus stays, one question is asked | Auto |
| P03_onlyIconsAdded | Compare the manifest with the full expected content. Read the block page's policy and all styles | Only the two icon entries are new. The policy is the same. No inline style, `url(`, `@import` or `@font-face` | Auto |
| R402_newLookSameWorker | Start with today's manifest and pages. In a block, replace the files, open the popup and a blocked site, then restart Brave | Tabs stay. The site stays blocked. After the restart the worker runs, access is the same and Brave lists the icon | Auto |
| R111_iconFiles | Read the parts, sizes and colours of each picture, also inside the `.icns`. Change one byte of it in a copy of the signed app | Only `IHDR`, `sRGB`, `IDAT` and `IEND`. Right sizes, blue with a white hand, clear corners. The changed copy fails the signature check | Auto |
| R402_iconUpdateFails | Update an installed app that has no icon, and stop the installer after each of its 37 steps. Then uninstall | Every file and folder is as before, or the new version is whole. Valid signature. Nothing is left after uninstalling | Auto |
| E209 | In an everyday Brave: block page, ended page and popup, light and dark, at 100% and 200% zoom | Matches the pictures. Nothing cut off | User |
| E309 | Reach the block page's button and the popup's Allow button by keyboard, then with VoiceOver | Each sentence is read once, and both buttons work | User |
| R111_iconSeen | Look at Brave's toolbar, Finder, Login Items and a notification | White hand on blue, no grey frame | User |

### Existing tests that change

| Test | Change | Why it is not weaker |
| --- | --- | --- |
| `R111_stagedInstall` | The expected files gain the four PNGs, the `.icns` and `Contents/Resources` | Still an exact comparison, with more in it |
| `V03c_manifestSame` | Checks the icon entries by name, then compares the rest with version 0.1.0 as before | The manifest is still compared in full |
| `R111_stoppedAnywhere`, `R402_interruptedUpdate` | 37 steps instead of 32, one for each new file | More places to stop at |
| `B05_killedFiveTimes` | Tries each kill until it lands. In the instant that launchd starts a program, a signal can be refused. Then the test waited for a restart that nobody had caused. macOS's log showed that the service was back after 10 seconds | Still five kills that must land, each within 15 seconds |

**Added after security review 5:** `R111_putBackTwice`, `R111_putBackInBlock`, `R111_oldFilesComeBack` and, for chunk 12, `R305_noWayAroundTyping`.

**Order of the tests:** the installer's tests run after all others. They make hundreds of pretend installs, and other tests measure speed.

## How to build

- **Heading:** each part is an inline block of full width. That breaks the line by style only, so the text and the spoken name stay one sentence. It is drawn again only when its words change.
- **Dark mode:** the link is a lighter blue, because the fixed blue is too dark on near black. Buttons keep it with white text.
- **Fixed on the way:** the small window was one pixel too narrow for its content and scrolled sideways.
- **Icon:** `scripts/icon.swift` draws our own hand. Its output is in the repository, so a build never draws. It writes the `.icns` itself, because Apple's `iconutil` adds camera data.
- **Installer:** `install.sh` and `uninstall.sh` know the new folder `Contents/Resources`. A failed update now removes every folder it made, also when an older version is installed. Otherwise an empty folder would stay, and the old uninstaller would stop there. It uses only `rmdir`, on folders that this run made. This needs a security review (P13).

## Accepted limits

- The blue is fixed in Brave. It does not follow the user's accent colour, so that its contrast is certain.
- Zooming in does not always enlarge the large heading, because it follows the window. Notes, buttons and links do grow.
- A name with many wide letters may break in the middle.
- The block page's tab keeps Brave's default file icon. The approved design shows none, and the policy allows no pictures.
- Block pages opened before the install keep the old look until reloaded.
- For a moment during an install, a page may load with old and new files mixed. A reload fixes it.
- Brave's own error still shows briefly before the block page, as in chunk 10.

