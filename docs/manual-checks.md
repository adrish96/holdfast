# Checks that need a person

The automatic tests use stand-ins: a pretend Mac, a throwaway Brave and local copies of the sites. These steps check an installed Holdfast on a real Mac. Codes such as *E201* name the test in [evals.md](evals.md).

**Last result:** on 29 December 2026 the maintainer reported that all of these pass on one Mac, with version 0.1.0 and extension 0.3.0. The two-week trial in part 4 was still running.

Do part 1 first. You can stop after any part and go on another day. Write down anything that looks different, and open an issue.

## Part 1: install, about 12 minutes

Run this in the project folder.

**What it does:** installs Holdfast, then proves that you can always end a block, then checks a real block. **Why first:** everything else depends on the way out working.

```bash
scripts/check-install.sh
```

macOS asks for your password twice. The script says what passed. If macOS shows a message about a background item, note its words.

## Part 2: Brave, about 20 minutes

1. Follow the setup window. Note every question that Brave and macOS ask. *(E002, E210, E311)*
2. When you load the extension, check in its details that **Allow access to file URLs** is already on. *(open question from Phase 0)*
3. In setup, turn on notifications. Did macOS ask, and does the end of the practice block show one? *(E306)*
4. Sign in to X and LinkedIn. Start a post and a message without sending them. Open Reddit too, and one other site. Start 25 minutes from the panel.
   - All three switch to the block page. The other tab does not change. *(E201, E007)*
5. Click a link to a blocked site from a search result. It shows the block page. *(E202, B08)* Repeat in a private window if "Allow in Private" is on.
6. Open a blocked site in Safari. It does not load. *(E102)*
7. Open Wikipedia, Netflix and GitHub in Brave. They load. *(E103, E206)*
8. Add `example.com` in **Your list…**. Click the Holdfast button in Brave, then **Allow example.com**. Open it. It is blocked. *(E303, E210)*
9. Choose **Undo adding example.com** within 30 seconds, or remove it after the block. *(E304)*
10. Turn the Holdfast extension off in Brave. Within 10 seconds, **Status…** says what to do. No tab closes. Turn it on again. *(E208, E009)*
11. If you use a Tor window, open one and leave it open through a block. It does not change. *(E205)*

## Part 2b: after the update to extension 0.3.0, about 15 minutes

1. With nothing blocked, run `make install`. Then quit Brave and open it again.
2. Click the Holdfast button in Brave. It says `Nothing is blocked. To block another site, add it in Holdfast.` If it says that Holdfast can't see your list, Brave still runs the old version: go to `brave://extensions` and click the round arrow on Holdfast.
3. Open three LinkedIn profiles in tabs. Start 5 minutes. During the block, type the address of a fourth profile in a new tab.
4. When the block has ended, each tab shows the button **Open the LinkedIn page from before**. Click it. Each tab shows its own profile, and no tab is missing.
5. Add `example.com` in Holdfast. Click the Holdfast button in Brave, then **Allow example.com**. Refuse once, then allow. Each click asks one question. *(E210)*
6. Remove `example.com` in Holdfast and add it again. Click the Holdfast button: it offers **Allow example.com** again. Write down whether Brave asks again. *(E210)*

## Part 2c: after the update to the new look, about 15 minutes

1. With nothing blocked, run `make install`. Then quit Brave and open it again.
2. Click the hand in the menu bar. The panel touches the menu bar, with no gap, and the hand stays lit. Click the hand again: the panel closes and stays closed. *(E301)*
3. Open it and click somewhere else. Open it again and click another menu bar icon. It closes both times.
4. Click in a text field of any app, open the panel, press Escape, and type. The letters go to that field.
5. Open the panel with **Control-F8** and the arrow keys. Choose a time with Return. Then choose **Undo**. *(E302, E304, E309)*
6. If you use a second screen, a full-screen app or an auto-hiding menu bar, open the panel there too.
7. Open **Your list…**. Add `example.com`, choose Undo, then remove it with the keyboard: Tab to the list, arrow keys, Tab, Space. *(E303)*
8. Look at a block page, the ended page and Holdfast's window in Brave. *(E209)* If Brave's button still shows the old picture, click the round arrow on Holdfast in `brave://extensions`, with nothing blocked.
9. Does Holdfast have the white hand on blue in Finder, in Login Items and in a notification? macOS may show the old picture for a while.
10. Once with VoiceOver (Command-F5): the panel, Your list, and the exit sentence. *(E309)*

## Part 2d: after the update to pages under the hand, about 5 minutes

1. With nothing blocked, run `make install`. Status opens under the hand, and the keyboard stays in Terminal.
2. Choose **Your list…**. It opens where the panel was, touches the menu bar, and the hand stays lit. Click in Brave: it closes. *(E303)*
3. In **Status…**, choose **Open setup**, then **Start**. Drag it aside and type in Brave: Setup stays in front. Open the panel with the hand and click the hand again. Type: the letters go to Brave. *(E311)*
4. Open Holdfast from Finder. Status opens under the hand. Press Escape: the app from before is in front again.
5. If you use a second screen, a full-screen app or an auto-hiding menu bar, open **Status…** there too.
6. Once with VoiceOver (Command-F5): open **Your list…** and use the arrow at the top left. *(E309)*

## Part 3: the way out and restarts, about 40 minutes, two restarts

1. Start 50 minutes. Choose **Emergency exit…** and start the wait. After 10 minutes, try to paste the sentence. It is refused. Type it. The block ends. *(E305a, E305b)*
2. Start 25 minutes and ask for the exit. After 5 minutes, restart the Mac. The sites are still blocked, the end time is the same, and the exit needs the full 10 minutes again. *(E105b, E305c)*
3. Start 10 minutes. In System Settings, turn off automatic time and set the clock 2 hours ahead. The block still lasts 10 minutes. Turn automatic time on again. *(E401a)*
4. The same with 25 minutes, but restart after changing the clock. It does not end early. **Turn automatic time on again.** *(E401b)*
5. Start 5 minutes and close the lid for 6. The block has ended when you open it. *(E105c)*
6. Use the panel once with the keyboard only, and once with VoiceOver (Command-F5). *(E309)*

## Part 4: use it

Use Holdfast for two working days, then for two weeks. One line a day is enough: blocks started, exits used, anything wrongly blocked, and one word for the day. *(E405, U05)*

## Optional

- **A second macOS account** (V06c). Holdfast should refuse it. You would have to make the account and delete it afterwards.
- **Turning Holdfast off under Login Items during a block.** The sites then stay blocked until you turn it on again or run the rescue script.
- **A real VPN** (E204c). Start a block with the VPN on. A blocked site stays blocked in Brave, and other sites still open. The maintainer reported on 29 December 2026 that this passes with one VPN.
