# Chunk 10: a tab gets its page back after a block

It answers a report of 27 December 2026: after a block, a tab that held a LinkedIn profile offered only LinkedIn's home page.

## What the user gets

When a block ends, each tab on the block page has one button that takes it back to its own page, such as the LinkedIn profile it held. This also works for a page first opened during the block, and after Brave was closed and opened again. Nothing loads until the user clicks. If Holdfast can't bring a page back, the block page says so and says where to look.

The page loads again, so unsent text is not kept, as today.

## Must do

1. After the end, one click takes the tab back to the last page of that site it showed or tried to open. Each tab gets its own page (R209).
2. Nothing loads by itself when a block ends. Twenty tabs would otherwise all call LinkedIn at once. One click loads one page, in the same tab.
3. This works however the page got there: open before the block, typed, by a link or by a web redirect (R202). It also works after the block was made longer, after it ended early or on time, and after Brave, the worker or the helper restarted.
4. Pressing Back, Reload or Stop during a block shows nothing of the site and does not lose the page (R202).
5. If the click comes while a block is running, the tab returns to the block page with the right end time, and the page is still not lost (R201, R202).
6. Offer the button only when the extension moved this tab from an address of the site. Otherwise show the "can't reopen" words. If a click leads nowhere, show those words too. There is never a dead button.
7. Holdfast keeps no page address, in memory or on disk. Only Brave's own tab history holds it, as for any tab. The block page's address gains one plain mark that says "this tab can go back", and nothing about the page (P02, P03).
8. A blocked visit may show Brave's own "blocked" error before the block page, for less than 1 second. It never shows anything from the site, and no request reaches the site (R202).
9. No new permission, site or stored field. In the manifest only the version and the worker's file name change (P03).
10. Old and new parts work together until Brave restarts. When the new extension starts, even in the middle of a block, the old rules are replaced within 2 seconds. Sites stay blocked throughout. `hop.html` stays installed (R402).
11. An update takes effect the next time the user opens Brave, as R211 promises. No tab is closed or added (R211).
12. The button works by keyboard and VoiceOver, in light and dark mode (R309).

### Exact words

`LinkedIn` stands for the site's name. For an added site it is `example.com`.

| Block page | Title | Text |
| --- | --- | --- |
| Blocking | `Blocked until 14:50` | Not changed: `LinkedIn is blocked until 14:50.` |
| Ended, the page is available | `The block has ended` | `The block has ended.` and the button `Open the LinkedIn page from before` |
| Ended, the page is not available | `The block has ended` | `The block has ended.` Then `Holdfast can't reopen the page from before. You may find it in Brave's History menu.` and the link `Open LinkedIn` (`https://linkedin.com/`) |
| Nothing or nonsense after the `#` | `Holdfast` | Not changed: `This is Holdfast's block page. There is nothing to show here.` |

The button does not say "your LinkedIn page", because that could mean the user's own profile. An unknown value for the mark counts as no mark.

## How to build

"Verified" means run on 27 December 2026 in a throwaway headless Brave, mostly one or two runs each.

**The cause.** The redirect rule replaced the site's address in the tab's history with the stop page. A `block` rule does not: Brave shows its own error under the site's address, which stays in the tab's history. So Holdfast has nothing to remember.

**`core.js`:** `pageAddress(site, end, back)` adds `&back=1`. `rulesFor(sites)` always blocks. `isStopPage` stays for rules of the old version.

**The worker**

- When it starts with a saved block, it writes the rules again. This replaces redirect rules of the old version.
- `switchTab(id, site, back)`: `back` is true from a site's address and false from the stop page. It decides both the unloading and the mark. After unloading, look at the tab again: if it is no longer on a blocked site, stop.
- `moved` also holds `back` and `end`, so a page that already shows this end is left alone.
- `cameBack`: news of a site's address in a tab that is being switched means that the user pressed Back in that moment. Try again, and look once more afterwards.
- When a block ends, a visit stopped a moment earlier would stay on Brave's error. `dropRules` notes which sites and when, and such a tab is loaded again once.

