# Blocking approach

**Decision:** a small extension in Brave and Safari that has access only to the sites on your list, backed by the hosts file. Holdfast itself gets no permission to control either browser.

**Brave first (25 December 2026):** the extension is built for Brave only for now. Safari uses the hosts file alone until its extension is added.

It is the only option found that switches open tabs at once, covers both browsers and keeps the rest of your browsing out of reach. `brief.md` holds the requirements. This file records why.

## How it works

1. Holdfast tells the extension three things: which sites are blocked, until when, and which sites are on your list, so that you can allow a new site before a block starts.
2. The extension switches every open tab on those sites to the block page. It never closes a tab, and you do not need to reload. In Brave, the block page is a file on your Mac, so its tabs stay open if the extension is turned off.
3. New visits go straight to the block page. This happens inside the browser, so a VPN makes no difference.
4. The hosts file still blocks the same sites underneath, in case the extension is turned off.

Both browsers enforce the limit, not Holdfast. Chrome’s documentation says an extension can see a tab’s address only for [sites it has been given](https://developer.chrome.com/docs/extensions/reference/api/tabs), and Brave is built on the same base. Safari also grants access [site by site](https://developer.apple.com/documentation/safariservices/managing-safari-web-extension-permissions). At setup, each browser asks once for X, Reddit and LinkedIn together. When you add a site later, each browser asks once for that site. Starting a block never asks for anything.

Apple demonstrated this pattern in [a 2026 developer session](https://developer.apple.com/videos/play/wwdc2026/216/): a focus extension that asks for one site at a time and sends blocked visits to its own page.

## The options compared

| Option | Switches open tabs at once | Brave and Safari | Works with a VPN | What a hijacker could reach | Verdict |
| --- | --- | --- | --- | --- | --- |
| **Extension limited to your list** | Yes | Yes | Yes | Only the sites on your list | **Chosen** |
| Permission to control the browsers | Yes | Yes | Yes | Every tab’s address, and control of every tab | Rejected: too much access |
| Extension with access to all sites (as [Cold Turkey](https://tooltivity.com/extensions/compare/cold-turkey-blocker) does) | Yes | Yes | Yes | Every page you visit | Rejected: too much access |
| Extension with no site access | Only by reloading every tab | Yes | Yes | Almost nothing | Rejected: reloading everything can lose your work |
| Brave’s built-in site blocklist | No | Brave only | Yes | Nothing in the browser | Rejected: open tabs keep running |
| Hosts file alone | No | Yes | Not always | Nothing in the browser | Kept as the backup layer |
| macOS network filter | No. New content stops, but the page stays on screen | Yes | Probably | The names of sites every app connects to | Rejected: needs a [paid Apple account](https://developer.apple.com/forums/thread/861200) |
| Local proxy that opens encrypted traffic | No | Yes | Not always | Everything, including passwords as you type them | Rejected: the most dangerous option |
| Accessibility or screen reading | Yes | Yes | Yes | Everything on your screen | Rejected: far too much access |
| Apple’s Screen Time controls | Not tested | Safari only, by [developer reports](https://developer.apple.com/forums/thread/667998) | Not tested | Nothing in the browser | Rejected: the controls apps need are [not offered for Mac apps](https://developer.apple.com/documentation/managedsettings) |

## If someone hijacked Holdfast

| Part they take over | What they could do | What they could not do |
| --- | --- | --- |
| Menu bar app | Start a block or add sites | See or control any tab |
| Link between the app and the extension | Send a false list or end time | Make the extension open anything except its own block page |
| Extension | Only after getting administrator rights to change its code: reach the sites on your list, and send tabs to a fake page without seeing what was in them | See other sites, or read history, cookies or saved passwords |
| Background service | **Control the whole Mac** | Nothing is out of reach |

The last row is the most serious risk, and every option that edits the hosts file has it. The brief’s rules P05 to P13 keep the service small, isolated and running only during a block. `research.md` shows how other blockers handle the same risk.

### Limits on the extension

- It does not ask for permission to read page contents, cookies, history or all tabs.
- Its code is fixed, stored in a folder only an administrator can change, and never downloaded or updated by itself.
- Access to a site would technically let an extension request pages from that site as you. Holdfast’s code must never do this, and an eval would check it.

## What you give up

- **Setup takes longer.** You turn on one extension in each browser and approve your sites there once. Private windows need one more setting.
- **Safari needs a free Apple ID and Xcode.** A self-made Safari extension must be signed to stay on. Developers report that a [free Apple ID is enough](https://github.com/ebowman/archive-ph-safari-plugin), and that the certificate [lasts one year](https://github.com/marchexe/safari-start-page).
- **Brave must stay in developer mode**, because the extension is not from a store.
- **Unsent text can be lost.** Switching a tab leaves the page, so a half-written LinkedIn message may go. This is accepted, with no warning before a block. The tab itself stays open.
- **Brave’s Tor windows are not covered.** [Extensions do not run there](https://community.brave.com/t/allow-extension-to-run-in-private-tor-window/615706), and Holdfast leaves those windows alone. A blocked site can still be opened there.

## What was not proven at the time

This was the list before Phase 0. The answers are in `decisions.md`.

| Question | If the answer is no |
| --- | --- |
| Does the extension switch open tabs in Brave within 2 seconds, with no all-tabs permission? | Stop and propose a new plan. |
| Does the same work in Safari, including when Safari has been idle? | Safari falls back to the hosts file, and you reload open tabs yourself. |
| Does a Safari extension signed with a free Apple ID stay on after a restart? | Choose between a paid Apple account and the hosts file alone in Safari. |
| Can a “Leave site?” warning stop a tab from switching? | Cover this case separately, or list it as a known gap. |
| Does Brave keep the extension on after an update? | Holdfast warns you, and the hosts file keeps blocking. |
| Do block page tabs stay open if the extension is turned off or updated? | Show the block page from a file on your Mac instead. No tab may ever close. |

Permission to control the browsers is not a fallback for any of these.
