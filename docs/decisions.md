# Decisions

"The maintainer" below is the person who runs the project and made the product decisions. Most of the code and the technical choices were made with Claude Code.

## Phase 0: test Mac

Recorded 25 December 2026, before any test.

| Item | Version |
| --- | --- |
| macOS | 27.2.1 |
| Chip | Apple silicon |
| Brave | 156.1.98.62 |
| Safari | 27.2 |
| Xcode | Not installed. Command line tools only, Swift 6.4.2 (6.4.4 since 29 December 2026) |
| Signing identities | None |
| VPN | None configured |
| Proxy | None configured |

## Phase 0: answers

This is the state on 26 December 2026, while the tests were running. Later answers are further down.

| ID | Answer so far | Still needed |
| --- | --- | --- |
| R001 | Yes in Brave, with secure DNS off, automatic and on. Yes in Safari. | None |
| R002 | Yes | A check in an everyday Brave, with the approval prompts recorded (E002) |
| R003 | On hold (Brave first) | None for Gate 0 |
| R004 | On hold (Brave first) | None for Gate 0 |
| R005 | Yes in Brave, with one open problem after a reload | The cause of that problem |
| R006 | Yes | None |
| R007 | No in Brave with a plain switch. Yes if the tab is unloaded first. | Real unsent posts while signed in (E007) |
| R008 | Yes, including as administrator | None |
| R009 | No in Brave with the extension’s own page. Yes with a page stored as a file. | A repeat in an everyday Brave (E009) |

### R001: hosts file entries

**Yes in Brave and Safari.** Tested on 26 December 2026. The maintainer added the 19 site pack hostnames to `/etc/hosts`, with `0.0.0.0` and `::` for each. The file matched the backup plus the entries exactly, and macOS sent all 19 names nowhere.

| Brave secure DNS | 23 blocked addresses | Netflix, GitHub, Wikipedia, Apple, t.co |
| --- | --- | --- |
| Off | None loaded | All loaded |
| Automatic | None loaded | All loaded |
| On (Cloudflare) | None loaded | All loaded |
| On, pointed at a dead server | None loaded | None loaded |

- The 23 addresses are the 19 hostnames, plus `reddit.com/r/all` and LinkedIn’s feed, messages and jobs. Each failed with `ERR_CONNECTION_REFUSED`.
- The last row proves that the secure DNS setting was in force. Brave checks the hosts file first even then.
- `uk.linkedin.com` loaded in the first three cases. This is expected, because the hosts file has no wildcards. The extension covers it.

**Safari:** the maintainer opened x.com, reddit.com and linkedin.com in new tabs and reported that they failed. No screenshot was taken. The maintainer then restored the hosts file, and it matches the backup.

**Limits of this test:** Brave used a throwaway profile, with no VPN or proxy.

Evidence: `phase0/brave/r001.mjs`.

### R002: switching open tabs in Brave

**Yes.** Tested with a real Brave window in a throwaway profile, logged out. The extension had only the permissions in the brief, with access to x.com, twitter.com, reddit.com and linkedin.com.

| Round | Blocked-site tabs (3 normal, 3 private) | All switched after | Tabs before and after |
| --- | --- | --- | --- |
| 1 | 6 | 56 ms | 9, 9 |
| 2 | 6 | 70 ms | 17, 17 |
| 3 | 6 | 60 ms | 25, 25 |

- The unrelated tabs did not change. Their addresses, marked `CANARY8842`, never reached the extension.
- New visits to `reddit.com/r/all`, `uk.linkedin.com` and `x.com/home` went to the block page. `netflix.com` and `notreddit.com` loaded.
- A Google search for “reddit.com” reached Google, which showed its automated-traffic page. The search results themselves were not tested.
- After the block ended, reddit.com loaded again.
- **Limits of this test:** the test harness triggered the extension directly, so the times exclude the helper and the file. The extension was loaded through Brave’s debugging interface with private access already on, so no approval prompts were seen or recorded.

Evidence: `phase0/brave/r002.mjs`.

**Found on the way:** the normal and private copies of the extension share one set of redirect rules. When both wrote the rule at once, one failed with “Rule with id 1 does not have a unique ID”. Only one copy should write rules.

### R005: reading the current block from a file

**Yes in Brave.** A small helper watched a read-only file and passed its contents to the extension. After the file changed, three tabs were on the block page within 62, 44 and 76 ms. The helper has no code that writes a file or contacts a service.

