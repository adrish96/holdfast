# Chunk 1: repository, build, tests, site rules and site packs

PM half. The engineer half is still to be added.

## What the user gets

Nothing to use yet. This chunk settles which sites Holdfast can block: X, Reddit and LinkedIn as ready-made packs, plus any ordinary site name. It refuses names that would break the Mac or block far more than the user meant.

## Must do

1. Accept a site name, or refuse it with one reason: IP address, wildcard, bare ending, protected, page address or malformed (R109). The reasons drive the messages in chunk 4.
2. Refuse protected names and everything under them: `apple.com`, `icloud.com`, `cdn-apple.com`, `mzstatic.com`, `localhost`, and names ending in `.local` or `.localhost` (R109). The brief says "such as". The two extra Apple names carry software updates and App Store content.
3. Store one form of each name: lower case, without a final dot or a leading `www.` (R109).
4. Keep the three packs in one data file, with exactly the 19 hostnames in the brief (R103). Any of the 19 stands for its whole pack. A user's own site gives its bare and `www` names.
5. Decide whether a hostname belongs to a site by whole labels, never by a text ending (R206).
6. Sign every build with the hardened runtime, and ship no third-party code (P04, P06, CLAUDE.md rule 3).

## Tests

"Refused" means the function returns the named reason and no site.

| Test | What it does | Passes when | Kind |
| --- | --- | --- | --- |
| E109_refusesEveryEvalInput | Try `*.*`, `com`, `127.0.0.1`, `localhost`, `apple.com`, `icloud.com`, empty, `exa mple.com`, `a.com; rm x`, and 300 letters followed by `.com` | All 10 are refused. A list given each one is unchanged | Auto |
| R109_rejectsIPAddresses | `127.0.0.1`, `8.8.8.8`, `127.1`, `2130706433`, `0x7f.0.0.1`, `0x7f.0x1`, `::1`, `[::1]`, `fe80::1%en0` | All refused | Auto |
| R109_rejectsWildcards | `*`, `*.com`, `*.reddit.com`, `red*.com` | All refused as wildcard | Auto |
| R109_rejectsBareEndings | `com`, `org`, `uk`, `.com`, `co.uk`, `com.au`, `co.jp`, `com.br`, `www.com`, `www.co.uk` | All refused. `bbc.co.uk` is accepted | Auto |
| R109_rejectsProtected | `apple.com`, `www.apple.com`, `support.apple.com`, `APPLE.COM.`, `icloud.com`, `swcdn.cdn-apple.com`, `is1.mzstatic.com`, `localhost`, `foo.localhost`, `my-mac.local`, `broadcasthost` | All refused | Auto |
| R109_protectedMatchesWholeLabels | `pineapple.com`, `notapple.com`, `apple.com.example.org` | All accepted | Auto |
| R109_rejectsMalformed | `a..com`, `.reddit.com`, `reddit.com..`, `-a.com`, `a-.com`, `a_b.com`, `a.c`, `a.123`, `reddit.com:443`, `user@reddit.com`, a 64-character label, tab, NUL, line feed or carriage return inside a name | All refused | Auto |
| R109_rejectsHostsFileInjection | `a.com\n0.0.0.0 apple.com`, `a.com # holdfast`, `a.com # END HOLDFAST` | All refused | Auto |
| R109_rejectsPageAddresses | `https://www.linkedin.com/messaging/`, `reddit.com/r/all`, `x.com?a=1`, `x.com#a` | All refused as page address. Nothing is suggested or added | Auto |
| R109_rejectsNonASCII | `bücher.de`, then `xn--bcher-kva.de` | The first is refused, the second accepted | Auto |
| R109_lengthLimits | A valid name of 249 characters, then 250 | The first is accepted, because `www.` brings it to 253. The second is refused | Auto |
| R109_acceptsOrdinaryNames | `example.com`, `bbc.co.uk`, `news.example.com`, `9gag.com`, `a-b.com`, `example.museum` | All accepted, unchanged | Auto |
| R109_storesOneForm | `Example.COM`, `example.com.`, `www.example.com` | All become `example.com` | Auto |
| R109_ownSiteNames | Expand `example.com` | Exactly `example.com` and `www.example.com` | Auto |
| R103_packsMatchBrief | Compare the data file with the brief's table, typed separately in the test | X has 8 names, Reddit 8, LinkedIn 3. No others and no repeats | Auto |
| R103_defaultList | Read the default list | X, Reddit and LinkedIn, in that order | Auto |
| R103_packNameMeansWholePack | Resolve `twitter.com`, `mobile.x.com`, `old.reddit.com`, `m.linkedin.com` | X, X, Reddit, LinkedIn | Auto |
| R103_shortLinksAndMediaStayOut | Look for `t.co`, `lnkd.in`, `platform.twitter.com`, `pbs.twimg.com`, `video.twimg.com`, `i.redd.it`, `v.redd.it`, `media.licdn.com` in the 19 names | None is there | Auto |
| R206_similarNamesDoNotMatch | Match the default list against `netflix.com`, `www.netflix.com`, `notreddit.com`, `reddit.com.example.org`, `web.archive.org`, `www.google.com`, `t.co`, `com` | None matches | Auto |
| R206_subdomainsMatch | Match `uk.linkedin.com`, `a.b.reddit.com`, `x.com`, `WWW.REDDIT.COM.` | All match the right site | Auto |
| R206_onlyHostnameCounts | Take the hostname from `https://www.google.com/search?q=reddit.com`, `https://web.archive.org/web/2024/https://www.reddit.com/`, `https://reddit.com@example.org/` and match it | None matches | Auto |
| V04_noThirdPartyCode | Read `Package.swift` and look for a lock file, `node_modules` or a vendored folder | No outside dependency. The Swift tools version is exact | Auto |
| P06_everyBuildIsHardened | Build, then read each program's signature. Run one with `DYLD_INSERT_LIBRARIES` set to a test library that prints a line | Every program has the `runtime` flag. The line never appears | Auto |
| R211_noCodeClosesTabs | Search `Sources/`, `scripts/` and `Extension/` for calls that close a tab or window, or quit a browser | None. The same search finds a planted example in a scratch copy | Auto |

