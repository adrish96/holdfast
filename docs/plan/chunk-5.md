# Chunk 5: Brave helper, extension and block page

PM half. The engineer half is still to be added.

## What the user gets

In Brave, open tabs on blocked sites switch to a calm block page within 2 seconds, and a VPN makes no difference. No tab ever closes. If the extension is off or a site is not allowed yet, the hosts file still blocks new visits, and `holdfast status` says what to fix. Safari keeps its basic cover.

## Must do

1. Switch every open tab on a blocked site within 2 seconds, in normal and private windows. If a "Leave site?" warning holds a tab, unload it and switch it again (R201).
2. Send new visits to the block page with nothing from the site shown, for every page and subdomain, however the visit starts (R202, R203). This must hold with a proxy, a VPN or secure DNS (R204).
3. Leave similar names, embedded posts and Tor windows alone (R205, R206).
4. End by what `current.json` says. Only if it is still there 3 seconds after the end time does the extension end by itself. This gives the service time to move the end after a clock change, and never locks the user out (R207, R401).
5. Pass on the block through `holdfast-bridge`, which can only read it. It writes `status.json` and cannot reach the service (P12). `counts.json` waits for chunk 7.
6. Say what is wrong within 10 seconds (R208). `status.json` has a row for normal windows and one for private windows: on or off, sites allowed, last seen.
7. Show the site and end time from a file on the Mac, with both after the `#` in its address (R209). When the end time changes or the block ends early, update the tabs already on it.
8. Ask once for each added site, in the popup, never in a tab (R210). When a block starts, give up access to any added site that is no longer on the list (P03).
9. Never close a tab, window or browser, and never reload the extension from Holdfast's code (R211).

### Exact words

| Block page | Title | Text |
| --- | --- | --- |
| Blocking | `Blocked until 14:50` | `LinkedIn is blocked until 14:50.` |
| After the end | `The block has ended` | `The block has ended.` and the link `Open LinkedIn` (`https://linkedin.com/`) |
| Opened with nothing or nonsense after the `#` | `Holdfast` | `This is Holdfast's block page. There is nothing to show here.` |

| Popup | Text |
| --- | --- |
| Idle | `Nothing is blocked.` Then `Added a site to your list? Type it here so Holdfast can block it in Brave.` A field showing `example.com`, and `Allow` |
| Under the Allow button | `Brave will ask if Holdfast can access this site. This lets it block the site. It cannot see any site you have not allowed.` |
| Blocking, all allowed | `Blocking X, Reddit and LinkedIn until 14:50.` |
| Blocking, one waiting | The line above, then `example.com needs your OK. Until then, new visits are blocked, but open tabs do not switch.` and `Allow example.com` |
| Allowed | `example.com is allowed.` When idle, also `If it is not on your list yet, add it in Holdfast.` |
| Refused in Brave's prompt | `example.com is not allowed yet. You can allow it here at any time.` |
| Name not accepted | The same words as `holdfast add` in chunk 4 |
| Private windows off | `Private windows are not covered. In brave://extensions, open Holdfast's details and turn on "Allow in Private".` |
| File access off | `Holdfast can't show its block page. In brave://extensions, open Holdfast's details and turn on "Allow access to file URLs".` |
| Helper not answering | `Holdfast can't see the current block. Quit Brave and open it again when it suits you. If this stays, run make install in the Holdfast folder.` |

| `holdfast status` adds | Text. `New visits are still blocked.` is added during a block |
| --- | --- |
| All well | `Brave: fully covered.` |
| Off, missing, or file access off | `Brave: needs attention. In brave://extensions, turn on Holdfast. In its details, turn on "Allow access to file URLs".` |
| A site not allowed | `Brave: needs attention. example.com is not allowed yet. Click the Holdfast button in Brave, then Allow.` |
| Private windows off | `Brave, private windows: needs attention. In brave://extensions, open Holdfast's details and turn on "Allow in Private".` |
| Brave closed | `Brave: not open. Holdfast checks it when you open it.` |
| Always | `Safari: basic cover only.` |

