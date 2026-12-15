# Hugin for Apple Silicon

Builds Hugin 2026.0.0 natively for arm64 macOS. Upstream offers only an Intel build of 2019.2. This repo holds the build recipe. An unsigned test build for macOS 26 or newer is on the [releases page](https://github.com/josk0/hugin-mac/releases); a signed and notarized one is planned.

`./build.sh` builds libpano13, vigra and enblend-enfuse from source into `./stage`, takes everything else from Homebrew, and builds Hugin in upstream's self-contained bundle mode (`MAC_SELF_CONTAINED_BUNDLE`). The result is `dist/Hugin/`: five ad-hoc-signed apps with all dylibs inside, and `tools_mac/` with links to the command-line tools. `SKIP_DEPS=1 ./build.sh` rebuilds only Hugin. Source archives are pinned by SHA-256. `check-bundle.py` resolves every library reference in the bundle and fails unless it lands inside its own app; the build runs it after deleting dead runpaths. wxWidgets is pinned to 3.2: a 2025 arm64 attempt crashed at launch with wx 3.3.1.

`build.sh` installs its Homebrew dependencies itself (`brew install`, list at the top of the script), so run it only where that is fine. Homebrew bottles set the minimum macOS: a build on macOS 26 runs on macOS 26 or newer. A build on macOS 15 with `MACOSX_DEPLOYMENT_TARGET=15.0` gives a bundle for macOS 15 or newer: the CI builds one and stitches a test scene with it, but its apps have not been opened on a real macOS 15. Copy it with `rsync -a` (keeps the symlinks), not a browser or AirDrop, so it gets no quarantine flag. A downloaded test build has the flag: remove it with `xattr -cr <Hugin folder>`.

## Installing

Copy `dist/Hugin` to `~/Applications/Hugin`, on this Mac or another one: `rsync -a --delete dist/Hugin/ <host>:Applications/Hugin/`. `BUILD-INFO.txt` in the copy says what it was built from. Run `check-bundle.py` on the copy, and stitch a test set with `<copy>/stitch-pano -o <new file>.tif <images>`.

## Using the bundle

- The five apps must stay together in one folder: `Hugin.app` looks for `HuginStitchProject.app` next to itself.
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
- The first signed release needs macOS 26 or newer. A release for macOS 15 would need a build on macOS 15 (see above) and testing there; anything older would need all dependencies built from source in upstream's `mac/ExternalPrograms` style.
- Run the first notarized release with `release.sh`. Its apps have not yet been tested by hand under the hardened runtime that notarization requires.
- Rework the `@rpath` patch before offering it upstream: replace its folder search with per-image resolution.
- List each release's sources in `SOURCES.md` and attach `BUILD-INFO.txt`.

## Fixes the build applies

- libpano13: MacPorts endian-detection patch (`patches/`).
- enblend-enfuse 4.2: its `VERSION` file shadows `<version>` on case-insensitive APFS, so it is renamed. Built without OpenEXR (4.2 expects OpenEXR 2) and without man pages.
- Hugin's bundle mode builds with "Unix Makefiles"; Ninja misses a dependency on the generated translations.

## Hugin bugs found here

Patches in `patches/` apply to the 2026.0.0 release; `build.sh` applies all of them.

Fixed upstream after 2026.0.0 (drop the patch once a release contains it):
- OpenMP: Apple clang with a separate libomp was not found by `FindOpenMPMac`. Upstream now uses CMake's own FindOpenMP and its imported target on every platform (changeset a3f0ff3be8f6; `hugin-openmp-standard-module.diff`).
- `hugin_toolbox.app` was not packaged like the other apps (changeset d6686d3ef0eb; `hugin-bundle-toolbox.diff`).
- `Hugin.app/Contents/Resources/HuginStitchProject.app` is a symlink out of the bundle, which Developer ID signing rejects. Hugin now looks for the app next to `Hugin.app` (changeset ba910e9207d4; `hugin-stitchproject-sibling.diff`).
- Stitching with ⌘ held down hangs: HuginStitchProject loads `xrc/data/hugin.png` for its window icon, which its bundle lacks, and the error dialog opens while the app waits for a helper program during startup, so it gets no input. The patch skips the icon in the Mac bundle, where macOS takes it from the bundle (changeset 037c75c0b0ea; `hugin-stitchproject-no-icon.diff`). Any other log message at that point would still freeze the app.
- The hard-coded 10.9 deployment target overrides `-DCMAKE_OSX_DEPLOYMENT_TARGET` and `MACOSX_DEPLOYMENT_TARGET`; the patch keeps 10.9 only as the default (changeset e0d7c6aa7a70; `hugin-deployment-target-default.diff`).
- Hugin finds PTBatcherGUI through Launch Services, which returns any registered copy, such as an older install, not the one next to `Hugin.app`. The lookup function also ignores its bundle-ID argument and reads an uninitialised URL when nothing is found. "Send to assistant queue" opened the project as a document, which PTBatcherGUI queues as a stitching job, not an assistant job. The patch looks next to `Hugin.app` first, starts PTBatcherGUI with the same arguments as on Linux, and opens the app bundle for "Run batch processor", so that a running PTBatcherGUI comes to the front (changeset 33451e9ea6fb; `hugin-ptbatchergui-sibling.diff`).
- Four apps show a blank icon. PTBatcherGUI and HuginStitchProject name their icon with a source path (`../hugin/…icns`), which goes into `Info.plist` as it is; calibrate_lens_gui and hugin_toolbox set no icon. The patch names the file only and gives the last two Hugin's icon, as on Windows (changeset 151cb9410560; `hugin-bundle-icons.diff`).

Patched here, not yet offered upstream:
- `PackageMacAppBundleLibs.sh` does not resolve `@rpath` references, which Homebrew's libraries use (`hugin-bundle-rpath-libs.diff`; not ready for upstream, see Open work).

Not patched:
- GPU remapping fails on greyscale input ([bug 2191159](https://bugs.launchpad.net/hugin/+bug/2191159)).
- `hugin_executor` from the command line: see "Using the bundle".

## Licence

GPL-2.0-or-later, like Hugin (`LICENSE`). Copyright (C) 2026 Johannes Himmelreich. `patches/libpano13-endian-detection.diff` is MacPorts' patch, unchanged, under MacPorts' BSD 3-clause licence (its header gives the source). The built bundle contains Hugin, libpano13, vigra, enblend-enfuse, ExifTool and Homebrew libraries under their own licences; `SOURCES.md` says where to get their source code.
