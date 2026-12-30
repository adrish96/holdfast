# Build report

27 December 2026. macOS 27.2.1, Apple silicon, Brave 156.1.98.62. No VPN or proxy.

This is the report of the first build. For the current state, see `docs/status.md`.

**Verdict: built and installed. No gate has passed yet,** because the gates also need real restarts, more checks in an everyday Brave and days of use.

**Added after the install, 27 December 2026.** The installed checks gave 29 passed, 0 failed (`installed-checks-0.1.0.txt`), as administrator on the real Mac: E101 and E104 in part, E105a, E106, E107a, E108a to E108c, E111a, V01a in part, V05, V10 without a restart, V11 and B05. In an everyday Brave, the helper in Chrome's administrator folder works and access to files is on. The rest of this report was written before the install.

"Tested" below means on stand-ins: a pretend Mac with a clock the test controls, a real service under the shipped limits but running as an ordinary user, and a throwaway Brave with a local copy of the sites.

## What passed

| Area | Evidence |
| --- | --- |
| **Blocking and ending** | A block starts in about 0.1 s and ends within 5 s of its time. The hosts file is byte for byte as before, for 9 kinds of file and 500 random ones |
| **The way out** | The rescue script works with the service gone, the record damaged and the disk completely full. It gives the same result as the service's own editor on every test file |
| **Surviving** | Stopped at every step of starting, extending, adding and ending: the block always goes on or is cleaned up. Back 10 s after a kill, also after five in a row |
| **Time** | Clock changes, small and large, sleep and restarts do not shorten a block |
| **Refusals** | Every request that must be refused changes nothing. 1,000 bad messages did not stop the service |
| **Callers** | Only the exact installed app and command are accepted. The same program signed differently, a changed app and another user are refused |
| **Limits on the service** | 17 of 17 forbidden actions refused, including network, other files, other system services and starting programs |
| **Brave** | 8 open tabs switched in 0.13 to 1.03 s. New visits in under 1 s. No tab closed in any test. After reconnecting, a change arrived within 1.2 s, 12 of 12 times in each run |
| **Ways around** | 13 tries, all blocked, with no request reaching the site. Also a slow page, a copied tab, an app window and a proxy |
| **Undo and exit** | 30 seconds and 10 minutes, measured by the service. Eight ways to put the sentence in without typing are refused |
| **Updating in a block** | The sites were never open. End time and exit wait stayed the same. Stopped after each of the installer's 32 steps, the block and the rescue script were still there |
| **Privacy** | No network code. No connection in a watched one-minute block. Only the listed files and fields |
| **Light** | All Holdfast programs together: 0.16% of one core and at most 88 MB, over 30 minutes in a block with 52 tabs. Allowed pages load as fast as without a block (32 and 33 ms). Measured with test builds; repeat on the installed product |

## Problems found and fixed while building

- The service crashed at its first tick, and launchd hid it by starting it again. The first tests did not notice.
- Pressing Back showed a blocked page again from Brave's page cache.
- Links on other pages led nowhere, because Brave drops a redirect to a file.
- A block page tab could pull the user back from another site.
- Three security reviews by agents that did not write the code found 1 serious and 5 moderate problems. All are fixed, and the last reviewer checked the fixes: no serious or moderate finding is open. The serious one was in the fix for an earlier finding.

## Known gaps

- **A site with an offline copy of itself** may be there for up to a tenth of a second on a new visit, before Brave switches the tab. Seen: 45 to 106 ms.
- **Brave's own history** lists the block pages, with the site and the time.
- **The extension** can be allowed on a site that is not on the list, and gives that back when the next block starts.
- **Any program of yours** can start a block, as it could run the command. The rescue script is the way out.

## Failed

None of the automatic tests.

## Not tested

**Needs your password, part 1 of `docs/manual-checks.md`:** the installer, the service and its limits as administrator; clearing macOS's name cache; V05 and V10 on the real Mac.

**Needs you in Brave, part 2:** the real approval question (E002, E210), your signed-in pages and drafts (E007), the helper in Chrome's administrator folder, "Allow access to file URLs" after loading by hand, Tor windows (E205), Safari (E102), real notifications (E306), setup without help (E311, U01).

**Needs restarts and waiting, part 3:** E105b to E105d, E305c, E401a, E401b, VoiceOver and keyboard (E309).

**Needs days of use, part 4:** two working days (Gate 1), the 14-day trial (E405, U05), a real break suggestion (E308).

**Not done:** a second macOS account (V06c), a real VPN (E204c), Safe Mode, Brave's sidebar, split view, reader view and picture-in-picture, a site opened by its number address, and Holdfast's switch under Login Items.

**On hold with the Safari extension:** R003, R004, R406 and their evals.

## Numbers

266 automatic tests: 226 for the Mac side and 40 in Brave, all passing on 27 December 2026. The service and its core are 842 lines. The limit is 1,000.