`holdfast start` drops the line about reloading when Brave is fully covered. `holdfast add` in a block adds `To switch open tabs too, click the Holdfast button in Brave and allow example.com.`

## Tests

Auto tests use a throwaway Brave, a local stand-in for the sites and a stand-in helper. After the install, I repeat them with the real helper. Tabs and windows are counted before and after every test, and any drop fails it.

| Test | What it does | Passes when | Kind |
| --- | --- | --- | --- |
| R201_openTabsSwitch | E201 with 8 tabs over two normal windows, one private window and an unrelated tab, five times | Blocked tabs show the block page within 2 seconds. The unrelated tab is untouched | Auto |
| R201_leaveSiteWarning | The same, with three pages that hold unsent text, one in front | All switch within 2 seconds. Each keeps its place | Auto |
| R202_everyWayIn | Typed address, link, script, new window from a page, form, HTTP redirect, bookmark, reopened tab, restored session | Each reaches the block page. The stand-in receives no page request, and no tab stays empty | Auto |
| R202_stopPageIsBrief | Watch each tab's address during 50 visits, 10 of them at once | No tab is on the stop page for more than 1 second | Auto |
| R202_backShowsNothing | Switch an open tab, press Back, reload, then Stop. Save 20 pictures a second | No picture shows the site | Auto |
| R203_subdomains | `uk.linkedin.com`, `www.reddit.com/settings`, `a.b.x.com`, `amp.reddit.com`, `HTTPS://WWW.REDDIT.COM.` | All show the block page | Auto |
| R203_offlineCache | Let the stand-in answer from a service worker with the server off, start a block, open it again | Block page | Auto |
| R203_inPageMoves | Change page inside a tab with no reload as the block starts, then again 1 second later | Block page within 2 seconds | Auto |
| R204_proxyAndSecureDNS | Repeat R202 through the lookup test proxy, then with secure DNS set to a custom server | Block page every time | Auto |
| R205_torLeftAlone | Search the code for Tor and for changes to Brave's settings | None | Auto |
| R206_othersUntouched | `netflix.com`, `notreddit.com`, `reddit.com.example.org`, `t.co`, a search for `reddit.com`, an archive address containing it, an article that embeds `platform.twitter.com` | All load. The embedded post loads | Auto |
| R207_endsOnTime | Kill the helper in a 1-minute block. Then repeat with the helper running and `current.json` left in place | Sites open within 5 seconds of the end, both times | Auto |
| R207_endedWhileClosed | Quit the throwaway Brave in a block, and open it after the end. Then open it during a block with blocked tabs restored | First: nothing is blocked. Second: every tab shows the block page within 2 seconds of the extension starting | Auto |
| R401_clockJumpInBrave | Move the clock forward 2 hours. The stand-in moves the end in `current.json` 1 second later | The block page returns the new end time, and no site opens | Auto |
| R208_problemsSeen | Turn off the extension, remove it, remove access to one site, turn off file access, kill the helper | `holdfast status` gives the right row within 10 seconds. It never says "fully covered" | Auto |
| R208_reconnects | Ten times: turn off, on and reload the extension, or kill the helper. Then change `current.json` | The change arrives within 2 seconds every time. This closes the open problem in R005 | Auto |
| R209_pageStates | Open every row of the block page table, and one for each default site, with the network off | Exact words. The page changes to "ended" by itself | Auto |
| R209_pageFollowsTheBlock | Add 5 minutes, then end the block early, with three tabs on the block page | All three show the new time, then "ended", within 2 seconds | Auto |
| R209_addressIsOnlyText | Put `<img src=x>`, `javascript:alert(1)`, `x.com@example.org` and 5,000 characters after the `#` | Shown as the "nonsense" row. Nothing runs, and no such link is made | Auto |
| R210_popupStates | Open every popup row, idle and blocking | Exact words | Auto |
| R210_allowOneSite | Add `example.com` in a block, allow it, refuse it, and ask again | One prompt per try. After allowing, open tabs switch within 2 seconds. No prompt appears when three blocks start | Auto |
| R210_popupUsesSameRules | Type every refused name from chunk 1, such as `com`, `co.uk`, `*.com` and `apple.com` | All refused with no prompt. The results match the Swift rules on one shared file | Auto |
| R211_partsFail | With 3 block page tabs, turn off, update and remove the extension, kill the helper and delete the extension's folder | No tab closes | Auto |
| R211_noClosingOrReloading | E211c: search code and scripts for closing a tab, quitting a browser or reloading the extension | None. A planted example is found | Auto |
| V03b_seesOnlyItsSites | From the extension, ask for every tab, history and cookies, with 10 unrelated tabs, one with `CANARY8842` | Addresses only for sites on the list. History and cookies are not available. No canary | Auto |
| V03c_manifest | Read the manifest | Only `declarativeNetRequestWithHostAccess`, `nativeMessaging`, `storage`, `alarms`. The four default domains are required, and all others optional | Auto |
| V03d_noFetchOrInjection | Search the extension for fetch, sockets, remote addresses, `eval` and code run in pages | None | Auto |
| P03_dropsOldAccess | Allow `example.com`, then start a block without it | Access is gone, with no prompt | Auto |
| P03_noAddressLeaks | Visit `https://www.reddit.com/search?q=CANARY7291` in a block. Read the extension's storage, all messages to the helper and both files | No canary. Storage holds only sites and end time | Auto |
| V01d_noRequests | Record network traffic from the worker, stop page, popup and block page through a full block | None | Auto |
| V12_cannotReachService | Send start, exit and erase messages to the helper. Look for the service's name in its program. Call the service from it | Ignored, absent and refused. Nothing changes | Auto |
| P02_helperChecksInput | Send the helper unknown fields, a site not in the block, 2 MB and broken JSON | None is written. The helper keeps running or restarts within 5 seconds | Auto |
| R111_installsNewFiles | Repeat the staged install and uninstall with the extension and Chrome helper file | Every file is listed and removed. Another program's file in the same folder stays | Auto |
| E201 to E204, E206, E207, E209 | In an everyday Brave, one short round: open tabs, a link, a private window, Wi-Fi off | As in the evals | User |
| E002, E007, E009, E208, E210, V03a | Real sign-ins and drafts, the extension off and removed, all prompts written down | As in the evals. "Allow access to file URLs" is on after loading by hand, or setup gains a step | User |
| E205, E211a, E211b | Tor window and 20 tabs, counted after each step | No count changes, and Brave's settings are the same | User |