**Open problem.** In one run, after the extension was turned off, turned on and reloaded, the next file change did nothing for 6 seconds. The cause is not known. It could be the test or the way the extension reconnects to its helper. Holdfast must recover from this, so it needs an answer before Phase 2.

**Limits of this test:** the file belonged to the user, not to root. Safari is not tested.

Evidence: `phase0/brave/r009.mjs`, `phase0/brave/bridge.py`.

### R006: clock through sleep

**Yes.** Measured from 25 to 26 December 2026, over 30 hours that included 12.8 hours of sleep. The Mac was not restarted.

| Clock | Time measured | Difference from real time |
| --- | --- | --- |
| Real time | 108,110.6 s | None |
| Continuous clock | 108,110.1 s | 0.5 s |
| Clock that stops during sleep | 62,082.9 s | 46,027.7 s |

The Mac’s own time was within 0.01 seconds of Apple’s time server when this was read. The difference is inside the 2-second limit in E006. Many sleeps were covered, not one timed 5-minute sleep.

Evidence: `phase0/clock/clock.swift`. Run `clock start FILE`, wait, then `clock check FILE`.

### R007: pages with unsent text

**No, with a plain switch.** Reddit, LinkedIn and X were each given a “Leave site?” handler and a click. Three seconds after the block started, all three were still showing the site. Brave told the extension that every switch had succeeded, so that answer cannot be trusted.

**Yes, if the tab is unloaded first.** Calling `chrome.tabs.discard` and then switching moved all three tabs to the block page, including the one in front. No tab closed. It needs no extra permission. The tab gets a new internal ID, and unsent text is lost without a warning, which the brief already accepts.

**Order does not matter.** A tab held by the warning also switched when it was unloaded after a failed plain switch. This was checked on one normal and one private tab, and both kept their place in the window.

**The approved order works end to end.** A test extension switched each tab first, checked it, and unloaded only the one held by a warning. That took 1.5 seconds, inside the 2-second limit but close to it. Checking sooner than every half second would shorten it. Evidence: `phase0/brave/hand-check.mjs`.

**Limits of this test:** the handler was simulated on logged-out pages. Whether X and LinkedIn show the warning for a real draft is not tested. Safari is not tested.

Evidence: `phase0/brave/r007.mjs`, `phase0/brave/r007b.mjs`, `phase0/brave/r007c.mjs`.

### R008: limits on the service

**Yes, both as an ordinary user and as administrator.** The maintainer ran the administrator test on 26 December 2026 (`uid 0`), and all ten results were as wanted. With a macOS sandbox profile, the test program was refused all of these: connecting out, sending a UDP packet, listening on a port, looking up a name, reading a file in the home folder, writing another file and running a shell. It could still read a copy of the hosts file, write a temporary copy and swap it into place. Without the profile, all ten actions were allowed.

A temporary launchd service under the same profile still answered a command over XPC, and its network connection was refused. The job was removed afterwards.

- Apple marks the `sandbox-exec` tool as deprecated, so this needs re-testing after macOS updates.
- Clearing the system name cache from inside the limits is not tested.

Evidence: `phase0/limits/`.

### R009: do block page tabs stay open?

Three tabs on the block page in Brave, in a throwaway profile. One run of each.

| Step | Extension’s own page | Page stored as a file |
| --- | --- | --- |
| Turn off | **All 3 closed** | All 3 stayed |
| Reload | **All 3 closed** | All 3 stayed |
| Update | Not tested: setup failed (see R005) | All 3 stayed |
| Remove | Not tested: setup failed (see R005) | All 3 stayed |

**The extension’s own page fails R211, so the brief’s fallback is needed in Brave.** “Update” here means that the extension’s files changed and it was reloaded. The test did not confirm the new version number.

**The fallback also covers new visits.** A redirect rule pointing straight at the file was accepted and worked for an open tab and a new visit, in normal and private windows.

**Limits of this test:** the extension had “Allow access to file URLs” on, which the debugging interface set. Whether a manual install has it on, or needs an extra step from the user, is not tested. Safari is not tested, and may not allow a redirect to a file.

Evidence: `phase0/brave/r009.mjs`, `phase0/brave/r009b.mjs`.

### P06: recognizing the app without an Apple ID

**Yes.** A temporary service was told to accept one exact build by its code hash, using Apple’s `setConnectionCodeSigningRequirement`. The app was signed on this Mac, with no Apple ID.

