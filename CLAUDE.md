# Instructions for AI coding agents

Holdfast is a free, open-source Mac app that blocks distracting sites for a time the user sets. Brave gets full blocking through an extension. Every other browser gets basic blocking from the hosts file.

## Read first

| File | What it holds |
| --- | --- |
| `CONTRIBUTING.md` | The rules that do not change, how to build, test and propose a change. **Follow all of it** |
| `docs/status.md` | What works, what fails and what is not tested |
| `docs/brief.md` | Requirements, privacy and security rules P01 to P13, technical notes |
| `docs/evals.md` | How each requirement is tested |
| `docs/decisions.md` | Technical choices, with evidence and what was rejected |
| `docs/plan/` | The plan and tests for each part |

If these disagree, stop and ask.

## How to work

1. Plan a change in `docs/plan/` and fix its tests before writing code. If a test turns out to be wrong, record why in the plan.
2. Never edit `docs/evals.md`. If an eval looks wrong, say so and wait.
3. Do not add a feature, package, permission or stored field that the brief does not list. Propose it first.
4. Change the real `/etc/hosts` only through the installed service.
5. Ask the user to run any step that needs an administrator password or a macOS permission. Never ask for, type or store a password.
6. Test only in tabs and windows opened for the test. Ask before quitting the user's browser or restarting the Mac.
7. Tell the user before `make test`: it starts up to eight throwaway Braves and the fans get loud.
8. Say "not tested" when something was not tested.
9. For a big design choice, compare several options and their security consequences, then recommend one.
10. Review your own work and fix the largest gaps before showing it.
11. Keep personal details out of code, documents and commit messages: names, email addresses, home folder paths, computer names and private links.

## Limits today

R003, R004, R406, E003, E004 and E406 are on hold with the Safari extension. Where an eval says "each browser" or tests the extension in Safari, run it in Brave only. The hosts file must still block Safari.

`phase0/` holds throwaway tests. Do not reuse them as product code.
