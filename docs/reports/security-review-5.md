# Security review 5: the new look and the installer

28 December 2026. An independent agent read everything that changed since chunk 10 (`930c9bc`), then checked the fixes. It read only: it ran no build, no test and nothing as administrator.

**Result: nothing High.** The new look adds no way for another program to gain rights, no network use and no new permission. The reviewer found one Medium and two Low in the code that puts an old version back after a failed update, and its last note led to a way around typing the exit sentence. All of these are fixed. M1, L1 and the exit were older than this change.

## Findings

| # | Rank | What was wrong | Now |
| --- | --- | --- | --- |
| M1 | Medium | Putting the old version back moves its files. If that was killed and started again, a file that had already been moved looked like one that the old version never had, and was deleted. If that second run failed too, the service's program could be gone during a block, with only the rescue script left | Everything is removed first, then the files are moved. `R111_putBackTwice` kills it after 1, 2, 6, 14 and 24 files |
| L1 | Low | A file that only the old version had did not come back after a failed update | It is on the list too. `R111_oldFilesComeBack` |
| L2 | Low | Found while checking the fix for L1. During a block, the next run could throw away files that were still waiting to be moved back | That run now finishes the moving first. `R111_putBackInBlock` |
| N1 | Note | A killed update can leave an empty `Contents/Resources` if the next run fails as well. Version 0.3.0's uninstaller then leaves folders behind | Accepted. A successful install cures it |
| N2 | Low | Two ways into the exit sentence had no test: Control-Y, and setting the selected text through Accessibility. The second worked: through the field's cell, a program with Accessibility permission could put the whole sentence in at once. The 10-minute wait was never affected | The rule is turned around. Only what came from key presses counts, and any other text is thrown out. `R305_noWayAroundTyping`, `R305_onlyTheEditorCounts` |

## The new clean-up in `undo()`

A failed update now removes the folders that it made, also when an older version is installed. The reviewer looked for a way to misuse this and found none:

- A folder is on the list only after a plain `mkdir` made it, which fails if anything is there already. All paths are fixed names.
- It uses only `rmdir`, which refuses links and folders that hold something.
- Every parent is checked first as a real folder that only an administrator can change.

## Checked and found sound

- **Not changed:** the service, core, command, helper, rescue script, sandbox profile, launchd files and the extension's worker.
- **Staging, bundling, uninstalling:** the five new files pass the same checks of path, mode and hash. The icon is inside the app's signature.
- **Emergency exit:** stricter than before. The service still checks the 10 minutes and the sentence itself.
- **The panel** watches mouse presses only, and only while it is open. It never watches keys in other apps.
- **Block page, small window, manifest:** text is set as text, nothing is loaded from outside, and only the icon entries are new. Permissions and site access are the same.
- **Pictures:** they hold only picture data.

## Not checked by the reviewer

The built app against the source, a real mouse, VoiceOver, a second account, and an extension loaded by hand.