**The block page**

- The button calls `history.go(-(navigation.currentEntry.index + 1))`: the entry before the first block page in this tab. If the page is not being left after 2 seconds, there is nothing behind it. Never open the home page by a timer, because that would cancel a slow return.
- It takes a new end time in place of the old one (`navigate` event, then `replaceState`). Brave keeps 50 entries per tab and first drops pages left without a click, which is exactly the page we need.

**A new file name and a new version, together.** After an update, Brave keeps running the worker it had, even after three restarts:

| Change | After a restart of Brave |
| --- | --- |
| Version only | The old worker |
| File name only | **No worker at all** |
| Both | The new worker, also in the same block |

So the worker is called `worker-<version>.js`, and a test compares both names with a record of the code (`Tests/Fixtures/extension.json`). This was verified with an extension loaded from the command line. An extension loaded by hand, as a normal install is, was not tested.

## Verified

- Back and Forward pressed quickly, 9 patterns at 6 speeds: 54 of 54 kept the address and none was stuck.
- A tab with 50 history entries, a duplicated tab, a click during a second block, a restart in the block and after it, a site that takes 2.5 s to answer: all return to the right page.
- Tabs opened around the end of a block: 27 of 84 stayed on Brave's error without `dropRules`, 0 of 154 with it.
- Unloading is still needed. Without it, Back showed real content for up to 16 ms.

## Tests

Auto tests use the throwaway Brave, the real helper and the stand-in sites. "Goes back" means that a real click on the button leads to the exact address, in the same tab, and that the site's own page is there. Tabs are counted before and after. Every test of earlier chunks must still pass, with the changes named below.

| Test | What it does | Passes when | Kind |
| --- | --- | --- | --- |
| R209_eachTabGoesBack | Five different LinkedIn profiles, one reached by moving inside the page, one Reddit page and one X page. Run a block, then click in each | Each tab goes back to its own address | Auto |
| R209_openedDuringBlock | Open a page by typing, link, new window, web redirect and `http://`. Also type a second LinkedIn page in a tab that held a profile | Each goes back to the address it tried | Auto |
| R209_nothingLoadsByItself | Let a block end with 20 tabs on the block page. Wait, then click in one | No page request reaches a site before the click. After it, exactly one page is requested | Auto |
| R209_backAfterLonger | Make a block longer three times, then end it. Repeat in a tab with 50 history entries | Each tab goes back in one click | Auto |
| R209_backAfterEveryEnd | End a block early by deleting `current.json`, on time with the file left in place, and with the helper gone | The button appears within 2 seconds of an early end, and as in R207 for the others. Each tab goes back. **Undo and the emergency exit are one case here:** the extension only sees `current.json` disappear early | Auto |
| R209_backAfterBraveRestart | Restart Brave with its tabs restored, during the block and after the end, with one tab open before the block and one typed in it | All go back | Auto |
| R209_missedNewEnd | Restart Brave in a block, make the block longer, and click once the old end time has passed | The block page returns with the new time, then goes back after the real end | Auto |
| R209_partsRestart | Restart the worker, then kill the helper. Open one more page after each. End the block | All tabs go back | Auto |
| R202_backKeepsThePage | Press Back, Reload and Stop many times during a block, in a tab open before it and in a typed one | Nothing of the site is seen or requested. Both tabs go back | Auto |
| R209_secondBlock | Let a block end and click nothing. Start a second block, click, then let it end and click again | The first click shows the block page with the new time, and no request reaches the site. The second goes back | Auto |
| R202_noVisitIsStuck | Open pages just before a block ends, and just after | None stays on Brave's error | Auto |
| R209_leftTabIsNotPulledBack | Press Back in a block. When the block page is there again, press Back a second time, at once or up to 0.4 seconds later, so that the tab shows an unrelated page. End the block. Added after the security check | The unrelated page stays | Auto |
| R209_noDeadButton | Open a block page address with the mark in a new tab. Start a block while a page is still loading. Marks of `2`, `<img src=x>` and 5,000 characters | New tab and odd marks: the "can't reopen" words. Slow page: it goes back. Nothing runs | Auto |
| R209_wordsAfterTheEnd | Every row of the table. Reach and press the button by keyboard | Exact words | Auto |
| P03_noAddressKept | `CANARY7291` in the address of a tab open before the block, a typed page and a link | It is not in the extension's storage, its rules, any message to the helper, `status.json`, `counts.json` or a block page address | Auto |
| R402_updateDuringBlock | Start a block with the extension of version 0.1.0 (`Tests/Fixtures/extension-0.1.0`). Replace all files, open a page, restart Brave in the same block, open another page, then end the block | Every visit is blocked. No redirect rule is left 2 seconds after the new worker starts. Pages opened after that go back. Tabs moved by the old extension show the "can't reopen" words | Auto |
| R211_workerNameFollowsVersion | Compare the worker's file name, the manifest's version and the record of the code | They agree. Changed code needs a new version and a new name | Auto |
| R209_inYourBrave | Open three LinkedIn profiles and start 5 minutes. Type a fourth profile's address. After the end, click in each tab | Each tab shows its own profile. No tab is missing | User |

