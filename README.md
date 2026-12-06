# Hugin for Apple Silicon

Builds Hugin 2026.0.0 natively for arm64 macOS. Upstream offers only an Intel build of 2019.2.

`./build.sh` builds libpano13, vigra and enblend-enfuse from source, takes everything else from Homebrew, and installs to `./stage` (`stage/Applications/Hugin.app`, tools in `stage/bin`). wxWidgets is pinned to 3.2: a 2025 arm64 attempt crashed at launch with wx 3.3.1.

The trial build links Homebrew dylibs by absolute path. It runs only on a Mac with the same Homebrew libraries, on the build host's macOS or newer (built on macOS 26).

## Open work

Stage 1, personal use (two Macs):
- Check the GUI by hand: open a project, run the assistant, stitch.
- Make a self-contained `Hugin.app`: bundle tools and dylibs, rewrite install names, ad-hoc sign, copy to a second Mac with `rsync` (no quarantine flag).
- Enable OpenMP (Homebrew `libomp`), which configure does not find now.

Stage 2, community release (only if stage 1 works):
- Build all dependencies from source for an older minimum macOS (e.g. 13), in upstream's `mac/ExternalPrograms` style, so upstream can merge one script set.
- Sign every binary and dylib with Developer ID and the hardened runtime; notarize and staple a DMG.
- Coordinate on the hugin-ptx list (lead developer T. Modes) before release.
- Publish the corresponding GPL sources with each release.

## Fixes the build applies

- libpano13: MacPorts endian-detection patch (`patches/`).
- enblend-enfuse 4.2: its `VERSION` file shadows `<version>` on case-insensitive APFS, so it is renamed. Built without OpenEXR (4.2 expects OpenEXR 2) and without man pages.
- Hugin: the hard-coded 10.9 deployment target is removed; `-llz4` is linked explicitly, because FLANN's link line passes it as a bad relative path.