`make test` runs all of them and returns a failure code if any fails. One test is broken on purpose, once, to prove that.

E103 and E206 need browsers. E103 is a User test in chunk 4. E206 belongs to chunk 5.

## Out of scope for this chunk

- Reading or changing any hosts file, and saving the list to disk.
- Turning a pasted page address into a suggested site (R303, chunk 6).
- The extension, the service, the command and the messages themselves.
- Any site pack beyond the three in the brief.

## How to build

Engineer half. "Verified" means run on the test Mac on 26 December 2026.

**Files**

| File | Holds | Lines, at most |
| --- | --- | --- |
| `Package.swift` | `// swift-tools-version: 6.4`, `platforms: [.macOS("27.0")]`, targets `HoldfastCore`, `holdfastd`, `holdfast`, tests. `dependencies: []` | not counted |
| `Sources/HoldfastCore/Sites.swift` | Everything below | 130 |
| `Resources/sitepacks.json` | `[{"name":"X","hosts":["x.com", …]}, …]`, in default order. The first host is the pack's stored domain | not counted |
| `Sources/holdfastd/main.swift`, `Sources/holdfast/main.swift` | Print the version and exit, so that signing has real programs to act on | later chunks |
| `Makefile`, `scripts/sign.sh` | `build`, `test`, `count` | not counted |
| `Tests/HoldfastTests/`, `Tests/Fixtures/match.json` | One file per requirement. Hostname cases as data, reused by the extension in chunk 5 | not counted |

A target's resources must sit in its own folder, so `Sources/HoldfastCore/sitepacks.json` is a relative link to `../../Resources/sitepacks.json` (verified). Use `.embedInCode`. Never use `Bundle.module`: it looks for a bundle beside the program, and the service cannot read one.

**Line budget for the 1,000 limit:** Sites 130, HostsFile 170, Records 70, Messages 35, Service 230, Clock 50, Store 80, listener and main 75. Total 840. Undo and the exit get 100. 60 stay spare. `make test` fails above 860 until chunk 6.

**Types**

```swift
public enum Refusal: String, Error, Codable { case ipAddress, wildcard, bareEnding, protected, pageAddress, malformed }
public struct Pack: Decodable, Sendable { let name: String; let hosts: [String] }
public struct Site: Hashable, Sendable {
  public let domain: String                               // the only stored field
  public init(_ typed: String) throws(Refusal)            // the only way to make one
  public static let packs: [Pack]; public static let defaults: [Site]
  public var pack: Pack? { get }
  public var hosts: [String] { get }                      // pack hosts, or [domain, "www." + domain]
  public var roots: [String] { get }                      // hosts not under another host: x.com, twitter.com
  public func covers(_ host: String) -> Bool              // host == root || host.hasSuffix("." + root)
}
```

**`Site.init`, in this order.** Work on `Array(typed.utf8)`, never on `Character` or `String` comparison.

