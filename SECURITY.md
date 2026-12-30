# Security

## Report a problem

Please do not open a public issue for a security problem. [Report it privately on GitHub](https://github.com/adrish96/holdfast/security/advisories/new). Say which version you used, what an attacker needs, and how to repeat it.

Holdfast is a small volunteer project, so no reply time is promised. Only the newest version gets fixes.

## What matters most

Holdfast installs a background service with administrator rights. These would be serious:

- A program other than the installed app or command can give the service orders.
- The service, installer, uninstaller or rescue script can be made to change or delete other files.
- Any part of Holdfast uses the network.
- The extension reads or changes a site that is not on the list.
- A web page can learn the site list, or control Holdfast.
- The rescue script does not end a block.

## What is not a security problem

Holdfast slows its own user down. It is not a prison. Ways around a block are listed by `holdfast help limits`, and an administrator can always remove Holdfast. A new, easy way around a block is an ordinary bug: open an issue.

## Reviews so far

AI agents that did not write the code did five reviews, in [docs/reports](docs/reports). No human expert has reviewed Holdfast yet. The design rules are P01 to P13 in [docs/brief.md](docs/brief.md).
