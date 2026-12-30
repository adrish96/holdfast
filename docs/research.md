# Research

Cold Turkey is strict, well liked and says it keeps browsing data on your computer. Its weak points for this project are claims you cannot check, trouble on some Macs, and lockouts.

This is desk research from public pages, checked on 23 to 25 December 2026, plus a reading of SelfControl’s public source code. Neither app was installed, and Cold Turkey’s network traffic was not measured.

## What happens to your data in Cold Turkey

| Data | Leaves your Mac? | Detail |
| --- | --- | --- |
| Web history, blocked sites, app settings | No, by its own statement | The [policy](https://getcoldturkey.com/privacy) says these are not collected. |
| Statistics | No, by its own statement | The [user guide](https://getcoldturkey.com/support/user-guide) says they stay on your computer and can be turned off. |
| Update check | Yes | The app may contact Cold Turkey’s server at launch. The policy does not list what is sent. |
| Block page visit | Yes, when redirected | The page is on Cold Turkey’s website. It may receive the app version, purchase status and two display settings. |
| Connection details, such as IP address | Yes, with either request above | Kept in security logs for up to two months, longer if abuse is suspected. |
| Email and purchase details | Only if you buy Pro | Kept until you ask for deletion. |

The policy names no independent audit and no public source code. Servers are in Quebec and Ontario, with Cloudflare in front.

## What the free plan includes

The [pricing page](https://getcoldturkey.com/pricing/) lists four free features: website blocking, website exceptions, timed blocks and statistics. App blocking, schedules, passwords, breaks and “all locking features” are listed as Pro.

The sources disagree on locking. The user guide marks only the password lock as Pro. Installing the free version would settle it.

## What users say

[Trustpilot](https://www.trustpilot.com/review/getcoldturkey.com?page=2) shows 3.8 out of 5 from 88 reviews: 67% give five stars and 23% give one. This is a small, self-selected sample.

| Theme | What reviewers report | What Holdfast does |
| --- | --- | --- |
| Strictness (praise) | It holds when willpower fails. | Locks by default (R107). |
| Mac reliability (complaint) | One says it does not work on a Mac. Another reports connection errors and slowness in Safari. | Real-browser evals and a status screen (R201, R307). |
| Lockouts (complaint) | Extension errors closed Chrome or cut off access. | Never closes a browser. If the extension fails, the hosts file keeps blocking (R208). |
| Hard to remove (complaint) | Uninstalling was difficult. | Rescue script and clean uninstall (R108, R111). |

## How other blockers protect their background service

Blockers that enforce a lock across the whole Mac need a background service with administrator rights. Blockers that are only a browser extension do not, but those are easy to switch off.

- **SelfControl** uses one. Its code is public, so it can be checked.
- **Cold Turkey** [needs administrator rights to install](https://getcoldturkey.com/support/user-guide), and describes a background service on Windows. It does not explain how it works or is protected on a Mac.

### What Holdfast takes from each, and where it goes further

| Practice | SelfControl | Cold Turkey | Holdfast |
| --- | --- | --- | --- |
| Service is separate and small, with few commands | [Yes: four commands](https://github.com/SelfControlApp/selfcontrol/blob/34774c413013f903dce00c4f5cb17bc8d3a3c273/Daemon/SCDaemonProtocol.h) | Not published | Yes, under 1,000 lines (P09, P13) |
| Accepts only its own signed app | [Yes](https://github.com/SelfControlApp/selfcontrol/blob/34774c413013f903dce00c4f5cb17bc8d3a3c273/Daemon/SCDaemon.m), and refuses old versions | Not published | Yes, with Apple’s newer built-in check (P06) |
| Stops when not needed | Yes, after 2 idle minutes | Not published | Yes (P10) |
| Repairs the hosts file if edited | Yes | Not published | Yes (R106) |
| Password to start a block | Yes, every time | Optional | No. Only to install, update, remove or rescue. |
| Resists clock changes | No. It uses the Mac’s clock. | Yes, by blocking the settings app | Yes, with a separate clock (R401) |
| Blocks the uninstaller during a block | Not checked | Yes | Yes (R111) |
| Checks that the extension is on | Has no extension | Yes, every 10 seconds, and may close the browser | Yes, within 10 seconds. Never closes the browser (R208) |
| No outside code in the service | No. It includes a [crash-reporting library](https://github.com/SelfControlApp/selfcontrol/blob/34774c413013f903dce00c4f5cb17bc8d3a3c273/Podfile). | Not published | Yes (P04) |
| Service cannot use the network | No limit found | Not published | Yes, enforced by macOS if Phase 0 shows it can be (P11) |
| Browser side cannot command the service | Not applicable | Not published | Yes (P12) |

### Four lessons from SelfControl’s code

SelfControl is a respected project, and these are readings of its code, not tested attacks.

1. **Keep outside code out of the service.** A crash-reporting library runs with administrator rights there. It sends reports only when reporting is on. Holdfast has none (P04).
2. **Check input in the service, not only in the app.** The thorough clean-up of site names appears to happen only in the app. Holdfast repeats it in the service (P09).
3. **Make refusals final.** In the [code that extends a block](https://github.com/SelfControlApp/selfcontrol/blob/34774c413013f903dce00c4f5cb17bc8d3a3c273/Daemon/SCDaemonBlockMethods.m), a request for an earlier end time gets an error, but the code then appears to carry on and save it. Holdfast tests every refusal for this (V09b).
4. **Do not trust the Mac’s clock.** Moving it forward should end a SelfControl block early. Holdfast uses a clock that cannot be changed (R401).

### The most common flaw in services like this

Many Mac apps have had security holes because their service trusted the wrong caller. In a 2026 case, [XM Cyber showed](https://infosecurity-magazine.com/news/macos-xpc-flaw-disable-edr-mdm) that an attacker could alter a trusted app after its first run and still be trusted. The advice was to check the caller at every connection, using checks Apple has offered since macOS 13. Holdfast does this, and also keeps its app files unchangeable without your password (P05, P06, V06b).

## Does blocking work?

It helps focus for some people. The effect on wellbeing is less certain.

- **Focus.** In a [field study](https://www.microsoft.com/en-us/research/?p=452322) of 32 information workers, five days of blocking raised self-rated productivity and focus compared with five days without it. People most distracted by social media gained most.
- **Stress.** In the same study, people with less self-control worked longer without breaks and reported more stress.
- **Wellbeing and grades.** A [randomized trial](https://pmc.ncbi.nlm.nih.gov/articles/PMC9401146) with students found no significant effect of social media use on either.
- **Phones.** A [randomized trial](https://academic.oup.com/pnasnexus/article/4/2/pgaf017/8016017) found that two weeks without mobile internet improved wellbeing and mental health. Holdfast does not cover phones.

Holdfast should promise fewer reflex visits, not a better mood.

## What macOS and browsers allow

| Finding | Effect on the design |
| --- | --- |
| An extension can be given access to [chosen sites only](https://developer.chrome.com/docs/extensions/reference/api/tabs), and can then find and move tabs on those sites. | The core of the design (R201, P03). |
| Safari asks you to approve [each site](https://developer.apple.com/documentation/safariservices/managing-safari-web-extension-permissions), and the approval covers all profiles and private browsing. | One approval per site in Safari (R210). |
| Developers report that a Safari extension signed with a [free Apple ID stays on](https://github.com/ebowman/archive-ph-safari-plugin). Unsigned ones switch off when Safari quits. | Tested first (R004). |
| Extensions [do not run](https://community.brave.com/t/allow-extension-to-run-in-private-tor-window/615706) in Brave’s Tor windows. Brave has a [policy](https://support.brave.app/hc/en-us/articles/360039248271) that turns those windows off. | Not used. Holdfast leaves Tor windows alone (R205). |
| Hosts file entries [usually win over DNS](https://www.positioniseverything.net/the-etc-hosts-file-what-it-does-and-how-to-use-it/), but a VPN or an app’s own DNS can change that. | The hosts file is the backup, not the main layer. |
| Private Relay can make Safari [ignore the hosts file](https://forums.macrumors.com/threads/safari-ignoring-hosts-file.2445512), according to a user report. | Not tested. The Safari extension, now on hold, should cover it. |
| SelfControl [does not work properly with VPNs or proxies](https://github.com/SelfControlApp/selfcontrol/wiki/FAQ). It blocks by server. | Do not copy its method. |
| Developers report that reloading a Chrome extension [closes every tab showing its pages](https://groups.google.com/a/chromium.org/g/chromium-extensions/c/DTv688RLJBs). | Holdfast never reloads its extension while a block page is open, and Phase 0 tests every other case (R009, R211). |

## Not verified

- What Cold Turkey actually sends over the network. A network monitor on a test install would show it.
- Which locks the free version offers today.
- Whether the extension works as described with your versions of macOS, Brave and Safari. Phase 0 tests this first, because the design depends on it.
