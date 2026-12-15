# Hugin for Apple Silicon

[Hugin](https://hugin.sourceforge.io/) is an open-source panorama photo stitcher. The Hugin project publishes source code, and its users build the programs for each platform; the Mac build it offers is an Intel build from 2019.

This repository builds Hugin 2026.0.0 natively for Apple Silicon Macs and offers the result as a download. It also adds an export target to [darktable](https://www.darktable.org/) that stitches the selected images into a panorama.

This is a community build, not a release of the Hugin project.

## Download and install

Builds are on the [releases page](https://github.com/josk0/hugin-mac/releases). They need a Mac with Apple Silicon and macOS 26 or newer.

1. Download the `.dmg` file of the latest release and open it.
2. Drag the folder `Hugin` to `Applications`. The folder holds five apps. Keep them together: `Hugin.app` looks for the others next to itself.
3. Open `Hugin.app`.

The builds so far are test builds. A build that its release notes call unsigned is not notarized, and macOS refuses to open it until you remove the quarantine flag in Terminal: `xattr -cr /Applications/Hugin`. A signed and notarized build is in preparation.

Each release also offers the same build as a `.tar.xz`, a SHA-256 checksum for each file, and `BUILD-INFO.txt`, which lists the versions of everything inside. [SOURCES.md](SOURCES.md) says where to get the source code of each component.

## Using Hugin

The manual and the tutorials are on the [Hugin website](https://hugin.sourceforge.io/docs/). The command-line tools (`nona`, `cpfind`, `enblend` and the others) are in `Hugin/tools_mac/`.

## Panoramas from darktable

With the export target "stitch panorama (Hugin)" you select overlapping frames in darktable, export, and get the finished panorama back in your library, next to the first frame. No manual control points are needed.

Set it up once:

1. Install Hugin as above.
2. Get the `darktable` folder of this repository: clone the repository, or use Code > Download ZIP on GitHub.
3. Run `zsh darktable/install.sh` in Terminal. It copies `hugin_stitch.lua` into darktable's Lua folder and loads it from `luarc`.
4. Restart darktable.

The export target finds Hugin in `/Applications/Hugin` and in `~/Applications/Hugin`. If your copy is elsewhere, open darktable's preferences > Lua options and set "hugin stitch: stitch-pano script" to the `stitch-pano` file in your Hugin folder.

To stitch, select the frames, choose the target "stitch panorama (Hugin)" in the export module, set the format to TIFF at 16 bit, and export. darktable's export job waits for the stitch and then imports the panorama as `<first>-<last>_pano.tif`. With the option "review in Hugin before stitching", the prepared project opens in Hugin first: save and quit Hugin to stitch it, or quit without saving to cancel.

What to know before you use it:

- **Cameras.** The script needs the camera's crop factor to work out the field of view. It takes the crop factor from the lens database that comes with darktable, which lists about a thousand cameras. Only the Fujifilm X100F has been tested with real panoramas; reports about other cameras are welcome. For a camera that the database lacks, the export stops with the message "unknown camera"; from Terminal you can stitch such frames with `stitch-pano --crop <factor>`.
- **Frames.** All frames must come from the same camera at the same focal length and have the same pixel size. Export them uncropped: the script assumes that a frame shows the whole sensor.
- **Auto-applied presets.** The panorama keeps the camera make and model of the first frame. A preset that darktable applies automatically for that camera (lens correction, denoise, local contrast) is therefore applied to the panorama too, a second time. Limit such presets to raw files (format "raw" only in the preset editor).
- **Failures.** A failed run names its log file in darktable's message. The exported TIFFs are deleted; export again to retry.

Tested with darktable 5.6.2. How the script works, its command-line options and its limits are in [docs/stitch-pano.md](docs/stitch-pano.md).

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