## Out of scope for this chunk

- The menu bar app and setup guide. Until then, the README explains loading the extension.
- Counting visits (R310, chunk 7). The Safari extension (on hold).
- Closing the known gap in Tor windows. They are named in the help (R404).
- Telling the extension about the saved list when idle. It may only read the current block (P12).

## How to build

Engineer half. "Verified" means run on 26 December 2026 in a throwaway headless Brave with a stand-in site and a real helper process. One or two runs each.

**Files**

| File | Holds |
| --- | --- |
| `Extension/manifest.json` | Split mode, own `key`, `optional_host_permissions: ["*://*/*"]`, `hop.html` web accessible with `use_dynamic_url`. No static rule files: Brave writes an index for those into the extension's folder, which it cannot change here |
| `Extension/core.js` | Pure functions, no `chrome`: `siteError(name)`, `domainOf(host, sites)`, `rulesFor(block, canUseFile)`, `pageAddress(site, end)`, `nextState(state, event)` |
| `Extension/bg.js`, `popup.*`, `hop.html` | The worker, the popup, an empty stop page |
| `Extension/page/blocked.html`, `blocked.js` | Installed apart from the extension, in `Holdfast/page/`. Text goes in with `textContent` only |
| `Sources/holdfast-bridge/main.swift` | The helper, 150 lines at most |
| `Tests/brave/` | `lib.mjs` and one file per requirement, run with `node --test`. No packages |

