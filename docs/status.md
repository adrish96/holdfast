# Status

30 December 2026. Version 0.1.0, extension 0.3.0.

## What works

All fourteen planned parts are built ([plan](plan/README.md)). Holdfast has been installed on one Apple silicon Mac since 27 December 2026.

- The first install passed all 29 [installed checks](reports/installed-checks-0.1.0.txt).
- With Swift 6.4.4 and macOS 27.3.1, all 313 Swift tests passed on 29 December 2026. In the last Brave run, only `B09_braveApp` failed.
- The maintainer reported that the [manual checks](manual-checks.md) pass, and that a block holds in Brave with one real VPN on.

## Known problems

Both started when Brave updated itself from 159.1.101.66 to 159.1.101.68. The extension had not changed.

| Test | What happens |
| --- | --- |
| `B09_braveApp` | When Brave starts straight on a blocked site during a block, one request reaches the site and its page shows for about 0.15 s. Tabs of the last session are fine. The hosts file is not part of this test. It normally stops such a visit, unless a VPN gets around it |
| `R207_endedWhileClosed` | After a block that ended while Brave was closed, a site was still blocked after 3 s in 2 of 8 runs. Usually it opens within 0.5 s |

`holdfast help limits` lists the known ways around a block. The [last review](reports/security-review-5.md) left no serious finding open.

## Not tested

- Any other Mac, an Intel Mac, or another version of macOS.
- Full blocking in Chrome. Chrome gets only the hosts file today.
- The Safari extension. It is on hold and not built, so Safari gets only the hosts file.
- The extension installed from a store. Today it is loaded by hand.
- A second macOS account, Safe Mode, and turning off Holdfast under Login Items during a block.
- A link clicked in another app while Brave is closed.
- Whether one restart of Brave is enough to update an extension that was loaded by hand. If not, use the reload arrow in `brave://extensions` with nothing blocked.

No human security expert has reviewed Holdfast. The five reviews in [reports](reports) were done by AI agents that did not write the code.

## Next

Phase 5 of the [brief](brief.md) lists what a wider release needs: a signed download, the Chrome Web Store, full blocking in Chrome and an outside security review.