| Caller | Result |
| --- | --- |
| The exact build, and an unchanged copy of it | Accepted |
| Same program and name, signed differently | Refused by the service |
| Altered after signing | Stopped by macOS before it ran |
| Signature removed | Stopped by macOS before it ran |

**Limits of this test:** the service ran as an ordinary user, not as administrator.

Evidence: `phase0/limits/identity.swift`.

### Site pack hostnames

Confirmed: all 19 hostnames in the brief resolve and respond. None needs removing. Whether more are needed is part of R001.

### Where Brave looks for the helper

**In Google Chrome’s folder.** Brave did not find the helper’s manifest in its own profile folder. It did find it in `~/Library/Application Support/Google/Chrome/NativeMessagingHosts`. The test file was deleted afterwards. Its program file also names `/Library/Google/Chrome/NativeMessagingHosts`, which only an administrator can change, so that is the one to use under P05. That second folder is not tested.

## Changes to the brief

Approved by the maintainer on 25 December 2026 and applied to `docs/brief.md` and `docs/blocking-approach.md`. Eval V01d in `docs/evals.md` now says “from Holdfast’s own installed files”.

| Choice | Why | Rejected |
| --- | --- | --- |
| Switch a tab first. If its address has not changed, unload it and switch again. | A “Leave site?” warning stops a plain switch, and Brave still reports success. | Closing the tab, which is never allowed. Listing it as a known gap. |
| Only the normal-window copy of the Brave extension writes redirect rules. | Both copies share the rules and clashed. | Letting both write. |
| Register the helper in `/Library/Google/Chrome/NativeMessagingHosts`. | Brave looks in Chrome’s folder. This one can be changed only by an administrator (P05). | The per-user folder, which any program running as the user can change. |
| In Brave, the block page is an installed file. | Tabs on the extension’s own page closed (R009). | The extension’s own page. |

### Brave first

Decided by the maintainer on 25 December 2026. Holdfast gives full blocking in Brave. Safari gets the hosts file only, for now.

- **Why:** the Safari extension needs Xcode, an Apple ID and signing again about once a year.
- **Rejected for now:** installing Xcode and testing the Safari extension in Phase 0.
- **What follows:** R003, R004 and R406 are on hold. The service recognizes the app by its code hash instead of an Apple signing team.
- **Not changed:** `docs/evals.md` still expects the Safari extension and nine answers.

Still open:

- How the file page learns the site and end time without a request or a new stored field.
- Whether a manual install needs “Allow access to file URLs” turned on.
- Whether the administrator-only helper folder works. Only the per-user one was tested.

## Build choices

Made while building, from 26 December 2026.

### Signing: hardened runtime on every program

**What:** `codesign --sign - --options runtime`. **Why:** without it, a test library loaded through `DYLD_INSERT_LIBRARIES` ran inside a locally signed program without changing its code hash, so any program could have borrowed the trusted command's identity (P06). With it, the library was ignored. **Rejected:** a plain local signature.

### Menu bar app: AppKit

**What:** plain AppKit. **Why:** SwiftUI's `@State` needs a macro that ships only with Xcode. **Rejected:** installing Xcode.

### Hosts file: section at the top, every line tagged

**What:** Holdfast's section goes above everything else, and each generated line ends with `# holdfast`. **Why:** nothing after it needs changing, so a missing final newline survives, and stray lines can be found if the markers are damaged. **Rejected:** a section at the end, which has to add and later remove a newline.

### Extension: a short stop between the rule and the block page

**What:** the redirect rule points at an empty page inside the extension. The extension sees that tab arrive and points it at the block page file. Tabs that are already open go straight to the file.

**Why:** Phase 0 tested typed addresses only. When a page itself leads to a blocked site (a link, a script or a new window), Brave silently cancels a redirect to a file. The site stays blocked, but the click looks dead or leaves an empty tab.

| Way of arriving, redirect rule set | Straight to the file | Through the short stop |
| --- | --- | --- |
| Typed address | Block page | Block page |
| Link clicked on another site | Nothing happens | Block page |
| Script changes the address | Nothing happens | Block page |
| New window from a page | Empty tab | Block page |
| Script in an empty tab | Nothing happens | Block page |

