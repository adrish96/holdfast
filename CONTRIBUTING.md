# Contributing

Bug reports, fixes and reviews of the security code are welcome. For a new feature, open an issue first, because Holdfast is kept small on purpose.

## Rules that do not change

A change that breaks one of these is not merged.

- No server, no account, and no data leaving the Mac. No part of Holdfast uses the network.
- Holdfast never asks for permission to control a browser. The extension reaches only the sites on the list.
- Holdfast never closes a tab, a window or a browser, Tor included.
- A blocked site is blocked completely, on every page and subdomain.
- There is no warning before a block starts.
- The emergency exit takes 10 minutes and does not expire.
- There are no third-party packages.

The privacy and security rules P01 to P13 are in [docs/brief.md](docs/brief.md).

## Set up

You need an Apple silicon Mac with macOS 27, [Brave](https://brave.com), [Node.js](https://nodejs.org) 22 or later, and Apple's Command Line Tools with the Swift version in `.swift-version`.

```bash
make build
make test
```

`make test` takes about 5 minutes. It starts throwaway copies of Brave with their own profiles, and never changes the real hosts file. Keep the Mac awake and run nothing else heavy. `make test-swift FILTER=name` runs some of the Swift tests, after `make build debug`.

Two Brave tests are known to fail. [docs/status.md](docs/status.md) names them.

## Make a change

1. Write a test first, and name it after its requirement, such as `R305_typedSentenceOnly`. Do not weaken a test to make it pass.
2. Test the hosts file editor on a copy. Never edit the real `/etc/hosts` in a test.
3. If you change the extension's worker, change its version and its file name together. [docs/decisions.md](docs/decisions.md) says why.
4. Write down a technical choice in `docs/decisions.md`: what, why and what was rejected.
5. Run `make test` and `make verify-privacy`.
6. In the pull request, say what you did not test.

A change to the service, the installer or the rescue script also needs a security review by someone who did not write it. The service and its core stay under 1,000 lines (`make count`).

## Report a bug

Give your versions of macOS and Brave, what you did, and what you saw. Leave out your site list, web addresses, user name and any hosts file lines that are your own.

If a block is stuck, this always ends it:

```bash
sudo /usr/local/libexec/holdfast/rescue.sh
```

Report security problems privately, as [SECURITY.md](SECURITY.md) says.

## Licence

By contributing, you agree that your work is shared under the [GPL, version 3](LICENSE).