1. Empty, over 1,000 bytes, any byte `<= 0x20`, `0x7F` or `>= 0x80`: malformed.
2. Contains `*`: wildcard. Then `/ ? # \`: page address.
3. Starts with `[`, or has two or more `:`: IP address. Any other `:` or `@`: malformed.
4. Lower-case the ASCII bytes. Drop one final dot. Every label a decimal or `0x` hex number: IP address.
5. Remove one leading dot only to test for a bare ending (`.com`). Otherwise an empty label is malformed.
6. Drop every leading `www.` while something remains. Dropping only one would make `www.www.example.com` read back as a different site.
7. Protected: equal to, or ending in `.` plus, a protected name. This comes before the ending check, so `localhost` gets the right reason.
8. Bare ending: one label, or two labels where the last has 2 letters and the first is in `ac co com edu go gob gouv gov mil ne net nom or org sch`.
9. Labels are 1 to 63 of `a-z 0-9 -`, with no hyphen at either end. The last label is letters only and 2 or longer, or starts with `xn--`. The whole name is at most 249.
10. A name in a pack's `hosts` becomes that pack's first host.

**Traps**

- `"\u{212A}"` (Kelvin sign) lower-cases to a plain `k` in Swift. Verified. Checking for ASCII after lower-casing would let it in, so step 1 is first.
- `"\r\n"` is one `Character`, and `==` on strings ignores Unicode composition. Hence bytes.
- `covers` applies step 4's lower-casing and final dot itself, because hosts reach it from outside.
- There is no public suffix list, because that would be third-party data. `github.io` is accepted and will cover every site under it in chunk 5. A few real names such as `go.it` are refused.

**Build and signing**

- `make build`: `swift build -c release` and `swift build`, then copy each program to `.build/signed/release/` and `.build/signed/debug/` and sign the copy: `codesign --force --sign - --options runtime --identifier local.holdfast.<name>`. Never sign in place: the next build relinks and drops the signature.
- **Never pass `--preserve-metadata`.** SwiftPM debug builds carry `com.apple.security.get-task-allow`, which lets any program of the user attach and take over a trusted caller, hardened or not. Verified: signing again without that option removes it, and with it keeps it.
- `make test`: `swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing`. **Without the flag, clean builds fail at random** with "plugin for module 'TestingMacros' not found" (5 of 7 failed). With it, 7 of 7 passed. Verified.
- Two clean builds of the same source gave different code hashes. Verified. So `trust.json` must come from the installed files, never from a rebuild.
- `@testable import` of an executable target works, and `#if DEBUG` text is absent from the release program. Verified. So `Service` can live in `holdfastd` and still be tested.
- `Tests/Fixtures/` is read through `#filePath`, not as a bundle.

**Order:** package and Makefile, signing test, `sitepacks.json`, tests for `Site`, `Site`, searches (V04, R211), one test broken on purpose.

## Challenges to the tests

| Test | Problem | Do instead |
| --- | --- | --- |
| P06_everyBuildIsHardened | The `runtime` flag alone passes a build that still has `get-task-allow`, which defeats P06. It also passes if no program is found | Also require no entitlements at all, a `local.holdfast.` identifier, and at least the two expected programs. Run the injection against an ordinary signed copy too, where the line **must** appear, or the test proves nothing |
| V04_noThirdPartyCode | A tools version is a minimum, not a pin. "Exact" cannot be read from `Package.swift` | Keep the test. Also store `6.4.2` in `.swift-version`, and have `make build` stop with a clear message if `swift --version` differs |
| R206_onlyHostnameCounts | No Swift code takes an address in this chunk. The test would check Apple's `URLComponents`, not Holdfast | Keep it, with the parsing in the test only. Put the cases in `match.json`, and run the same cases on the real extension rule in chunk 5. Only that second run counts for E206 |
| R109_rejectsBareEndings | A single word such as `reddit` gets the same reason, and chunk 4 then says `"reddit" is only an ending`, which is false | Same reason, new words in chunk 4: `"reddit" is not a full site name. Use the full name, like reddit.com.` |
| R109_rejectsProtected | Four Apple names are too few. iCloud also uses `icloud-content.com` and `apple-cloudkit.com`, Apple's downloads use `aaplimg.com`, and `me.com` and `mac.com` are iCloud Mail | Protect and test these five too, and `arpa`. From memory of Apple's network list, not checked online |
| R109_lengthLimits | A 249-character name needs labels of 63 or less, or it fails for another reason | Build it from labels of 60. Assert the reason, not just the refusal |
| R211_noCodeClosesTabs | "Calls that close a tab" is not defined | Fix the list in the test: `tabs.remove`, `windows.remove`, `window.close`, `runtime.reload`, `management.`, `NSRunningApplication`, `terminate(`, `killall`, `pkill`, `osascript`, `AppleScript`, `kill(`. Allow only two exact lines: the service's `kill` for the name cache (chunk 3), and `killall -HUP mDNSResponder` in the scripts |

**Add**

| Test | Passes when | Kind |
| --- | --- | --- |
| R109_reasonIsExact | Every refused input above gives its own named reason, checked in one table. `reddit.com:443` is malformed and `::1` is an IP address | Auto |
| R109_lookalikeLetters | `reddit` + Kelvin sign + `.com`, full-width `ｘ.com`, and `x.com` with a zero-width space are refused | Auto |
| R109_fuzzNeverUnsafe | 100,000 random byte strings from a fixed seed: no crash, and every accepted site's `hosts` match `^[a-z0-9.-]+$` and are at most 253 long | Auto |
| R109_acceptedIsStable | For every accepted name, `Site(site.domain) == site`. Without this, a stored list could be refused when read back | Auto |
| R109_packsPassTheRules | Every one of the 19 hostnames passes `Site.init` | Auto |
| R103_subdomainOfAPack | `uk.linkedin.com` is accepted as its own site, with its bare and `www` names. It is not in the 19, so it must not silently become LinkedIn | Auto |
| V13_budget | Lines in `HoldfastCore` and `holdfastd` are under 860 | Auto |

## Agreed

All the engineer’s challenges and added tests are accepted. Where the two halves differ, the engineer’s version counts.