- The stop page has to be visible to web pages (`web_accessible_resources` for all addresses). That gives Holdfast no access to those pages. With `use_dynamic_url`, a website that looked for the extension could not find it.
- The site and end time travel after a `#` in the address, so nothing is requested or stored. This answers an open question above.
- "Allow access to file URLs" was already on after loading the extension from a folder. Loaded through the debugging interface, so an install by hand must confirm it.
- **Limits of this test:** headless Brave, throwaway profile, a local stand-in for the websites, one run each. Private windows not tested.
- **Risk:** if the extension is turned off in the few milliseconds a tab spends on the stop page, Brave would close that tab.

### Extension: unload an open tab before switching it

**What:** the extension unloads a blocked tab first (`tabs.discard`), then points it at the block page. If unloading fails, it switches the tab anyway and checks the address. **Why:** the order approved on 25 December (switch first, unload only if a warning holds the tab) leaves the old page in Brave's page cache. Pressing Back showed the blocked page again within 30 ms, without asking the network. With the unload first, Back led to the block page. What the user sees is otherwise the same: the tab stays open and unsent text is lost, as already accepted. **Rejected:** switching back whenever the old page reappears, because the page would flash up each time.

Tested once per order, in a throwaway headless Brave with a stand-in site.

### Building and testing

**What:** `make test` builds the release and test versions, signs copies of the programs, then runs every test. **Why these details:** Swift's debug builds carry a permission (`get-task-allow`) that lets any program take over a trusted caller, and signing a fresh copy removes it. Clean test builds sometimes failed to find the testing macros until their folder was named in the build command. Two builds of the same source have different code hashes, so the installer must record the hashes of the files it installed. **Rejected:** signing in place, and rebuilding to work out a hash.

### Service: how it is put together

**What:** one class holds the block and runs on one queue, once a second. launchd starts it under `sandbox-exec` when someone calls, at startup, and after any crash. It stops after 20 idle seconds. **Why:** tested on 26 December 2026 as an ordinary user with a real launchd job, the shipped limits and the caller check together, which Phase 0 had only tested apart. A start took 0.12 s. After a kill it was back in 10 s. A probe under the same limits was refused 14 of 14 forbidden actions. **Not tested yet:** the same as administrator, and clearing the real name cache.

### Service: no access to the automatic time setting

**What:** the brief's technical note says to credit switched-off time only when automatic time is on. The service credits it always, and does not read the setting. **Why:** reading it needs access to another system file, which rule P11 forbids. A changed clock is noticed within a second and saved, so changing it before a restart gains nothing. **What is left:** changing the clock from Recovery, or in the second before a power cut. Both need the administrator password. **Rejected:** widening P11.

### Installer: checked copies, one step per file

**What:** `make install` builds as the user, then asks for the password once. The administrator part copies everything to a folder only root can open, checks each copy against the list made after the build, and works only from the copies. It proves that the new service starts before it stops the old one, replaces files one at a time with `rescue.sh` first, and puts the old version back if anything fails. **Why:** the project folder can be changed by any program of the user, so nothing in it can be trusted once the administrator part begins. Tested on a pretend disk by stopping it after each of its 16 steps, by failure and by kill. **Not tested yet:** as administrator on the real Mac. **What is left:** a hostile program already running as the user could change the source before the build. **Rejected:** Apple's installer packages, which add tools and hide the steps.

### Undo, exit and counts: where each is kept

**What:** undo lives only in the service's memory. The emergency exit's ready time is in the block's record, on the clock that nobody can change, and a restart of the Mac or an odd value means a full new wait. Turning visit counts off locks the counts file. **Why:** no new stored field, and Brave's helper needs no access to the app's settings (P12). **Rejected:** letting the helper read the settings.

### Updating during a block

**What:** the installer checks that the new service understands the running block, replaces files one at a time, then asks launchd to restart the service in one request. **Why:** stopping and starting it separately has a moment in which a killed installer would leave the block with nothing to end it. Tested with a real launchd job: the sites were never open, and the end time and exit wait stayed the same. The new service answered after 10 seconds. An update that changes the launchd file has to wait for the block to end.

### Where Brave finds the helper, answered

`/Library/Google/Chrome/NativeMessagingHosts` works. On 27 December 2026 an everyday Brave started Holdfast's helper from there, and the extension reported that it is on.

### Where the app lives

