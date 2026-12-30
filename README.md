# Holdfast

Holdfast is a Mac app that blocks distracting sites for a time you set. It starts with X, Reddit and LinkedIn, and you can add any other site. When a site is blocked, all of it is blocked, on every page and subdomain.

- **Start in two clicks** from the menu bar, for 1 minute to 12 hours.
- **Open tabs switch too.** In Brave, a tab that already shows a blocked site turns into a calm block page. After the block, one click brings its page back.
- **You can always get out, but not on impulse.** The emergency exit takes 10 minutes.
- **Nothing leaves your Mac.** There is no account, no server and no network connection.

Holdfast gives full cover in **Brave**. **Safari, Chrome and other browsers** get basic cover: new visits fail with the browser's own error, tabs that are already open may keep working, and a VPN can get around it.

It never closes a tab, a window or a browser.

> **Early version (0.1.0).** Holdfast has run on one Mac only. It was built with Claude Code, and AI agents reviewed its security. No human expert has. It needs your administrator password, because it edits the hosts file. Read [what is not tested](docs/status.md) before you install it.

This is a Mac app for Brave. It is not the Chrome focus timer that is also called Holdfast.

## Why another blocker?

[Cold Turkey](https://getcoldturkey.com) and [SelfControl](https://github.com/SelfControlApp/selfcontrol) are good, and either may suit you better. Holdfast exists because neither was found to do all of these:

1. **You can check the privacy claim.** Cold Turkey says that it does not collect your web history or blocked sites. Its code is not public, so you have to trust that. It can also contact its server for updates and for its block page, by its own [policy](https://getcoldturkey.com/privacy). Holdfast has no network code at all, and `make verify-privacy` checks that on your Mac.
2. **It works with a VPN.** SelfControl says that it [does not work properly with VPNs or proxies](https://github.com/SelfControlApp/selfcontrol/wiki/FAQ). In Brave, Holdfast blocks inside the browser, where a VPN makes no difference.
3. **It deals with tabs that are already open,** and gives you their pages back afterwards.
4. **Its browser extension sees only the sites on your list.** Cold Turkey's guide asks for access to all sites.
5. **It has a slow way out.** You are never trapped, and never let out in a weak moment either.

| | Holdfast | Cold Turkey | SelfControl |
| --- | --- | --- | --- |
| Code you can read | Yes | No | Yes |
| Connects to a server | Never | For updates and its block page | Sends crash reports if you allow it, by our reading of its code. Nothing else checked |
| Works with a VPN | Yes, in Brave. Checked by hand with one VPN | Not checked | No, by its own FAQ |
| Switches tabs that are already open | Yes, in Brave | Not checked | Not checked. It has no extension |
| Extension's access | Only the sites on your list | All sites | No extension |
| Ending a block early | 30 seconds to undo, then a 10-minute wait | Depends on the lock. A timer lock cannot be changed | Not checked |
| Changing the Mac's clock ends a block | No | It blocks the settings app | It should, by our reading of its code |
| Schedules and app blocking | No | Yes, in the paid version | Not checked |

This comes from public pages and SelfControl's source code, read in December 2026. Neither app was installed or measured. The sources and open questions are in [docs/research.md](docs/research.md).

**Choose another one if** you want schedules or app blocking (Cold Turkey), an established app with a normal download (either), or full cover in a browser other than Brave.

## Architecture

Two layers block the same sites. The **extension** does the visible work in Brave. The **hosts file** is the backup under it, for every browser.

```mermaid
flowchart LR
    app["Menu bar app<br>and command"] -- "start, add, exit<br>(caller checked every time)" --> service["Background service<br>administrator rights,<br>only during a block"]
    service -- writes --> hosts["Hosts file"]
    service -- writes --> files["Two small files:<br>current block, saved list"]
    files -- "read only" --> helper["Brave's helper"]
    helper --> extension["Brave extension<br>only the sites on your list"]
    extension -- switches tabs --> page["Block page,<br>a file on this Mac"]
    hosts -- "backup for all browsers" --> browsers["Brave, Safari, others"]
```

| Part | What it does | Code |
| --- | --- | --- |
| Menu bar app, and the `holdfast` command | What you use. They ask the service and have no special rights | [Sources/HoldfastApp](Sources/HoldfastApp), [Sources/holdfast](Sources/holdfast) |
| Background service | Keeps the timer and edits the hosts file. The only part with administrator rights | [Sources/holdfastd](Sources/holdfastd), [Sources/HoldfastCore](Sources/HoldfastCore) |
| Brave's helper | Passes the current block and the saved list to the extension | [Sources/holdfast-bridge](Sources/holdfast-bridge) |
| Extension and block page | Block new visits in Brave and switch open tabs | [Extension](Extension) |
| Installer, uninstaller and rescue script | Put the files in place, take them away, and end a stuck block | [scripts](scripts) |

**How the two layers cover for each other**

| | Extension | Hosts file |
| --- | --- | --- |
| Strength | Works with a VPN, on open tabs and on every subdomain | Still blocks when the extension is off |
| Gap | You can turn it off in Brave | A VPN or secure DNS can bypass it, and open tabs may keep running |

**What keeps it safe**

- The service runs only during a block and is under 1,000 lines. macOS denies it the network and all files except the few it needs.
- It accepts only the exact app and command that were installed.
- The browser side can only read. A hijacked extension could not send the service anything.
- The timer uses a clock that nobody can set, so changing the Mac's time does not end a block.
- There are no third-party packages, in the app or in the extension.

The full rules are in [docs/brief.md](docs/brief.md). The reasons for this design, against nine others, are in [docs/blocking-approach.md](docs/blocking-approach.md).

## Install

**You need**

- An Apple silicon Mac with macOS 27, and an administrator password. Intel Macs are not tested.
- [Brave](https://brave.com) in the Applications folder. Without it, you get only the basic cover.
- Apple's Command Line Tools with Swift 6.4.4: `xcode-select --install`. The build stops with a message if the version differs.

There is no ready-made download. Holdfast is built and signed on your own Mac, and Apple has not checked it.

1. In Terminal, get the code:

   ```bash
   git clone https://github.com/adrish96/holdfast.git
   cd holdfast
   ```

2. Install:

   ```bash
   make install
   ```

   macOS asks for your password once. Holdfast needs it to put its files where only an administrator can change them, so that no other program can tamper with a block.

3. Setup opens under the hand in the menu bar. It shows you how to add Holdfast to Brave, with a reason for each step, and ends with a 2-minute practice block.

macOS may say that a background item was added. That is Holdfast's service. Leave it on.

**Leave Brave's Developer mode on.** Brave needs it for any extension that is not from its store.

## Use

Click the hand in the menu bar and pick a time. The panel shows the minutes left and when the block ends.

| You want to | Do this |
| --- | --- |
| Block for another length of time | **Other length…** |
| Add time to a block | **Add time** |
| Block another site | **Your list…**, and paste any address from it. Then click the Holdfast button in Brave and allow the site |
| Remove a site | **Your list…**, when nothing is blocked |
| Check that everything works | **Status…** |

The same works in Terminal: `holdfast start --for 50m`, `holdfast status`, `holdfast help`.

**After a block,** each tab on the block page has a button that opens the page it showed before. If Holdfast can't reopen a page, the block page says so.

## Leave a block early

- **Undo:** for 30 seconds after you start a block or add a site.
- **Emergency exit:** ask for it in the panel, wait 10 minutes, then type the sentence it shows. Sites stay blocked until then. The wait starts again if you restart the Mac.
- **If Holdfast itself is stuck,** this always ends the block. It asks for your password:

  ```bash
  sudo /usr/local/libexec/holdfast/rescue.sh
  ```

Quitting the app, restarting the Mac or changing the clock does not end a block.

## What it can't stop

Holdfast slows you down. It can't stop someone who is determined. **Help** in the panel lists every known way around it, such as Brave's Tor windows, another computer, or the rescue script.

"Sign in with LinkedIn" and "Sign in with X" on other sites may fail during a block. Unsent text on a blocked page is lost when the block starts.

## What it stores

Everything stays on this Mac: your list, the running block, your settings, whether Brave's extension is working, and how often each blocked site was visited each day for 30 days. It never stores which page. Brave's own history is separate: it lists the block pages you saw, as it does for every page. To delete all that Holdfast stored:

```bash
holdfast erase
```

To check that nothing uses the network:

```bash
make verify-privacy
```

## Update or remove

To update, run `make install` again. It works during a block too, and the block continues. Brave uses the new extension the next time you open it.

To remove Holdfast, when nothing is blocked:

```bash
sudo /usr/local/libexec/holdfast/uninstall.sh
```

Then remove the extension in `brave://extensions`.

## Get help or report a problem

- **Something is wrong:** [open an issue](https://github.com/adrish96/holdfast/issues). Leave out sites and addresses you want to keep private.
- **A security problem:** report it privately. [SECURITY.md](SECURITY.md) says how.

## For developers

Start with [CONTRIBUTING.md](CONTRIBUTING.md).

| Look in | For |
| --- | --- |
| [docs/status.md](docs/status.md) | What works, what fails and what is not tested |
| [docs/brief.md](docs/brief.md), [docs/evals.md](docs/evals.md) | Requirements, privacy and security rules, and how each is tested |
| [docs/plan](docs/plan) | The plan and tests for each part |
| [docs/decisions.md](docs/decisions.md) | Technical choices, and what was rejected |
| [docs/reports](docs/reports) | Five security reviews and the test reports. The reviews were done by AI agents that did not write the code |
| [docs/manual-checks.md](docs/manual-checks.md) | Checks that need a person |
| [CLAUDE.md](CLAUDE.md) | Instructions for AI coding agents |

`make test` runs every test, in about 5 minutes. It needs [Node.js](https://nodejs.org) 22 or later. The browser tests start up to eight throwaway Braves at a time and never touch yours, but the fans get loud. Keep the lid open: a sleeping Mac fails the timing tests. `make test-swift FILTER=name` runs only some of the Swift tests.

Two of the Brave tests, `B09_braveApp` and `R207_endedWhileClosed`, have not passed reliably since a Brave update. [docs/status.md](docs/status.md) says what that means.

## Licence

Holdfast is free software under the [GNU General Public License, version 3](LICENSE). You may use, study, change and share it. If you share a changed version, it must stay under the same licence. It comes without any warranty.

Holdfast is not connected with X, Reddit, LinkedIn, Brave, Apple, Cold Turkey or SelfControl.
