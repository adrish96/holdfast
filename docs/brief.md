# Holdfast product brief

Written 25 December 2026, last changed 30 December 2026. "You" means the person who uses Holdfast.

## What we are building

Holdfast is a Mac app that blocks X, Reddit, LinkedIn and any site you add, in Brave and Safari, for a time you set. When a site is blocked, every page on it is blocked. Holdfast has no server, no account and no network connection of its own, and you can read all of its code.

### Why build it

The reason is proof, not a known leak. Cold Turkey’s [privacy policy](https://getcoldturkey.com/privacy) (effective 15 October 2026) says it does not collect your settings, web history or blocked sites. Its [user guide](https://getcoldturkey.com/support/user-guide) says settings and statistics stay on your computer.

Three facts still support building it:

- **You cannot check the claim.** The software is [proprietary](https://alternativeto.net/software/cold-turkey/about), and the policy mentions no independent audit.
- **Some data does leave your Mac.** The app may check for updates at launch. A blocked visit may redirect to a page on Cold Turkey’s website, which receives the app version and purchase status. Those requests can sit in security logs for up to two months.
- **The extension needs wide access.** The user guide asks for site access to be set to all sites.

### The alternative to building

[SelfControl](https://github.com/SelfControlApp/selfcontrol) is a free, open-source Mac blocker that already does timed, whole-site blocks. It is the real competitor, because it also needs no account. Use it now if you need blocking before Holdfast is ready.

Holdfast is worth building for four things: it [is designed to work with a VPN](https://github.com/SelfControlApp/selfcontrol/wiki/FAQ), which SelfControl says it does not; it blocks tabs that are already open; it explains itself on a block page; and it has a deliberate way out. These are important aspects, so the decision is to build.

## The user and the job

The job: **when I sit down to work, keep me off the feeds I open by reflex, without locking me out of something I really need.**

Version 1 is for a person on an Apple silicon Mac who is comfortable running an install script. The opponent is that same person ten minutes later, acting on impulse. Holdfast is a strong speed bump, not a prison: an administrator can always remove software from their own Mac.

From Phase 5, Holdfast is also for people who are not: Mac users of Brave or Chrome who want a free, open-source alternative to Cold Turkey for blocking websites.

These five moments are assumptions drawn from the research.

| Moment | What Holdfast must do |
| --- | --- |
| **Reflex.** New tab, type “x”, press Enter. | Stop the page before the feed appears. |
| **Already open.** Reddit has been in a tab since this morning. | Switch that tab to the block page when the block starts. |
| **Bargaining.** “I’ll just check my LinkedIn messages.” | Block the whole site, and make the way out slow enough for the urge to pass. |
| **Forgetting.** You are an hour in and never started a block. | Start in two clicks. |
| **Overdoing it.** You have worked for hours without stopping. | Suggest a break. |

The last row comes from evidence. In a [Microsoft field study](https://www.microsoft.com/en-us/research/?p=452322) of 32 information workers, blocking raised self-rated productivity and focus. People with less self-control also worked longer without breaks and reported more stress.

### Success after a 14-day trial

These targets are proposals. The trial in the evals measures them.

- You use Holdfast on at least 8 of 10 working days.
- You use the emergency exit in fewer than 1 in 10 blocks.
- You never need the rescue command.
- No site outside your list is ever blocked.

## Scope

Version 1 covers three of the four features on Cold Turkey’s [free plan](https://getcoldturkey.com/pricing/). It leaves out exceptions and adds a safer exit.

| Capability | Cold Turkey Free | Holdfast v1 | Phase |
| --- | --- | --- | --- |
| Block websites | Yes | Yes, whole sites only | 1 |
| Timed blocks | Yes | Yes, 1 minute to 12 hours | 1 |
| Lock until the timer ends | Unclear (see research.md) | Yes, always | 1 |
| Block tabs that are already open | Not checked | Yes, in Brave and Safari | 2 |
| Block page | On Cold Turkey’s website | Stored on your Mac | 2 |
| Works with a VPN | Not checked | Yes, in Brave and Safari | 2 |
| Emergency exit | Depends on the lock: random text, a restart or a password (Pro). A timer lock cannot be changed until it ends. | Yes, after a 10-minute wait | 3 |
| Statistics | Blocks and time used | Daily count of blocked visits per site, nothing else | 3 |
| Website exceptions | Yes | No. A blocked site is blocked completely. | None |

### Not in version 1

- **Exceptions for single pages.** LinkedIn messages are blocked along with LinkedIn. This keeps the rules simple and removes the easiest excuse.
- **Access to all your browsing.** Holdfast’s browser extension can reach only the sites on your list.

* **Schedules, app blocking, passwords, allowances and Pomodoro.** These are paid features in Cold Turkey. Add one only if the trial shows you miss it.
* **Time spent on sites.** Measuring it means watching your browsing, which defeats the purpose.
* **iPhone, Windows and sync.** Sync needs a server or a shared account.
* **Automatic updates.** They need a network connection. You update by pulling the code and rebuilding.
* **A signed download and the Chrome Web Store.** They come afterwards, in Phase 5.

### Brave first

Decided on 25 December 2026: Holdfast gives full blocking in Brave. Safari gets basic blocking from the hosts file for now.

Added on 29 December 2026: Chrome is to get the same full blocking as Brave (R508). Until then it gets basic blocking from the hosts file, like Safari.

- **What Safari does for now.** New visits to a blocked site fail with Safari’s own error, not the block page. Tabs that are already open may keep working until you reload them. A VPN or Private Relay may bypass the block.
- **How to read this brief.** Anything that needs the extension, or that says “each browser” or “both browsers”, applies to Brave only. The hosts file still covers Safari.
- **Status.** The status screen lists Safari as “basic cover only” (R307).
- **On hold.** R003, R004, R406 and the Safari extension wait until you choose to add them. They need Xcode and a free Apple ID.

## Architecture

A small extension in Brave and Safari does the blocking. The hosts file blocks the same sites underneath, as a backup. `blocking-approach.md` compares the ten options considered.

```text
Menu bar app, command --(identity checked every time)--> holdfastd
                                                         (administrator rights, only during a block)
holdfastd --> hosts file ------------------------------> Brave, Safari (backup layer)
holdfastd --> current block: sites, end time; saved list: sites
both --(read only)--> Holdfast extension -------------> switches blocked tabs to the block page

The extension sees only sites on the list. It cannot send anything to holdfastd.
No Holdfast part connects to the internet. There is no server.
```

### How the layers work

|  | Layer 1: extension | Layer 2: hosts file |
| --- | --- | --- |
| What it does | Switches open tabs and new visits to the block page | Tells macOS that a site’s name leads nowhere |
| Where | Brave and Safari, including private windows but not Brave’s Tor windows | Every browser and app that uses macOS name lookup |
| Its strength | Works through a VPN, on open tabs and on every subdomain | Still blocks if the extension is turned off |
| Its gap | You can turn it off in the browser | A VPN, proxy or secure DNS can bypass it, and open tabs may keep running |

### What approving a site means

The extension starts with no access to anything. Each browser asks you before it can reach a site.

- **At setup:** one approval in Brave and one in Safari, covering X, Reddit and LinkedIn together.
- **When you add a site to your list:** one approval for that site in each browser.
- **When you start a block:** nothing to approve.

You never approve sites that are not on your list, because Holdfast never touches them. Phase 0 records the exact prompts, which each browser controls.

### Decisions already made

| Decision | Reason |
| --- | --- |
| Extension limited to your list | The browser itself keeps Holdfast away from other sites, history, cookies and saved passwords. |
| No macOS permission to control browsers | It would expose every tab. It is not a fallback either. |
| The browser side can only read the current block and the saved list | If an extension were hijacked, it still could not send anything to the service. |
| The service runs only during a block | A service that is not running cannot be attacked. SelfControl does the same. |
| No password to start a block | A false start could only block sites on a list, and there is always a way out. Installing, updating, uninstalling and rescue all need your administrator password. |
| No blocking by server address | It would also block other sites on the same servers. |
| Everything in Swift, except the extension | Native, with no third-party packages. The extension is plain JavaScript. |
| Sign on this Mac, without an Apple ID | Only the Safari extension needs an Apple ID, and it is on hold. The service instead accepts only the exact build that was installed, recognized by its code hash. |
| Never close a tab or window | Your tabs are yours. Blocking only ever changes what a tab shows. This covers normal, private and Tor windows in every browser (R211). |

### Block states

1. **Idle.** Nothing is blocked.
2. **Blocking.** The list is blocked until the end time. You can add sites or time. After the first 30 seconds, you cannot undo or remove anything.
3. **Exit wait.** You asked for the emergency exit. Blocking continues through the 10-minute wait.
4. **Idle.** The timer ended, or you confirmed the exit after the wait.

## Ending a block early

Every block can be ended early, but never on impulse. The delay is there to let an urge pass without trapping you.

| Way out | When to use it | What it takes | Requirement |
| --- | --- | --- | --- |
| Undo | You started a block or added a site by mistake | One click, within 30 seconds | R304 |
| Emergency exit | You really need a blocked site | A 10-minute wait, then a typed sentence | R305 |
| Rescue script | Holdfast is broken or stuck | A Terminal command and your administrator password | R108 |

### How the emergency exit works

1. Choose “Emergency exit” in the menu. The 10-minute wait starts, and every site stays blocked.
2. Cancel at any time to go back to the block. Its end time does not change.
3. After 10 minutes, type the sentence shown: “I am choosing to stop working now.” Pasting is disabled. There is no time limit: the exit stays ready until you use it, cancel it or the block ends.
4. The whole block ends. There is no way to unlock a single site.

Restarting the Mac starts the 10-minute wait again. If the block’s own timer ends first, the block simply ends.

### What does not end a block

Quitting the app, restarting the Mac, changing the clock, editing the hosts file and uninstalling do not end a block (R105, R106, R111, R401).

### Before Phase 3

Undo and the emergency exit arrive in Phase 3. Until then, the rescue script is the only way out, so blocks are limited to 2 hours (R107).

## Privacy and security rules

These rules apply in every phase. Breaking one fails the build, whatever else works.

### Privacy

| ID | Rule |
| --- | --- |
| P01 | No Holdfast process or extension makes a network request, and none listens on a network port. This includes update checks, crash reports, fonts and images. |
| P02 | Holdfast stores only the data in the table below, only in those places. |
| P03 | The extension has access only to sites on your list. It never asks for permission to read page contents, cookies, history or all tabs. Full addresses are never written to disk or to any log. |
| P04 | The shipped product contains no third-party code. Development tools are pinned to exact versions. |
| P07 | One command, `holdfast erase`, deletes all stored data when no block is running. |
| P08 | One command, `make verify-privacy`, scans the code, watches for network activity during a test block and prints a pass or fail. |

### Protecting the background service

The service has administrator rights, so a hijack there would be worse than anything the extension could do. These rules keep it small, isolated and hard to talk to. `research.md` shows which come from SelfControl and Cold Turkey, and which go further.

| ID | Rule |
| --- | --- |
| P05 | Only the background service runs with administrator rights. All program and extension files can be changed only by an administrator. |
| P06 | The service accepts commands only from Holdfast’s own signed app and command. macOS checks the caller’s signature [on every connection](<https://developer.apple.com/documentation/foundation/nsxpclistener/setconnectioncodesigningrequirement(_:)>). Older, weaker versions are refused. |
| P09 | The service checks every input itself, even if the app already has. It knows a short, fixed list of commands. It accepts no file paths and never uses a shell. A refused command changes nothing. |
| P10 | The service runs only while a block is running. It stops within 2 minutes of going idle. |
| P11 | macOS denies the service any network access, and any file except its own data and the hosts file. |
| P12 | The extension and its helper can only read the current block and the saved list. They have no way to send anything to the service. |
| P13 | The service is short enough to read in one sitting: under 1,000 lines. A second agent that did not write it reviews it for security before Gate 1, and again after any change. |

No design makes a hijack impossible. These rules mean an attacker would already need administrator rights, or a flaw in macOS itself.

### Everything Holdfast may store

| Data | Fields | Where | Kept for |
| --- | --- | --- | --- |
| Site list | Domain | `/Library/Application Support/Holdfast/list.json` | Until you delete it |
| Block record | Sites, start, end, exit-wait time, clock checkpoint | `/Library/Application Support/Holdfast/state.json` | Until the block ends |
| Current block, for the browsers | Sites, end time | `/Library/Application Support/Holdfast/current.json`, readable only by you | Until the block ends |
| Extension status | Browser, on or off, sites allowed, last seen | `~/Library/Application Support/Holdfast/status.json` | Until replaced |
| Blocked visits | Domain, date, count | `~/Library/Application Support/Holdfast/counts.json` | 30 days |
| Preferences | Presets, notifications, counts on or off | `~/Library/Preferences/local.holdfast.app.plist` | Until you delete it |
| Inside each extension | Sites, end time | The browser’s own extension storage | Until the block ends |

During a block, the hosts file also holds the blocked domains between two marker lines. Holdfast never changes a browser’s own settings.

## Phases

Each phase leaves you with something usable. The next phase starts only when the gate passes and you approve it. Every requirement has an eval with the same number: R101 is tested by E101.

### Phase 0: Prove the risky parts

Write throwaway tests on your Mac and record each answer in `docs/decisions.md`. First record the versions of macOS, Brave, Safari and Xcode. No product code yet.

This phase does not need Xcode or an Apple ID while the Safari extension is on hold.

| ID | Question | If the answer is no |
| --- | --- | --- |
| R001 | Do hosts file entries stop X, Reddit and LinkedIn in Brave and Safari, with Brave’s secure DNS both off and on? | Record the case. The extension covers it. |
| R002 | In Brave, can an extension with access to three sites switch their open tabs to its own page within 2 seconds, in normal and private windows? | Stop and propose a new plan. |
| R003 | Does the same work in Safari, including when Safari has been idle or opens in the middle of a block? | Safari falls back to the hosts file, and you reload open tabs yourself. |
| R004 | Does a Safari extension signed with a free Apple ID stay on after quitting Safari, restarting the Mac and installing a new build? | You choose between a paid Apple account and the hosts file alone in Safari. |
| R005 | Can both extensions learn the current block from a read-only file, without contacting the service? | Design a separate read-only channel, and ask for approval. |
| R006 | Does a continuous system clock keep correct time through sleep? | Choose another tamper-resistant time source. |
| R007 | When a page has unsent text, does the tab still switch? Record any “Leave site?” warning. | Find a way past the warning, or list it as a known gap. |
| R008 | Can the service run while macOS denies it network access and all other files? | Record which limits work. Test the rest at every gate. |
| R009 | Do tabs showing the block page stay open when the extension is turned off, reloaded, updated or removed? Developers report that [Chrome closes them](https://groups.google.com/a/chromium.org/g/chromium-extensions/c/DTv688RLJBs) on a reload, and Brave is built on the same base. | Show the block page from a file on your Mac instead of from the extension, and test again. If tabs still close, stop and propose a new plan. |

Also record every prompt you see while approving sites in each browser.

**Gate 0:** all answers except R003 and R004 are recorded with evidence, and you have approved any change to this brief.

### Phase 1: Block from Terminal

You can start a timed block that stops new visits and cannot be cancelled on impulse.

| ID | Requirement |
| --- | --- |
| R101 | `holdfast start --for 50m` blocks the saved list within 3 seconds. The default list is X, Reddit and LinkedIn. |
| R102 | During a block, no page on a listed site loads in a new tab in Brave or Safari, including messages, jobs, profiles and settings. Cases that Phase 0 recorded as needing the extension wait until Phase 2. |
| R103 | Every other site works normally. Short links (`t.co`, `lnkd.in`) and embedded media hosts are not blocked. |
| R104 | The block ends by itself within 5 seconds of its end time. Everything outside Holdfast’s marker lines in the hosts file is unchanged, byte for byte. |
| R105 | The block and its end time survive logging out, sleep, a reboot and a killed service. |
| R106 | If Holdfast’s lines are edited or removed during a block, they return within 5 seconds. |
| R107 | No normal command can stop, shorten or remove a site from a running block. Adding time or sites works. The only exceptions are undo (R304) and the emergency exit (R305). A block lasts 1 minute to 12 hours, including extensions. **Until the emergency exit ships in Phase 3, the limit is 2 hours.** |
| R108 | `sudo /usr/local/libexec/holdfast/rescue.sh` always ends the block and restores the hosts file, even if the service is broken or deleted. |
| R109 | The list rejects IP addresses, wildcards, bare endings such as `com`, malformed input and protected domains such as `apple.com`, `icloud.com` and `localhost`. |
| R110 | `holdfast status --json` reports state, sites, end time and health. |
| R111 | Install and uninstall each take one command. Uninstall is refused during a block and otherwise leaves no Holdfast files behind. |

**Site packs**

| Pack | Hostnames in the hosts file |
| --- | --- |
| X | `x.com`, `www.x.com`, `mobile.x.com`, `api.x.com`, `twitter.com`, `www.twitter.com`, `mobile.twitter.com`, `api.twitter.com` |
| Reddit | `reddit.com`, `www.reddit.com`, `old.reddit.com`, `new.reddit.com`, `np.reddit.com`, `sh.reddit.com`, `oauth.reddit.com`, `gql.reddit.com` |
| LinkedIn | `linkedin.com`, `www.linkedin.com`, `m.linkedin.com` |

The hosts file has no wildcards, so the extension covers every other subdomain from Phase 2. Confirm these lists in Phase 0 and keep them in one data file. A site you add yourself gets its bare and `www` names.

**Known gap until Phase 2:** tabs that are already open may keep working. Reload them when you start a block.

**Gate 1:** all Phase 1 and privacy evals pass, the service has passed its security review (P13), and you use it for two working days.

### Phase 2: Cover Brave and Safari fully

Open tabs switch to a calm block page, and a VPN makes no difference.

| ID | Requirement |
| --- | --- |
| R201 | When a block starts, every open tab on a blocked site switches to the block page within 2 seconds, in all windows and profiles where the extension is on, including private windows. Holdfast never closes a tab. |
| R202 | A new visit to a blocked site goes to the block page. No content from the site appears first. |
| R203 | Every page and subdomain is caught, including when the site loads from its offline cache or changes page without a full reload. |
| R204 | Blocking works with a VPN, a proxy or secure DNS turned on. |
| R205 | Holdfast leaves Brave’s Tor windows alone. It never closes them, turns them off or changes them. A blocked site can still be opened there, and the help says so (R404). |
| R206 | Similar names and mentions are left alone: `netflix.com` ends in “x.com”, and a Google search for “reddit.com” contains it. Only the tab’s real hostname counts. |
| R207 | Once a block has started, blocking in the browser does not depend on the app. If the app closes or crashes, the block continues and still ends on time. |
| R208 | If the extension is off, missing or not allowed on a listed site during a block, the hosts file keeps blocking. Within 10 seconds, Holdfast says what is wrong and how to fix it. It never closes a browser. |
| R209 | All of the block page’s content is stored on your Mac. It shows the site and the end time. |
| R210 | Setup needs one approval per browser for the three default sites. Adding a site later asks once in each browser. Starting a block never asks for anything. Until you approve a new site, the hosts file blocks it and Holdfast says so. |
| R211 | Nothing Holdfast does closes a tab, a window or a browser. This covers normal, private and Tor windows. It holds when a block starts or ends, a site is added, the emergency exit or rescue script is used, a part of Holdfast crashes, and Holdfast is updated or uninstalled. Holdfast never reloads its extension while a tab shows the block page. An update takes effect the next time you open the browser yourself. |

**Gate 2:** all Phase 2 and privacy evals pass, and the core evals still pass.

### Phase 3: Use it every day

You can run everything from the menu bar, and there is a deliberate way out.

| ID | Requirement |
| --- | --- |
| R301 | The menu bar shows whether a block is running and the minutes left. |
| R302 | A block starts in two clicks: open the menu, pick 25, 50 or 90 minutes. A custom time is also available. |
| R303 | Pasting any web address suggests the whole site: `www.linkedin.com/messaging` becomes `linkedin.com`. You confirm it, then approve it once in each browser (R210). Adding during a block applies within 3 seconds. Removing is disabled until the block ends. |
| R304 | For 30 seconds after starting a block or adding a site, one click undoes it, in case of a mistake. |
| R305 | The emergency exit starts a 10-minute wait while blocking continues. Afterwards, you type a shown sentence to end the block. Pasting is disabled. Once the wait is over, the exit stays ready until you use it, cancel it or the block ends. Cancelling returns to the block, and a reboot restarts the wait. |
| R306 | Notifications appear at five minutes left and at the end. They can be turned off. |
| R307 | A status screen shows Brave and Safari as “fully covered” or “needs attention”, with the reason and the fix. Other installed browsers are listed as “basic cover only”. |
| R308 | After 90 minutes of blocking without a gap of 5 minutes or more, one notification suggests a break. It never blocks or repeats. |
| R309 | Every action works by keyboard and VoiceOver, in light and dark mode. |
| R310 | Holdfast counts blocked visits per site per day in Brave and Safari. You can view, delete or turn off the counts. |
| R311 | First run guides you through turning on each extension and approving the sites, with a plain reason for each step. It then runs a 2-minute practice block that shows the result in both browsers. |

**Gate 3:** all Phase 3 and privacy evals pass, and the core evals still pass.

### Phase 4: Harden it, then live with it

The remaining shortcuts no longer work, and Holdfast is safe to leave running.

| ID | Requirement |
| --- | --- |
| R401 | Changing the clock, date or time zone does not shorten a block, including across a reboot. |
| R402 | Updating Holdfast during a block keeps the block, its end time, the list, the site approvals and every open tab. |
| R403 | With 50 open tabs, all Holdfast processes together average under 2% of one CPU core and under 150 MB of memory during a block. Browsing does not feel slower. |
| R404 | Holdfast’s help lists every known way around it, in plain words. |
| R405 | Over a 14-day trial there are no stuck blocks, no hosts file damage and no wrongly blocked sites. |
| R406 | Holdfast warns you 30 days before the certificate that signs the Safari extension expires. Developers report that it [lasts one year](https://github.com/marchexe/safari-start-page). |

**Gate 4:** every eval passes, and the trial targets are met. Then decide whether schedules or anything else earns a place.

### Phase 5: Release it to other people

Someone new to Holdfast can install it safely, use it and get help. Every privacy and security rule still applies. Most of this phase is not done yet.

| ID | Requirement |
| --- | --- |
| R501 | A person new to Holdfast installs it from a download in 10 minutes, without help. The download is signed, and Apple has checked it. |
| R502 | People install the extension from the Chrome Web Store, and it keeps R209, R211 and P03. Updating it never closes a tab. **Open:** how a store copy behaves is not tested. |
| R503 | Holdfast works on at least three Macs, and with two real VPNs. |
| R504 | The menu has a link that opens the download page in the browser, so people can look for a newer version. Holdfast itself still makes no network request. |
| R505 | The public code comes with a licence, a security contact, the known limits and the rescue command. |
| R506 | The product keeps the name Holdfast. Its public pages say that it is a Mac app for Brave and Chrome, and that it is not the Chrome focus timer of the same name. A trademark search has been done. |
| R507 | A person from outside the project has reviewed the service and the installer. No serious finding is open. |
| R508 | Chrome gets the same full blocking as Brave. Every Phase 2 requirement for Brave, except the one about Tor windows, also holds in Chrome. **Open:** Chrome is not tested. |

**Gate 5:** Gates 1 to 4 have passed, and every Phase 5 eval passes.

## Screens and copy

The tone is calm and factual: no guilt, no streaks, no motivational quotes. Use macOS’s own font and colours. The look is in `docs/plan/look.md`.

| Screen | What it shows | Copy |
| --- | --- | --- |
| Panel, idle | Three presets with their end times, custom time, list, status | “Block 3 sites for” then “25 minutes, until 14:33 / 50 minutes, until 14:58 / 90 minutes, until 15:38” |
| Panel, first 30 seconds | Time left and undo | “Blocking 3 sites until 14:50. 42 min left.” and “Undo” |
| Panel, blocking | Time left, add time, add site, emergency exit | “Blocking 3 sites until 14:50. 42 min left.” |
| Block page | Site and end time | “LinkedIn is blocked until 14:50.” |
| Block page, after the end | One click back to the page the tab showed before. If Holdfast can’t do that, it says so and links to the site’s home page | “The block has ended. Open the LinkedIn page from before” or “The block has ended. Holdfast can’t reopen the page from before. You may find it in Brave’s History menu. Open LinkedIn” |
| Site approval | Why, before the browser asks | “Brave will ask if Holdfast can access X, Reddit and LinkedIn. This lets it block them. It cannot see any other site.” |
| Emergency exit, start | The wait and what happens next | “You can end this block in 10 minutes. Sites stay blocked until then.” |
| Emergency exit, ready | A sentence to type, and a way back | “Type: I am choosing to stop working now.” |
| Status, problem | One row per browser | “Safari: needs attention. Turn on the Holdfast extension in Safari’s settings. New visits are still blocked.” |
| Break suggestion | One notification | “You have been blocking for 90 minutes. Good time for a short break.” |

In Phase 1 there is no block page. The browser shows its own “can’t connect” error.

## Risks and open questions

| Risk | Response |
| --- | --- |
| Someone hijacks the background service | It is small, runs only during a block, has no network access and accepts only Holdfast’s own signed app (P05 to P13). |
| A bug locks you out of a site you need | The rescue script is built and tested first, and does not depend on the service. Blocks are capped at 2 hours until the emergency exit exists. |
| The hosts file is damaged | Write a temporary copy, check it, then swap it in. Touch only the lines between the markers. |
| The Safari extension does not work as hoped | Phase 0 tests it first. Safari then falls back to the hosts file (R003, R004). |
| You turn the extension off on a bad day | The hosts file still blocks new visits, and Holdfast says so (R208). |
| Brave turns the extension off after an update | Holdfast warns you, and the hosts file keeps blocking (R208). |
| Unsent text is lost when a tab switches | Accepted. There is no warning before a block. If a “Leave site?” warning stops the switch, Holdfast unloads the page and switches the same tab. The tab stays open. |
| You need LinkedIn for work during a block | Start a shorter block, wait, or use the emergency exit. |
| “Sign in with LinkedIn” or “Sign in with X” fails on other sites during a block | Accept it. Name it in the help (R404). |
| Focus turns into overwork | Break suggestion (R308). |
| The browser closes block pages when the extension changes | Brave does close the extension’s own pages (R009). There, the block page is a file on your Mac, and its tabs stayed open. Holdfast still never reloads the extension while a block page is open (R211). |
| You open a blocked site in a Brave Tor window | Accepted. Holdfast does not touch Tor windows (R205). |

## Build instructions

These guided the first build with Claude Code. `CONTRIBUTING.md` has the rules for changes today.

1. Work on one phase at a time. Stop at its gate and wait for the user’s approval.
2. Build in this order inside Phase 1: rescue script, hosts file editor, service, command, installer. Sign every build from the start.
3. Write automated tests with each requirement, and name each test after its ID.
4. Never edit `docs/evals.md`. If an eval looks wrong, say so and wait.
5. Do not add a feature, package, permission or stored field that this brief does not list. Propose it first. Never write code that closes a tab, a window or a browser.
6. Test the hosts file editor on a copy. Change the real `/etc/hosts` only through the installed service, after the rescue script has passed its eval. The only exception is the Phase 0 hosts test (R001 and its check, E001): give the user the commands to back up, edit and restore the file, and the user runs them.
7. Ask the user to run any step that needs an administrator password or a macOS permission.
8. Record each technical choice in `docs/decisions.md`: what, why and what was rejected.
9. Say “not tested” when something was not tested.

### Project layout

```text
holdfast/
  Package.swift
  Sources/
    HoldfastCore/      rules, timer, hosts editor, site matching
    holdfastd/         background service
    holdfast/          command
    HoldfastApp/       menu bar app
    holdfast-bridge/   read-only helper for the Brave extension
  Extension/           shared JavaScript, block page, one manifest per browser
  SafariExtension/     Xcode project that packages the extension for Safari
  Resources/           site packs
  scripts/             install, uninstall, rescue, sign, verify-privacy
  Tests/
  docs/                brief.md, evals.md, decisions.md, reports/
  Makefile
```

### Technical notes: service

- **Service.** A launchd daemon at `/Library/LaunchDaemons/local.holdfast.daemon.plist`, started on demand over XPC and at boot. At boot it resumes a block or exits.
- **Callers.** Use `setConnectionCodeSigningRequirement` with the code hashes of the installed app and command. The installer records them in a file that only an administrator can change, and every update replaces them. This also refuses older versions. Never identify a caller by process ID.
- **Installed files.** The app, command, service and Brave extension folder are owned by root and not writable by you.
- **Commands.** Start, add sites, add time, undo, request exit, cancel exit, confirm exit, erase and status. The service itself enforces the 30-second and 10-minute limits.
- **Refusals.** Return straight after refusing a command. Every refusal has a test that checks nothing changed.
- **Hosts file.** Write between `# BEGIN HOLDFAST` and `# END HOLDFAST`, with both `0.0.0.0` and `::` entries. Keep the owner and permissions, and refuse to follow links. Clear the system’s name cache after each change.
- **Timer.** Count down with the continuous clock and save a checkpoint every 30 seconds. After a reboot, always credit the time the Mac was off, by the Mac’s clock. A clock change while the Mac runs is saved within a second, so it gains nothing. The service does not read the automatic time setting, because P11 forbids it.

### Technical notes: extension

- **Permissions.** Request `declarativeNetRequestWithHostAccess`, `nativeMessaging`, `storage` and `alarms`. List X, Reddit and LinkedIn as host access. Make other sites optional, and request one only when it is added. Do not request `tabs`, `scripting`, `cookies`, `history` or `webNavigation`.
- **Block page.** In Brave, use an installed file that only an administrator can change, not a page inside the extension. Brave closes the extension’s own pages when it is turned off or reloaded. Safari’s choice waits for its own R009 test.
- **New visits.** Use a rule that blocks the visit, with `main_frame` included, then send the tab to the block page. A redirect would erase the page’s address from the tab, so the tab could not go back after the block. Match by domain so that subdomains count and `netflix.com` does not.
- **Open tabs.** Find tabs by site address, which works with [host access alone](https://developer.chrome.com/docs/extensions/reference/api/tabs), then point each at the block page. Check the tab’s address afterwards, because Brave reports success even when a “Leave site?” warning stops the switch. If the address has not changed, unload the tab with `tabs.discard` and point it at the block page again. Never close it. Watch for address changes on listed sites to catch offline caches and in-page moves.
- **Private windows.** Use [split mode](https://developer.chrome.com/docs/extensions/reference/manifest/incognito) in Brave. Without it, a page inside the extension cannot open in a private tab. Only the copy for normal windows writes the rules, because both copies share them.
- **Ending.** Each extension stores the end time and removes its own rules, including at browser start.
- **Brave.** Load the extension from the installed folder in developer mode. Register the helper in `/Library/Google/Chrome/NativeMessagingHosts`, because Brave looks in Chrome’s folder. The uninstaller removes that file. A small helper passes it the current block and keeps it awake through [an open connection](https://developer.chrome.com/docs/extensions/develop/concepts/service-workers/lifecycle).
- **Safari.** The app tells the extension when a block starts, using [Apple’s messaging](https://developer.apple.com/documentation/safariservices/messaging-between-the-app-and-javascript-in-a-safari-web-extension). The app starts at login and restarts if it is closed during a block.
- **No requests.** The extension’s code never fetches anything. Site access would technically allow it to request pages as you, so eval V03 checks for this.
- **Test hooks.** Shorter waits and fake clocks exist only in debug builds. Release builds must ignore them.