**What:** `Holdfast.app` is in `/usr/local/libexec/holdfast/`, which only an administrator can change. `/Applications` gets a link to it. **Why:** every administrator account can write to `/Applications` without a password. Security review 3 showed that uninstalling could then be tricked into deleting other files as administrator. Now nothing in `/Applications` is ever trusted, written into or deleted, except Holdfast's own link. **Rejected:** checking the folder first, because it can be swapped after the check.

### After security review 3

Fixed: M1, L1 to L7 and L9, and notes N6 and N9 in part. **Left open at the time (L8, closed later by chunk 9):** the extension can be allowed on a site that is not on the list, and gives that back only when the next block starts. Closing this needs Brave's helper to read the saved list, which rule P12 does not allow today.

### Private windows in Brave need a separate switch

Brave runs an extension in private windows only after the user turns on "Allow in Private". **While it is off,** the extension does not run there. New visits are still blocked by the hosts file, with Brave's own error and no block page. A VPN would get around that, and an open private tab would not switch. Holdfast's status keeps saying that private windows need attention. The private window parts of E002, E201, E202 and B02 have run only in a throwaway Brave, not in an everyday one.

### Decided by the maintainer on 27 December 2026

1. Brave's helper may also read the saved list (P12 changed). Built in chunk 9.
2. The evals match what was built: E310 expects 3 visits, E311 covers Brave, and three accepted limits are added. The maintainer approved this change to `docs/evals.md`.
3. Time the Mac is off always counts towards a block (technical note in the brief changed).
4. The four open choices in the evals keep their default values.
5. The Safari extension stays on hold.

### Extension: block the visit instead of redirecting it (chunk 10)

**What:** the rule for new visits blocks them. Brave shows its own error under the site's address for about 0.1 s, and the extension then moves the tab to the block page. After the block, a button on the block page goes back in the tab's own history. This replaces "a short stop between the rule and the block page" above. `hop.html` stays, for rules that version 0.1.0 left in Brave. **Why:** pages that were open in tabs, such as LinkedIn profiles, were lost. The redirect erased the site's address from the tab's history, both for a page first opened in a block and when Back was pressed. **Security:** Holdfast keeps no address, in memory or on disk. The block page's address gains only `back=1`. Brave's own History list no longer gets the pages that were blocked.

| Rejected | Why |
| --- | --- |
| Put the address in the block page's address or the extension's storage | Breaks P03 |
| Remember it in the extension's memory | Lost when Brave or the worker restarts |
| Load every page again when the block ends | Many tabs would call the site at once, without the user asking |
| Let the extension go back (`tabs.goBack`) | Brave skipped the page, because it was left without a click |

### Extension: a new version needs a new file name

**What:** the worker is called `worker-<version>.js`, and `R211_workerNameFollowsVersion` fails when the code changes without a new version. **Why:** measured on 27 December 2026. After an update, Brave kept running the old worker through three restarts, even with a higher version number. With only a new file name it ran none. With both, the new one ran after one restart. So the promise in R211 ("an update takes effect the next time you open the browser yourself") was not true before. **Not tested:** an extension that was loaded by hand, as a normal install is. If the old worker stays there, the reload arrow in `brave://extensions` starts the new one. **Rejected:** reloading the extension from Holdfast's code (R211).

### Visits in the first 1.5 seconds of a block

They are blocked, but not counted. A new visit now looks like a tab that was already open, which is not a visit.

### Extension: access to a removed site (chunk 9, closes L8 of security review 3)

**What:** Brave's helper passes on the saved list too, and the extension gives back access to every single site that is neither on the list nor in the block. While the list is unknown, it takes nothing. **Why:** the maintainer approved the change to P12. **Not given back:** access to all sites. Removing that also takes X, Reddit and LinkedIn away, and only the user can give them back. Holdfast never asks for it, and Brave's settings could not create it in tests. **Rejected:** storing the list in the extension, because P02 allows only the running block there.

### The look: Plain words (chunks 11 to 13)

**What:** the maintainer chose this look on 28 December 2026 from three options, and asked for times smaller than the heading and no gap under the menu bar. `docs/plan/look.md` holds it. **Why:** it uses only macOS's own font and colours, so `R309_systemColoursOnly` stays. **Rejected:** Tide (an illustrated sea) and Tape (a steel tape measure). Both needed their own colours.

### The menu is a panel of our own (chunk 11)

