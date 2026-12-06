# Hugin for Apple Silicon

Builds Hugin 2026.0.0 natively for arm64 macOS. Upstream offers only an Intel build of 2019.2.

`./build.sh` builds libpano13, vigra and enblend-enfuse from source into `./stage`, takes everything else from Homebrew, and builds Hugin in upstream's self-contained bundle mode (`MAC_SELF_CONTAINED_BUNDLE`). The result is `dist/Hugin/`: five ad-hoc-signed apps with all dylibs inside, and `tools_mac/` with links to the command-line tools. `SKIP_DEPS=1 ./build.sh` rebuilds only Hugin. Source archives are pinned by SHA-256. `check-bundle.py` resolves every library reference in the bundle and fails unless it lands inside its own app; the build runs it after deleting dead runpaths. wxWidgets is pinned to 3.2: a 2025 arm64 attempt crashed at launch with wx 3.3.1.

Homebrew bottles set the minimum macOS: a build on macOS 26 runs on macOS 26 or newer. Copy it with `rsync -a` (keeps the symlinks), not a browser or AirDrop, so it gets no quarantine flag.

## Installed copies

`~/Applications/Hugin` on two Macs, copied with `rsync -a --delete dist/Hugin/ <host>:Applications/Hugin/`; `BUILD-INFO.txt` there says what it was built from. Run `check-bundle.py` on the copy after installing, and `smoke-test.sh <Hugin folder> <image folder> <new work folder>` to stitch a test set with the bundled tools only.

## Using the bundle

- The five apps must stay together in one folder: `Hugin.app` finds `HuginStitchProject.app` through a symlink to its sibling.
- The first GUI stitch of images in `~/Documents` (or other protected folders) waits on a macOS privacy prompt ("PTBatcherGUI would like to access files in your Documents folder"); stitching sits at 0% CPU until it is answered.
- Command-line stitching: call the tools through `tools_mac/`. `hugin_executor` there finds `exiftool` only on `PATH` (add `PTBatcherGUI.app/Contents/Resources/ExifTool`), and it looks for its metadata arg file in the wrong folder, so the output gets no EXIF data. The GUI stitcher (PTBatcherGUI, also `PTBatcherGUI -b -o project.pto prefix`) has neither problem. Called directly from `Hugin.app/Contents/MacOS`, `hugin_executor` cannot find `nona` and hangs.

## Open work

Next (new session): automate stitching end to end and run it from darktable.
- A script that takes a set of images and needs no manual control points: `pto_gen` → `cpfind --multirow --celeste` → `cpclean` → `linefind` → `autooptimiser -a -m -l -s` → `pano_modify --projection=1 --fov=AUTO --canvas=AUTO --crop=AUTO` → PTBatcherGUI or `hugin_executor`. This chain stitched the 9-frame Kyoto test set (`~/Documents/stitch-test`) cleanly; choose the projection by field of view, and handle EXIF (see above). `smoke-test.sh` is a first version of this chain. Its TIFFs lack the X100F crop factor, so `pto_gen` guesses the field of view: nine frames still optimised to a 4.5 px mean error, four frames only to 24 px. Pass the lens field of view (about 54° for the X100F's 23 mm) or a crop factor.
- darktable integration: a Lua script that exports the selected images as 16-bit TIFF and passes them to that script, then imports the result (darktable ships a `hugin` contrib Lua script to start from).

Later, community release:
- Build all dependencies from source for an older minimum macOS (e.g. 13), in upstream's `mac/ExternalPrograms` style, so upstream can merge one script set.
- Sign every binary and dylib with Developer ID and the hardened runtime; notarize and staple a DMG. `Hugin.app/Contents/Resources/HuginStitchProject.app` is a symlink out of the bundle, which `codesign --verify --strict` rejects; embed a copy or change the lookup (`check-bundle.py` then needs nested-app support).
- Replace the `@rpath` folder search in `hugin-bundle-rpath-libs.diff` with per-image resolution; offer the patches upstream (diagnose FLANN's `-llz4` link line first; prefer `OpenMP::OpenMP_CXX` targets).
- Coordinate on the hugin-ptx list (lead developer T. Modes) before release; publish the corresponding GPL sources with each release.

## Fixes the build applies

- libpano13: MacPorts endian-detection patch (`patches/`).
- enblend-enfuse 4.2: its `VERSION` file shadows `<version>` on case-insensitive APFS, so it is renamed. Built without OpenEXR (4.2 expects OpenEXR 2) and without man pages.
- Hugin: the hard-coded 10.9 deployment target is removed; `-llz4` is linked explicitly, because FLANN's link line passes it as a bad relative path.
- Hugin, upstream candidates: split multi-word OpenMP flags so Apple clang + libomp works (`hugin-openmp-flags.diff`); resolve `@rpath` references when copying dylibs into the bundle, failing on unresolved, ambiguous or same-name libraries (`hugin-bundle-rpath-libs.diff`); package the new `hugin_toolbox.app` like the other apps (`hugin-bundle-toolbox.diff`).
- Hugin's bundle mode builds with "Unix Makefiles"; Ninja misses a dependency on the generated translations.