**Helper.** Exit unless `argv[1]` is exactly our extension's origin. Each message is a 4-byte length in native byte order, then JSON.

- One thread reads `stdin`. End of input: write `on: false` and exit. A length over 64 KB: exit without reading it.
- Watch the **folder** with `DispatchSource.makeFileSystemObjectSource(O_EVTONLY, .write)`, because `current.json` is replaced, not edited. Also read it again every 5 s. Send only when the content changed: `{"sites":[{"name":"X","domains":["x.com","twitter.com"]}],"end":1798300000}`. The helper turns stored sites into names and domains, so the extension holds no pack data. Any site that fails `Site.init`, or a file over 1 MB, means no block.
- From the extension it accepts one message, `status`: `on`, `sites`, `private`. It writes `status.json` every 5 s as two rows, `Brave` and `Brave private`, each with `browser`, `on`, `sites`, `seen`. "On" is false when file access is off, so no new field is needed. Only the normal copy sends it.
- The mach service name must not be in `HoldfastCore`, or V12 finds it in the helper. Put it and the connection code in a small target used by the command and the app.
- Reader's rule, one function in that small target: Brave not running (`sysctl` process list, own user): "not open". Else `on` false or `seen` over 10 s old: "needs attention".

**Worker: staying alive and reconnecting**

- An open helper connection keeps the worker alive. Verified: alive after 40 s, and gone by 35 s without one. So reconnect 1 s after `onDisconnect`. Verified: a change made just after killing the helper arrived in 1.07 s.
- After turning the extension off and on, **neither `onInstalled` nor `onStartup` fires**. An alarm does survive and wakes it (verified, under 0.1 s with a 3-second alarm). Create it with `periodInMinutes: 3/60` at the top of `bg.js` if `alarms.get` finds none, because a reload clears it. Brave allows under 30 seconds only for extensions loaded from a folder, which ours always is.
- **R005's open problem is explained.** With Developer mode off, a reload leaves an extension like this one disabled, and turning Developer mode off disables it at once. Both verified. The test profile had it off. With it on, reload reconnected both times. Setup and `status` must therefore say that Developer mode has to stay on.

**Private windows.** Each copy opens its own connection and moves only its own tabs. Only the normal copy writes rules, stores the end and sends status. Verified: the private copy starts by itself when a private window loads a page, sees the same rules, and two private tabs and one normal tab switched in 128 ms. New private visits reached the block page with no request to the site.

**A block starts, changes or ends**

1. Normal copy: `updateDynamicRules`, one rule per domain, `requestDomains`, `main_frame` only, to `hop.html#site=…`. Dynamic, not session, rules: they still block when Brave restarts in a block. Verified for `www.reddit.com.` with a final dot, capitals, `a.b.x.com`, port 443 and `http://`. `notreddit.com` loads.
2. `tabs.query` by address, then for every tab at once: `discard`, `update` to the block page, check the address every 50 ms, retry at most 3 times. Query again after 300 ms and 1 s for tabs that were loading.
3. `tabs.onUpdated` catches the stop page, in-page moves and pages served by a site's own worker.

**Traps, all met in tests**