**What:** a borderless window opened through `NSStatusItem.expandedInterfaceDelegate`, new in macOS 27. It takes the keyboard but does not bring Holdfast to the front. **Why:** macOS decides where a standard menu opens, and leaves a gap under the menu bar. A standard menu also cannot show a large sentence. **What is lost:** press, drag and release in one move, and typing a letter to jump to a line. **What macOS leaves out:** a click on the icon while the panel is open brings no signal, although the documentation reads as if the session would end. The panel closes itself on that click. **Security:** it watches mouse clicks outside, which needs no permission. It never watches keys, and `R301_noKeyWatching` checks that. **Rejected:** `NSPopover` (an arrow and a gap), and opening it from the button's own action, which Apple's header advises against. That stays the fallback.

**Half a second without clicks when rows change.** Undo goes away after 30 seconds, and "15 min" moves into its place. Added time cannot be undone, so a late click must do nothing.

### One framework for the windows (chunk 12)

**What:** every window is a `Panel`: one large sentence, quieter parts below, a middle that scrolls on a low screen, and buttons that stay in sight. The round buttons are drawn, because macOS's own come in other heights. A button is filled exactly when Return presses it. **Small grey words** use macOS's grey with its own `pressed` effect: plain, it has a contrast of only 3.9 to 1 in light mode. **Rejected:** SwiftUI, whose `@State` needs Xcode.

### The exit sentence is typed over (chunk 12)

**What:** the field shows the sentence in grey and darkens each right letter. Wrong ones turn red and are underlined. **Security:** other programs meet the cell of a field and not the field. Before this, one could set the cell's value to the whole sentence while another control had the keyboard, and `End the block` accepted it. Setting the selected text through the cell got in as well. Refusing each way one by one was not enough, so the editor now keeps what came from key presses, and throws out any other text (`R305_onlyTheEditorCounts`, `R305_noWayAroundTyping`). It stays a pause for thought and not a lock: a program with Accessibility permission can still press keys.

### The icon, and one more folder in the app (chunk 13)

**What:** our own white hand on blue, drawn by `scripts/icon.swift`. **Why not Apple's hand symbol:** its terms do not allow it in app icons. **What the installer gained:** the folder `Contents/Resources`, and a failed update now removes the folders it made. **Rejected:** leaving the icon out of the app, which would keep macOS's blank placeholder in notifications and Login Items.

### The extension keeps version 0.3.0 (chunk 13)

**What:** only pages, styles, pictures and the icon entries in the manifest changed. **Why:** the rule about versions is for the worker's code, which is the same. Brave took a changed manifest with the same version after one restart, measured with an extension loaded from the command line. **Not tested:** one loaded by hand.

### Every page opens under the hand (chunk 14)

**What:** the pages are now borderless windows like the panel. They open in its place, stay above other apps, and close when the user goes elsewhere. One function, `Controller.change`, opens and closes everything, so never more than one thing is open. Setup stays while the user works in Brave, and can be dragged. **Why:** on 29 December 2026 the maintainer reported that pages opened in the middle of the screen, had to be closed by hand, and got lost behind other apps. **Window level:** pages sit at macOS's floating level. The panel's own level is higher and would hide macOS's question about notifications. **The hand stays lit** because macOS's session for the icon is kept while pages take each other's place. **Rejected:** bringing Holdfast to the front for each page, because the app in use would lose its place, and showing Holdfast in Command-Tab, which nobody asked for.

**What is kept when a page closes:** a half-typed address for 10 minutes, and the step in Setup. In memory only. The exit sentence starts empty each time, because typing it whole is the pause.

**Command-V, C, X and A now work in Holdfast's fields.** They never did, because Holdfast has no menu bar of its own, and macOS sends these keys through the Edit menu. The page's window handles them. In the exit sentence, Command-V is refused with the same note as before. **Rejected:** a hidden Edit menu, to which macOS may add its own items, such as dictation.

**`make install` opens the app with `open -g`.** The page then leaves the keyboard in Terminal, where `check-install.sh` asks for a password next. This runs after `sudo -k`, without administrator rights, and changes nothing that is installed.

### Swift 6.4.4 (29 December 2026)

**What:** `.swift-version` names 6.4.4. **Why:** Apple's command line tools updated themselves that day, with macOS 27.3.1, and `make` builds only with the named version. **Tested with it:** all 313 Swift tests pass, and in Brave only `B09_braveApp` failed in the last run. It and `R207_endedWhileClosed` failed before this change too. **The rule** is to change the version only after every test passes. The maintainer accepted this exception.
