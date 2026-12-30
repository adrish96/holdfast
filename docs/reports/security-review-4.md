# Security check 4: the way back after a block, and the saved list

27 and 28 December 2026. Two agents that did not write the code each checked one change, by reading and in a throwaway Brave: chunk 10 (extension 0.2.0) and chunk 9 (0.3.0, with the fixes made after the first check).

**Verdict: no serious finding.** No way to see or request a blocked site that was not there before. Holdfast keeps no address of a page. The helper still cannot reach the service. The service, the installer script and the rescue script did not change, apart from the list of files in `stage.sh`.

## Found and fixed

| Finding | Rank | Fix |
| --- | --- | --- |
| After pressing Back twice in a block, an unrelated page was later replaced by the block page. Version 0.1.0 did this at almost every speed | Medium | The extension notices the second page. Very quick presses are an accepted limit |
| A tab was loaded again after a block without looking at where it was by then | Low | It looks first |
| `news.linkedin.com` on the list could never count as allowed, because Brave lists only `linkedin.com` | Low | Parts of an allowed site count as allowed |
| After undoing an added site in a block, its tab still said "blocked" | Low | The tab shows that the site is open again. Older than this change |
| Buttons in a small window that stayed open could be out of date | Low | It follows the list, once a second |
| An approval that woke the worker could clear the rules for a moment. A late end could meet a newer block. A failed rule was not written again. The helper followed a link at its two files | Notes | All four fixed |

## Accepted

- Clicking a blocked link unloads the tab, so the page before it loads again on Back.
- A page opened in the first second after a block loads twice.
- The other limits are listed in `docs/plan/chunk-10.md` and `docs/plan/chunk-9.md`.

## Not tested

- An update of an extension that was loaded by hand, as a normal install is. If Brave took the new version's files but not its worker, visits could stay blocked in Brave after a block until the extension is reloaded. So the update is done with nothing blocked, and checked first (part 2b of `docs/manual-checks.md`).
- Brave's own question for an added site, private windows with the new parts apart from the automatic tests, a second macOS account, and the installer as administrator with this version.
- The fixes after the second check were tested, but not checked again by a second agent.
