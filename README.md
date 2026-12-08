# Hugin for Apple Silicon

Builds Hugin 2026.0.0 natively for arm64 macOS. Upstream offers only an Intel build of 2019.2. This repo holds the build recipe. An unsigned test build for macOS 26 or newer is on the [releases page](https://github.com/josk0/hugin-mac/releases); a signed and notarized one is planned.

`./build.sh` builds libpano13, vigra and enblend-enfuse from source into `./stage`, takes everything else from Homebrew, and builds Hugin in upstream's self-contained bundle mode (`MAC_SELF_CONTAINED_BUNDLE`). The result is `dist/Hugin/`: five ad-hoc-signed apps with all dylibs inside, and `tools_mac/` with links to the command-line tools. `SKIP_DEPS=1 ./build.sh` rebuilds only Hugin. Source archives are pinned by SHA-256. `check-bundle.py` resolves every library reference in the bundle and fails unless it lands inside its own app; the build runs it after deleting dead runpaths. wxWidgets is pinned to 3.2: a 2025 arm64 attempt crashed at launch with wx 3.3.1.

`build.sh` installs its Homebrew dependencies itself (`brew install`, list at the top of the script), so run it only where that is fine. Homebrew bottles set the minimum macOS: a build on macOS 26 runs on macOS 26 or newer. A build on macOS 15 with `MACOSX_DEPLOYMENT_TARGET=15.0` gives a bundle for macOS 15 or newer: the CI builds one and stitches a test scene with it, but its apps have not been opened on a real macOS 15. Copy it with `rsync -a` (keeps the symlinks), not a browser or AirDrop, so it gets no quarantine flag. A downloaded test build has the flag: remove it with `xattr -cr <Hugin folder>`.

## Installing

Copy `dist/Hugin` to `~/Applications/Hugin`, on this Mac or another one: `rsync -a --delete dist/Hugin/ <host>:Applications/Hugin/`. `BUILD-INFO.txt` in the copy says what it was built from. Run `check-bundle.py` on the copy, and stitch a test set with `<copy>/stitch-pano -o <new file>.tif <images>`.

## Using the bundle

- The five apps must stay together in one folder: `Hugin.app` finds `HuginStitchProject.app` through a symlink to its sibling.
- The first GUI stitch of images in `~/Documents` (or other protected folders) waits on a macOS privacy prompt ("PTBatcherGUI would like to access files in your Documents folder"); stitching sits at 0% CPU until it is answered.
- GPU remapping (`nona -g`, or "Use GPU for remapping" in the preferences) gives the same result as the CPU for 8-bit and 16-bit RGB images, tested up to 12000 x 8000 on an M4 Pro with macOS 26. With greyscale input it stops with "Unsupported framebuffer format"; leave the option off for those ([bug 2191159](https://bugs.launchpad.net/hugin/+bug/2191159)).
- Command-line stitching: call the tools through `tools_mac/`. `hugin_executor` there finds `exiftool` only on `PATH` (add `PTBatcherGUI.app/Contents/Resources/ExifTool`), and it looks for its metadata arg file in the wrong folder, so the output gets no EXIF data. The GUI stitcher (PTBatcherGUI, also `PTBatcherGUI -b -o project.pto prefix`) has neither problem. Called directly from `Hugin.app/Contents/MacOS`, `hugin_executor` cannot find `nona` and hangs.

## Panoramas from darktable

`stitch-pano` (copied into the bundle folder by `build.sh`) stitches a set of images with no manual control points, using only the bundled tools: `pto_gen` → `cpfind --multirow --celeste` → `cpclean` → `linefind` → `autooptimiser -a` → field-of-view refit → `autooptimiser -m -l -s` (picks the projection) → `pano_modify` → `hugin_executor`. Then it copies an allowlist of metadata from the first frame with the bundled ExifTool (camera, date, exposure, GPS, darktable tags): never darktable's edit history, which darktable would replay on the panorama, nor lens data, which could trigger lens correction. It publishes the panorama with a hard link, so it never writes over an existing file (on volumes without hard links, such as exFAT, it falls back to a checked rename). Each tool runs under a timeout that also stops the processes it started. `stitch-pano -h` lists the options and exit codes; each run logs to `stitch.log` in its work folder under `$TMPDIR`, kept on failure.

- **Field of view.** Never let Hugin derive it from darktable's TIFFs: darktable writes a wrong `FocalPlaneXResolution`, and `pto_gen` then guesses 116° for the X100F. The script takes `FocalLength` and a crop factor from its camera table (X100F, Canon EOS 5D Mark II; `--crop` or `--fov` for others) as the start value. `autooptimiser -a` refits it by itself when the control points allow (test sets of 4 and 9 X100F frames of one scene: 47.3–47.7°, against 54.2° nominal, perhaps because of darktable's lens correction; one scene, not a calibration); the script then refits v and distortion once more, which matters for 2 frames (-a keeps 54.2°, the refit gives 49.9°). Any result more than 25 % from the start is refused, and only positions are optimised at the start value; `--fixed-fov` does that directly. The start value matters: control points found from 116° refit to 38–53°.
- **Inputs.** All frames must share camera, focal length, pixel size and EXIF orientation 1, and every frame needs readable metadata (exit 3 otherwise). A TIFF exported without EXIF gets exit 3 from darktable, which offers no `--fov`. The start value assumes the export shows the whole sensor: a frame cropped in darktable starts too wide, and if the true value is more than 25 % off the refit is refused, so use `--fov` with `--fixed-fov` from the command line. Review mode waits as long as Hugin stays open; if darktable quits meanwhile, the stitch still finishes later, but nothing is imported. On failure the exported TIFFs are deleted (only the log is kept); export again to retry. The 5D II entry is checked against real EXIF (Model string, focal length) but no 5D II panorama has been stitched yet.
- **Mean error** printed at the end is in output pixels, so it grows with the canvas; compare runs only at the same canvas size.

**darktable**: `darktable/install.sh` copies `hugin_stitch.lua` into `~/.config/darktable/lua/` and adds `require "hugin_stitch"` to `luarc`. Run it on each Mac after installing the bundle, then restart darktable. In the export module, choose the target "stitch panorama (Hugin)" and the format TIFF at 16 bit (it refuses 8 bit). The panorama `<first>-<last>_pano.tif` (first and last in selection order; a free name, also free of a leftover `.xmp`) is imported next to the first selected image. The option "review in Hugin before stitching" opens the prepared project in Hugin; save and quit Hugin to stitch it (quitting without saving cancels). darktable's export job waits for the stitch; a failed run keeps its log under darktable's tmp folder and names it in the message. Auto-apply presets that match the camera (lens correction, denoise, local contrast) also match the panorama, which keeps the first frame's Make and Model, and correct it a second time (lens correction then brightens the edges). Limit such presets to raw files (format "raw" only in the preset editor). Tested in the GUI with darktable 5.6.2: success, review cancelled, review saved; the panorama has an empty history. `darktable/test/mock_test.lua` runs the export callbacks against a mock darktable (`brew install lua`); a darktable 5.6.0 started with a scratch `--configdir` loads the script without errors.

## Open work

- Stitch a real 5D II set (raw → darktable → panorama) and check the fitted field of view; the camera table's 5D II entry is untested.
- Read crop factors from a user config file as well as the built-in camera table. darktable cannot pass `--crop` or `--fov`, so a darktable user with another camera now gets exit 3.

For a release with binaries:
- Minimum macOS: build the release on macOS 15 (see above) and test the apps there. For anything older, or for a merge upstream, build all dependencies from source in upstream's `mac/ExternalPrograms` style.
- Sign every binary and dylib with Developer ID and the hardened runtime; notarize and staple a DMG. `Hugin.app/Contents/Resources/HuginStitchProject.app` is a symlink out of the bundle, which `codesign --verify --strict` rejects; embed a copy or change the lookup (`check-bundle.py` then needs nested-app support).
- Replace the `@rpath` folder search in `hugin-bundle-rpath-libs.diff` with per-image resolution, then offer it upstream like the other two patches. The `-llz4` workaround can go when Homebrew's FLANN is fixed ([homebrew-core#330425](https://github.com/Homebrew/homebrew-core/pull/330425)).
- Coordinate with the Hugin developers on the hugin-ptx list before release; list each release's sources in `SOURCES.md` and attach `BUILD-INFO.txt`.

## Fixes the build applies

- libpano13: MacPorts endian-detection patch (`patches/`).
- enblend-enfuse 4.2: its `VERSION` file shadows `<version>` on case-insensitive APFS, so it is renamed. Built without OpenEXR (4.2 expects OpenEXR 2) and without man pages.
- Hugin: the hard-coded 10.9 deployment target is removed; `-llz4` is linked explicitly, because the `Libs` line in FLANN 1.9.2's `flann.pc` is malformed (`-L<lz4>/lib;-llz4`), so pkg-config reports `-llz4` as part of a folder name and the library is lost.
- Hugin, upstream candidates: find OpenMP with CMake's own module on macOS too, in place of `FindOpenMPMac`, and use its imported targets there, so Apple clang works with a separate libomp given by `-DOpenMP_ROOT` (`hugin-openmp-standard-module.diff`); resolve `@rpath` references when copying dylibs into the bundle, failing on unresolved, ambiguous or same-name libraries (`hugin-bundle-rpath-libs.diff`); package the new `hugin_toolbox.app` like the other apps (`hugin-bundle-toolbox.diff`).
- Hugin's bundle mode builds with "Unix Makefiles"; Ninja misses a dependency on the generated translations.

## Licence

GPL-2.0-or-later, like Hugin (`LICENSE`). Copyright (C) 2026 Johannes Himmelreich. `patches/libpano13-endian-detection.diff` is MacPorts' patch, unchanged, under MacPorts' BSD 3-clause licence (its header gives the source). The built bundle contains Hugin, libpano13, vigra, enblend-enfuse, ExifTool and Homebrew libraries under their own licences; `SOURCES.md` says where to get their source code.