**Earlier tests that change**

| Test | Change | Why it is not weaker |
| --- | --- | --- |
| `R209_pageFollowsTheBlock` | Expects the button after the end | Same time limits |
| `R209_addressIsOnlyText` | An address without the mark expects the "can't reopen" words | Every nonsense row stays, and odd marks are added |
| Tests that follow a tab by its target | Every visit now unloads the tab, which gives it a new target. `lib.mjs` finds it by its history | It is the same tab |
| `opens` in `life.test.mjs` | "Open" needs the site's own text, because Brave's error has the site's address | Stricter |
| `R202_backShowsNothing` | Reads every page all the time, not one session | Stricter |
| `V03b…P03_noAddressLeaks` | The visit comes 2 seconds after the start | See the first accepted limit |
| `V03c_manifest`, `R402_mixedVersions` | The new file name and version | Same checks |

## Accepted limits

- **Visits in the first 1.5 seconds of a block are not counted** (R310). A new visit now looks like a tab that was already open. They are blocked all the same.
- **A block page that Brave restored after a restart keeps its old time** if the block then ends early. The button appears at the old time. This gap exists today.
- **A page opened in the first second after a block loads twice.** Otherwise a visit that was stopped a moment earlier stays on Brave's error.
- **Clicking a blocked link unloads the tab.** Going back to the page that had the link loads it again. Brave restores plain form fields, but text that a web editor keeps only in its script is lost. Unloading is needed so that Back shows nothing of a blocked site.
- **Back pressed twice, before the block page is there again,** which takes about 0.1 s and longer on a busy Mac. If the tab then shows an unrelated page, a new end time or the end of the block still changes it to the block page. The extension cannot see the address of other pages, so it cannot tell. Version 0.1.0 did this at almost every speed.
- **An ended block page that is opened from Brave's History or a bookmark** goes back to whatever that tab showed before.
- **In the first seconds after the end,** if the service is late, a click on the button leads to the block page again. The page is not lost.
- **The first page of a Brave that was closed in a block** can be asked for before Brave has read the extension's rules. Seen in 1 of 15 starts on a very busy Mac, with version 0.1.0 as well. The site was not seen on screen, and in real use the hosts file blocks the visit too.
- **A tab that shows one page of a site while it loads another** goes back to the page it showed.
- **Pages from blocks run by the old extension** get the "can't reopen" words. Holding Brave's Back button may still list the page.
- **A page first opened during a block and then closed** is no longer in Brave's History, because it never loaded.
- **A page sent by a form:** Brave shows its own question at the right address. `view-source:` shows Brave's error with no block page.
- With file access off there is no block page, as today.

## Out of scope

Unsent text and the place on the page, telling the tabs apart by title, Safari, Tor, and any change to the service, helper, popup or menu bar app.