- `discard` gives the tab a new ID, and `update` on it first reports the **old** address as loading. Without a set of tabs being moved, the handler unloads it again, endlessly. This really happened.
- The extension cannot see addresses of file tabs, so it remembers the IDs it moved, in memory only. When the user goes elsewhere in that tab, it gets `loading` with no address. **Forget the tab at that moment**, or the next change would pull the user off an unrelated page. Our own update also gives one `loading`, so skip exactly one. Follow `tabs.onReplaced` too.
- With file access off, the update fails and the tab stays on the blank stop page. Then use `block` rules instead of redirects, and `discard` plus `reload` for open tabs. Brave shows its own error and nothing can close.
- A worker woken by a stop page has not heard from the helper yet, and wrote `end=undefined` in the address. Seen in a test. Every event handler first waits for the stored sites and end, or for the helper's first message.
- Changing only the text after the `#` does not reload the page, so it listens for `hashchange`. Verified.

**Ending.** An empty message ends the block. Otherwise start counting 3 s on `performance.now()` when the end is **first seen** to have passed, not at `end + 3`, or a 2-hour clock jump ends it at once. After ending by itself, ignore the same block until its end changes. At start, act on the stored end only until the helper answers.

**Tests in Brave.** Start it with `CFFIXED_USER_HOME` set to a scratch folder: Brave then looks for the helper there, so the real connection is tested **without touching Chrome's folder** (verified). For restarts, use `--load-extension` with `--disable-features=DisableLoadExtensionCommandLineSwitch` and `--restore-last-session` (verified). Turn Developer mode on through `chrome://extensions` first.

**Order:** helper with Node as a stand-in browser, `core.js` with `match.json`, worker, page, popup, `status` words, installer rows, Brave tests.

## Challenges to the tests

| Test | Problem | Do instead |
| --- | --- | --- |
| R210_allowOneSite, P03_dropsOldAccess | Headless Brave never answers the permission prompt, and its settings page cannot grant an optional site either. Both tried | Auto: a stand-in `chrome.permissions` in Node, plus a test manifest with `example.com` already allowed. The real prompt, refusal and removal become part of E210, User. Say "not tested" until then |
| R209_pageFollowsTheBlock | Holds only while the worker lives. After Brave restarts, or the extension is reloaded, old block pages cannot be found | Keep the test. Add the case: such a page shows its old time, never opens the site, and its link leads to a page with the right time |
| R207_endedWhileClosed | Rules must outlive Brave for the second half, so a restored tab may reach the stop page before the worker clears them in the first half | Pass if new visits open within 2 seconds of the worker starting, and no tab stays on the stop page |
| R208_reconnects | After off and on, "2 seconds every time" depends on the 3-second alarm | Change the file only after `status.json` is fresh, and require that within 5 seconds. Then 2 seconds for the change |
| R208_problemsSeen, exact words | Developer mode off is missing, and it is the likeliest cause | Add it as a case. Text: `In brave://extensions, keep Developer mode on and turn on Holdfast.` |
| P02_helperChecksInput | When idle there is no block to compare sites with, and P12 stops the helper from reading the list | Idle: accept only names that pass `Site.init`, at most 200 |
| E002 and the installed helper | `/Library/Google/Chrome/NativeMessagingHosts` is still untested in Brave and cannot be faked | Make it the first check after the user's install |

**Add:** R201_noEndlessUnload (each tab is unloaded once per block), R209_leftTabIsNotPulledBack (go to another site in a moved tab, change the end: the tab stays), R208_fileAccessOffStillBlocks, R401_jumpSeenBeforeService (end moved 2 seconds after the jump: nothing opens). All Auto.

## Agreed

All the engineer's challenges and added tests are accepted. Changes while building:

- The redirect rule names the stop page by its path, not by its address. Brave gives the page a random address each time it starts, so a saved rule with an address would break after a restart.
- After its own change to a block page's address, the extension ignores news about that tab for a quarter of a second. Counting "one expected event" once pulled a tab back from another site when the Mac was busy. When in doubt, the tab is forgotten and only keeps an old time.
- **Known gap:** if a site has stored an offline copy of itself, Brave serves that copy before any rule applies. The page was open for 45 to 90 ms before it was switched. No other way in showed anything.
- **Not tested, because only a person can answer Brave's question:** the real approval prompt, refusing it, and removing access. They are in E210.
