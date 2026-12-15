# Working on hugin-mac

`README.md` is for users: what the project is, how to get and install a build, setting up the darktable export and known problems. Keep it short and free of build detail and history. `docs/building.md` describes the build and holds the open work, `docs/patches.md` lists the changes to Hugin's source, `docs/stitch-pano.md` explains the panorama script, `darktable/README.md` tells users how to use the darktable export, and `docs/known-problems.md` lists what users may run into. `CONTRIBUTING.md` is for outside contributors. Read them first. This file holds the rules for changing the repo.

## Build and test

- `./build.sh` builds everything into `dist/Hugin` (it runs `brew install` first). `SKIP_DEPS=1 ./build.sh` rebuilds only Hugin.
- `python3 -I check-bundle.py dist/Hugin` must report 0 errors. Run it on every installed copy too.
- `lua darktable/test/mock_test.lua <hugin_stitch.lua> <stitch-pano> <src dir> <tmp dir> <img>...` runs the darktable export callbacks against a mock darktable (`brew install lua`); its header lists the variables for the other cases.
- `test/stitch-test.sh [bundle dir]` stitches three generated frames with the bundle's own tools; it needs no photos and takes a few seconds.
- A real check of `stitch-pano`: `dist/Hugin/stitch-pano -o <new file>.tif <2 or more overlapping images>`.
- `.github/workflows/build.yml` runs the build, the bundle check and the stitch test on a GitHub Apple Silicon runner: on pushes and pull requests that touch the build, and every Monday. It uploads logs only, never the bundle.

## Rules

- The bundle stays self-contained: every library reference resolves inside its own app.
- `stitch-pano` calls only the bundled tools (its `PATH` has no Homebrew) and never writes over an existing file.
- The panorama never gets darktable's edit history or lens data from the source frames; darktable would apply them again.
- Every source archive is pinned by SHA-256 in `build.sh`. Update the hash together with the version.
- Every change to upstream code is a patch in `patches/` or a checked edit in `build.sh`. A patch taken from elsewhere names its source and licence in a header.
- New source files start with the copyright line and `SPDX-License-Identifier: GPL-2.0-or-later`.
- Keep tracked files free of personal setup: no host names, user paths or notes about one person's machines. Those go in a gitignored `CLAUDE.md`.
- Commit messages: `Area: short description` (areas so far: Build, Stitch, Docs, Git, CI).

## Releases

- Assets: a DMG, the same build as a `.tar.xz`, a `.sha256` for each, and `BUILD-INFO.txt`. No source archives.
- `release.sh LABEL` makes the assets from `dist/Hugin` into `release/<name>/` (gitignored): it signs with Developer ID and the hardened runtime, notarizes and staples the apps, builds the `.tar.xz`, builds the DMG from it, notarizes and staples the DMG, and tests a copy taken from a quarantined copy of the DMG. It needs `HUGIN_SIGN_ID` and `HUGIN_NOTARY_PROFILE` (values in the local notes), a clean tree, and a bundle whose build inputs match HEAD. `--no-notarize` makes a test set named `-UNNOTARIZED`, which is not for distribution.
- The DMG holds only the `Hugin` folder and a link to `/Applications`. No source code, licence files or link lists in it.
- Sources: add a section for the release to `SOURCES.md` (build commit, each component with version, licence and upstream source link; check every link). The release notes link `SOURCES.md` once and carry no licence text.
