# Contributing

Help is welcome. The most useful contribution right now is a test report.

## Test reports

Install a build from the [releases page](https://github.com/josk0/hugin-mac/releases), use it, and say what works and what fails: open an [issue](https://github.com/josk0/hugin-mac/issues) or write to the [hugin-ptx mailing list](https://groups.google.com/g/hugin-ptx). Please include the Mac model, the macOS version and the name of the build. For a failed stitch from darktable, attach the log file that the message names.

Reports about the darktable export with cameras other than the Fujifilm X100F are especially useful.

## Bugs in Hugin itself

This repository only builds and packages Hugin. A bug that is not specific to this build belongs on [Launchpad](https://bugs.launchpad.net/hugin), and a change to Hugin's source belongs upstream: the Hugin project takes patches as `hg diff` against its Mercurial repository, posted on the hugin-ptx list. A patch in `patches/` here is a stopgap until a Hugin release contains the fix ([docs/patches.md](docs/patches.md)).

## Changes to this repository

Pull requests are welcome for the build scripts, the darktable export and the documentation. For anything larger than a small fix, please open an issue first.

- [docs/building.md](docs/building.md) describes the build and lists the open work.
- `AGENTS.md` holds the rules that every change must keep, for people as much as for coding agents: the bundle stays self-contained, source archives are pinned by SHA-256, and tracked files carry no personal setup.
- Before you open a pull request, run `./build.sh`, `python3 -I check-bundle.py dist/Hugin` and `test/stitch-test.sh`. The CI runs the same three on every pull request that touches the build.
- Commit messages have the form `Area: short description` (areas so far: Build, Stitch, Docs, Git, CI).
- Say in the pull request what you tested and what you did not, and whether an AI tool wrote the change.

## Licence

Contributions are licensed under GPL-2.0-or-later, like the rest of the repository. New source files start with the copyright line and `SPDX-License-Identifier: GPL-2.0-or-later`.
