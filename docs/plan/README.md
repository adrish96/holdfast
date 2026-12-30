# Chunks

Each chunk is planned by a PM agent and an engineer agent, and saved here as one plan before any code is written. Tests are fixed in the plan. A chunk is committed only when its automatic tests, and those of every earlier chunk, pass. Tests that need a person are listed in the plan and collected in `docs/manual-checks.md`. In these plans, "the user" is the maintainer, who tried each version, or anyone who uses Holdfast.

| # | Chunk | Main requirements | State |
| --- | --- | --- | --- |
| 1 | Repository, build, tests, site rules and site packs | R109, R103, R206 (name matching) | Done |
| 2 | Hosts file editor and rescue script, on copies | R104, R106, R108 | Done |
| 3 | Background service and timer | R101, R104 to R107, R401, P05 to P13 | Done |
| 4 | Command, installer, uninstaller, privacy check, security review. **Usable from Terminal** | R101, R107, R110, R111, P07, P08 | Built and installed on 27 December 2026 |
| 5 | Brave helper, extension and block page | R201 to R211, P03, P12 | Built and installed on 27 December 2026 |
| 6 | Menu bar app: start, list, undo, emergency exit | R301 to R305, R309 | Built and installed on 27 December 2026 |
| 7 | Setup, status, notifications, counts, break suggestion | R306 to R308, R310, R311 | Built and installed on 27 December 2026 |
| 8 | Hardening, help, bypass tries, second security review, guide, report | R401 to R404, B01 to B12 | Built and installed on 27 December 2026. Three security reviews |
| 9 | Saved list for Brave's helper: approve and give back access at once | R210, P03, P12 | Built and installed on 28 December 2026 |
| 10 | After a block, a tab goes back to the page it showed before | R209, R211, P03 | Built and installed on 28 December 2026 |
| 11 | The look, 1 of 3: the menu becomes a panel under the menu bar | R301, R302, R304, R309 | Built and installed on 28 December 2026 |
| 12 | The look, 2 of 3: every window | R303, R305, R307, R309 to R311 | Built and installed on 28 December 2026 |
| 13 | The look, 3 of 3: the block page, Brave's small window and the icon | R209, R210, R309, R111 | Built and installed on 28 December 2026 |
| 14 | Every page opens under the hand, stays in front and closes by itself | R301, R303, R305, R307, R309, R311 | Built and installed on 29 December 2026 |
