# Hugin for Apple Silicon

Builds Hugin 2026.0.0 natively for arm64 macOS. Upstream offers only an Intel build of 2019.2.

`./build.sh` builds libpano13, vigra and enblend-enfuse from source into `./stage`, takes everything else from Homebrew, and builds Hugin in upstream's self-contained bundle mode (`MAC_SELF_CONTAINED_BUNDLE`). The result is `dist/Hugin/`: five ad-hoc-signed apps with all dylibs inside, and `tools_mac/` with links to the command-line tools. `SKIP_DEPS=1 ./build.sh` rebuilds only Hugin. Source archives are pinned by SHA-256. `check-bundle.py` resolves every library reference in the bundle and fails unless it lands inside its own app; the build runs it after deleting dead runpaths. wxWidgets is pinned to 3.2: a 2025 arm64 attempt crashed at launch with wx 3.3.1.

Homebrew bottles set the minimum macOS: a build on macOS 26 runs on macOS 26 or newer. Copy it with `rsync` or `scp`, not a browser or AirDrop, so it gets no quarantine flag.

## Open work

Stage 1, personal use (two Macs):
- Check a full GUI stitch (assistant, then stitch) with the bundled app, on the build Mac and on a second Mac.
- The five apps must stay together in one folder: `Hugin.app` finds `HuginStitchProject.app` through a symlink to its sibling.
- Command-line `hugin_executor` finds `exiftool` only on `PATH`; the GUI stitcher uses the copy in `PTBatcherGUI.app`.

Stage 2, community release (only if stage 1 works):
- Build all dependencies from source for an older minimum macOS (e.g. 13), in upstream's `mac/ExternalPrograms` style, so upstream can merge one script set.
- Sign every binary and dylib with Developer ID and the hardened runtime; notarize and staple a DMG. `Hugin.app/Contents/Resources/HuginStitchProject.app` is a symlink out of the bundle, which `codesign --verify --strict` rejects; embed a copy or change the lookup.
- Offer the patches in `patches/hugin-*.diff` upstream.
- Coordinate on the hugin-ptx list (lead developer T. Modes) before release.
- Publish the corresponding GPL sources with each release.

## Fixes the build applies

- libpano13: MacPorts endian-detection patch (`patches/`).
- enblend-enfuse 4.2: its `VERSION` file shadows `<version>` on case-insensitive APFS, so it is renamed. Built without OpenEXR (4.2 expects OpenEXR 2) and without man pages.
- Hugin: the hard-coded 10.9 deployment target is removed; `-llz4` is linked explicitly, because FLANN's link line passes it as a bad relative path.
- Hugin, upstream candidates: split multi-word OpenMP flags so Apple clang + libomp works (`hugin-openmp-flags.diff`); resolve `@rpath` references when copying dylibs into the bundle (`hugin-bundle-rpath-libs.diff`); package the new `hugin_toolbox.app` like the other apps (`hugin-bundle-toolbox.diff`).
- Hugin's bundle mode builds with "Unix Makefiles"; Ninja misses a dependency on the generated translations.
