# Chunk 9: the extension knows the saved list

It closes finding L8 in `docs/reports/security-review-3.md`.

## What the user gets

After adding a site in Holdfast, the user clicks the Holdfast button in Brave and then `Allow example.com`, with nothing to type again. This works whether or not a block is running. When a site leaves the list, Holdfast gives back its access to that site at once.

## Must do

1. The helper reads two files, `current.json` and `list.json`, and passes both on. It still cannot change them or reach the service (P12, changed with the maintainer's approval on 27 December 2026).
2. The helper reads the list by the service's rules. No `list.json` in a readable Holdfast folder means the default list, as after `holdfast erase`. An empty list is a real list. If the folder or file cannot be read, or any entry is not a valid site, the list is **unknown**. It is never half a list (P02).
3. An unknown list never affects a block. The block still starts, switches tabs and ends as before (R201, R207).
4. The popup shows one Allow button for each site on the list or in the block that still needs approval, idle or blocking. The typing field is removed. Brave's question appears only after a click, for that one site (R210).
5. Give back access to every site that is not a default site, on the list or in the block, within 2 seconds. Check when the list changes, when access changes and when the extension starts. This covers undoing an added site, access given in Brave's own settings, and access to all sites (P03).
6. While the list is unknown, take nothing away, not even when a block starts. If the helper stops answering, the list is unknown until it answers again (P03, R210).
7. Hold the list in the extension's memory only. Its storage keeps the running block's sites and end time, as today, and nothing when idle (P02).
8. The manifest does not change: no new permission and no new site (P03).
9. The old extension works with the new helper, and the new extension with the old helper, until Brave restarts. The new popup must also work with the old worker, because Brave may read the popup's files from disk (R402).

### Exact words

`example.com` stands for the site's name. Several names are joined as today: `example.com and example.org`, and `4 sites` from four up.

| Popup | Text |
| --- | --- |
| Idle, nothing waiting | `Nothing is blocked. To block another site, add it in Holdfast.` |
| Idle, one waiting | `Nothing is blocked.` Then `example.com needs your OK. Without it, a block stops new visits, but open tabs do not switch.` and `Allow example.com` |
| Idle, several waiting | The same, with `example.com and example.org need your OK.` and one button for each site |
| Blocking, one waiting | Not changed: `example.com needs your OK. Until then, new visits are blocked, but open tabs do not switch.` and `Allow example.com` |
| Blocking, several waiting | One line, `example.com and example.org need your OK.` with the same ending, and one button for each site |
| Under the buttons, idle or blocking | Not changed: `Brave will ask if Holdfast can access this site. This lets it block the site. It cannot see any site you have not allowed.` |
| Allowed | `example.com is allowed.` The idle sentence about adding it to the list is removed |
| Refused in Brave's prompt | Not changed: `example.com is not allowed yet. You can allow it here at any time.` |
| Idle, helper answers but the list is unknown | `Nothing is blocked.` Then `Holdfast can't see your list, so you can't allow new sites here yet. Quit Brave and open it again when it suits you. If this stays, run make install in the Holdfast folder.` |
| Helper not answering | Not changed, and shown instead of the row above |

| Where | Text |
| --- | --- |
| Setup, `Allow the sites you added.`, one waiting | `Click the Holdfast button in Brave, then click Allow example.com.` |
| The same, several waiting | `Click the Holdfast button in Brave, then click Allow for each site.` |
| The same, none left | `Brave is ready for every site on your list.` |
| Status, one site not allowed | Not changed: `… Click the Holdfast button in Brave, then Allow.` |
| Status, several not allowed | `… Click the Holdfast button in Brave, then Allow for each site.` |

**New P12 for the brief:** `The extension and its helper can only read the current block and the saved list. They have no way to send anything to the service.`

## Tests

Auto tests use the throwaway Brave and the real helper on scratch files. Approvals use the stand-in from chunk 5, because only a person can answer Brave's question. Every test of earlier chunks must still pass, with the changes named below.

| Test | What it does | Passes when | Kind |
| --- | --- | --- | --- |
| P12_readsListAndBlock | Change, delete and replace `list.json`, idle and in a block. Put a canary in `state.json` | The extension has the new list within 2 seconds. The canary is never sent. Both files and the folder are unchanged | Auto |
| P02_oddListIsUnknown | Broken JSON, an invalid name, `apple.com`, 201 sites, over 1 MB, no read access, no folder. Then no file, and `[]` | The first seven: unknown, and a running block is not affected. Then the default list, and an empty list | Auto |
| R210_popupStates | Open every popup row, idle and blocking, and once with 200 sites waiting | Exact words. No typing field. Every button can be reached | Auto |
| R210_allowFromList | Idle: add two sites, allow one and refuse the other. Repeat in a block. Then start three blocks | One question per click, for that site only. The allowed site's button goes, the other stays. In the block, open tabs switch within 2 seconds. Starting a block asks nothing | Auto |
| P03_givesBackAtOnce | Idle: allow a site, then remove it from the list. Repeat with `holdfast erase`, with a site removed while Brave was closed, with access to an unlisted site, and with access to all sites | Unlisted access is gone within 2 seconds of the change, or of the extension starting. Listed sites keep theirs. No question appears | Auto |
| P03_unknownTakesNothing | Allow a site, make the list unreadable, kill the helper, then start and end a block without the site. Make the list readable again | Access stays throughout, then follows the list within 5 seconds | Auto |
| P02_listNotStored | Search all extension storage, redirect rules, `status.json` and `counts.json` for a listed site that is not allowed or blocked, idle and in a block | Not found | Auto |
| V03c_manifest | Compare the manifest with the previous commit's | Identical | Auto |
| V12_cannotReachService | The chunk 5 test, with the new helper | Same result. The helper still has no name for, or way to reach, the service | Auto |
| R402_oldAndNew | Previous commit's extension with the new helper, the reverse, and the new popup with the old worker. Run a block in each | Tabs switch, the block ends on time, no access is lost by mistake, and the popup shows a row from the table with no error | Auto |
| R208_wordsForSites | Setup and `holdfast status` with none, one, two and four sites waiting | Exact words | Auto |
| E210 | In an everyday Brave: add `example.com`, refuse once, allow, remove it in Holdfast, then open Holdfast's details in `brave://extensions`. Add it again | One question per click. The site is gone from the details after removal. Brave may allow it again without asking: write down which | User |

**Earlier tests that change:** `R210_popupUsesSameRules` goes, because nothing is typed in the popup. The Swift tests still check every name. `R210_popupStates` gets the new words. `P03_dropsOldAccess` gets a readable list, because a block alone no longer takes access away. `V12_cannotReachService, P02_helperChecksInput` expects the list in the helper's answer. Setup's words change in `DailyUseTests.swift`.

## Out of scope

- Giving back X, Reddit or LinkedIn after they leave the list. They are fixed in the manifest, so Brave does not let the extension return them. P03 stays "mostly" met for these three.
- Adding or removing sites from the popup. The extension only reads.
- Private windows, which this user does not use. Their warnings stay as they are.
- Safari, and any change to the service, the installer, `list.json` or what `status.json` holds.

## How to build

Engineer half. "Verified" means run on 27 December 2026 in a throwaway headless Brave, with a real helper built from a prototype. One or two runs each.

**The list can be read.** `Store.write` gives `list.json` mode 0600 and one access entry, so that the user who installed Holdfast can read it. Another account cannot, and there the list is unknown. The service, the installer and its limits do not change.

**Helper.** The message gets one field, `list`: `{"end":0,"list":[{"domains":["example.com"],"name":"example.com"}],"sites":[]}`. When the list is unknown, the field is left out, which is exactly what an old helper sends. No such file in a folder that can be read means the default list. The helper is stricter than the service on purpose: the service uses the default list for a broken file and leaves out bad entries, and here both mean unknown. `block` stays the block only, because visit counts and the status file depend on it.

| Pair | What happens |
| --- | --- |
| Old extension, new helper | It takes only `sites` and `end` |
| New extension, old helper | No `list`, so unknown. Nothing is given back |
| New popup, old worker | No `hasList` in the answer, so the "can't see your list" row |

**Worker.** `list` lives in memory: a list, `null` when the helper cannot read it, `undefined` when the helper is not answering. Access is given back after every message from the helper, and when access is added.

| Case | Why it is safe |
| --- | --- |
| Extension starts | Until the helper's first message the list is `undefined` and nothing is taken |
| Access changes | `onAdded` only. A removal never gives back, so there is no loop |
| Add or undo in a block | The service writes `current.json` first, then `list.json`. A site counts if it is in either |
| Site removed while Brave's question is open | Access arrives, and `onAdded` gives it back |
| Normal and private copy | Only the normal copy gives back |
| Helper killed | The list is `undefined` at once, and looked at again just before removing |
| Approval wakes the worker in a block | It waits for what it remembered, or it would clear the block's rules until the helper answers |

**Core.** The rules for typed names go, because nothing is typed. `readList` and `unwanted` are new. `unwanted` skips anything wider than one site, and anything that covers or belongs to a default site, because Brave refuses the whole removal or takes the default sites with it.

**Popup.** The buttons scroll in their own box, so that Brave's answer stays in sight with 200 sites.

**Setup.** "Brave is ready for every site on your list" shows only when Brave is fully covered. With Brave closed or the extension off, the usual row shows.

**Version 0.3.0,** with the worker in `worker-0.3.0.js` (chunk 10).

### Verified

- Real access was given back 15 ms after a site left the list, once, with all default sites kept. Unknown lists took nothing, and the list was followed 0.6 s after the helper came back.
- All three pairs of old and new switched tabs, ended and kept access.
- Removing `*://*/*` also takes X, Twitter, Reddit and LinkedIn away. Brave's settings could not create real access to all sites for this extension, and Holdfast never asks for it.
- 200 of the longest names in both block and list make 208 KB. Brave's limit is 1 MB.

## Settled

| PM half | Change |
| --- | --- |
| Must do 5, "access to all sites" | Not given back. It would take the default sites too. Instead a test proves that Holdfast asks only for the exact address of a listed or blocked site, and that single unlisted sites are still given back next to such access |
| Must do 8, "the manifest does not change" | Apart from the version and the worker's file name |
| P12_readsListAndBlock, "within 2 seconds" | When the file is replaced, as the service does. A changed access right is seen within 5 seconds |
| P03_givesBackAtOnce | Uses real approvals where it can, not only a stand-in |
| P03_dropsOldAccess | Writes a list with `example.com` first. Without a file the default list applies |
| R210_popupStates, 200 sites | Also: after a click on the first button, the answer is in view. A name of 249 characters causes no sideways scroll |
| R208_wordsForSites | Also with Brave closed and the extension off |
| E210, "the site is gone from the details" | Brave keeps listing a site it once allowed. Passes when `holdfast status` says that `example.com` is not allowed after it is added again. Write down what the details show, and whether Brave asks again |
| Added | `P02_oddListMeansUnknown`, for `readList` and `unwanted` alone |

The words of the popup stay as the PM wrote them. The engineer doubted "Quit Brave and open it again", because Brave kept the old worker after a restart. Chunk 10 solved that.

**Accepted:** with `example.com` and `shop.example.com` both on the list, removing the first also takes access to the second, and Holdfast asks for it again. While the list is unknown, old access stays, also when a block starts.

**Added after the security check (`docs/reports/security-review-4.md`):** `R210_coveredByAnother` (part of a site that is allowed), `R304_undoneSiteOpensAgain`, a small window that stays open follows the list, and the helper follows no links.

**A test corrected on the way:** `B05_killedFiveTimes` read the service's process number twice in a row, and on a busy Mac the second read could be empty. It now reads it once. It is as strict as before, because killing a process that is gone still fails the test.
