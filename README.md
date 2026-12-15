# Hugin for Apple Silicon

[Hugin](https://hugin.sourceforge.io/) is an open-source panorama photo stitcher.

This repository builds Hugin 2026.0.0 natively for Apple Silicon Macs. The repository includes a script that seamlessly integrates Hugin into [darktable](https://www.darktable.org/).

This is a community build, not a release of the Hugin project.

## Download and install

Builds are on the [releases page](https://github.com/josk0/hugin-mac/releases). They need a Mac with Apple Silicon and macOS 26 or newer.

The builds so far are test builds that are unsigned. macOS will refuse to open them until you remove the quarantine flag in Terminal: `xattr -cr /Applications/Hugin`. A signed and notarized build is in preparation.

Each release also offers the same build as a `.tar.xz`, a SHA-256 checksum for each file, and `BUILD-INFO.txt`, which lists the versions of everything inside. [SOURCES.md](SOURCES.md) says where to get the source code of each component.

## Using Hugin

The manual and the tutorials are on the [Hugin website](https://hugin.sourceforge.io/docs/). The command-line tools (`nona`, `cpfind`, `enblend` and the others) are in `Hugin/tools_mac/`.

## Panoramas from darktable

You can set up Hugin as an export target in darktable. Select overlapping frames in darktable, export, select "stitch panorama" as the target, and get the finished panorama back in your library, next to the first frame.

To set this up:

1. Install Hugin.
2. Get the `darktable` folder of this repository: clone the repository, or use Code > Download ZIP on GitHub.
3. Run `zsh darktable/install.sh` in Terminal. It copies `hugin_stitch.lua` into darktable's Lua folder and loads it from `luarc`.
4. Restart darktable.

More about the export target, including what to know before you use it and its known issues, is in [darktable/README.md](darktable/README.md).

## Known problems

The first stitch can seem to hang while macOS waits for you to allow access to your files, and GPU remapping fails on greyscale images. These and the other known problems, with what to do about each, are in [docs/known-problems.md](docs/known-problems.md).

## Questions and bug reports

- About this build (download, install, the darktable export): open an [issue](https://github.com/josk0/hugin-mac/issues) here.
- About Hugin itself: the [hugin-ptx mailing list](https://groups.google.com/g/hugin-ptx) is the project's forum for users and developers, and bugs go to [Launchpad](https://bugs.launchpad.net/hugin). The source code is on [SourceForge](https://sourceforge.net/projects/hugin/).

Reports from testers are welcome in either place: what works, what fails, and on which Mac.

## Building it yourself

`./build.sh` builds everything into `dist/Hugin`. It installs its dependencies with Homebrew first, so run it only where that is fine. [CONTRIBUTING.md](CONTRIBUTING.md) says how to help. [docs/building.md](docs/building.md) describes the build, the tests and the open work; [docs/patches.md](docs/patches.md) lists the changes the build makes to Hugin's source and which of them the Hugin project has adopted.

## Licence

GPL-2.0-or-later, like Hugin (`LICENSE`). Copyright (C) 2026 Johannes Himmelreich. `patches/libpano13-endian-detection.diff` is MacPorts' patch, unchanged, under MacPorts' BSD 3-clause licence (its header gives the source). The built bundle contains Hugin, libpano13, vigra, enblend-enfuse, ExifTool and Homebrew libraries under their own licences; [SOURCES.md](SOURCES.md) says where to get their source code.
