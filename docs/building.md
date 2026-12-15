# Building Hugin for Apple Silicon

For people who want to build the bundle themselves or change the build. To use Hugin, the [README](../README.md) is enough.

## The build

`./build.sh` builds libpano13, vigra and enblend-enfuse from source into `./stage`, takes everything else from Homebrew, and builds Hugin in upstream's self-contained bundle mode (`MAC_SELF_CONTAINED_BUNDLE`). The result is `dist/Hugin/`: five ad-hoc-signed apps with all dylibs inside, `tools_mac/` with links to the command-line tools, `stitch-pano` and `BUILD-INFO.txt`, which says what the bundle was built from. `SKIP_DEPS=1 ./build.sh` rebuilds only Hugin.

- `build.sh` installs its Homebrew dependencies itself (`brew install`, list at the top of the script), so run it only where that is fine.
- Source archives are pinned by SHA-256.
- `check-bundle.py` resolves every library reference in the bundle and fails unless it lands inside its own app; the build runs it after deleting dead runpaths.
- wxWidgets is pinned to 3.2: a 2025 arm64 attempt crashed at launch with wx 3.3.1.

## Minimum macOS

Homebrew bottles set the minimum macOS: a build on macOS 26 runs on macOS 26 or newer. A build on macOS 15 with `MACOSX_DEPLOYMENT_TARGET=15.0` gives a bundle for macOS 15 or newer: the CI builds one and stitches a test scene with it, but its apps have not been opened on a real macOS 15. Anything older would need all dependencies built from source in upstream's `mac/ExternalPrograms` style.

## Installing a local build

Copy `dist/Hugin` to `~/Applications/Hugin`, on this Mac or another one: `rsync -a --delete dist/Hugin/ <host>:Applications/Hugin/`. Copy it with `rsync -a` (keeps the symlinks), not a browser or AirDrop, so it gets no quarantine flag.

Then check the copy:

- `python3 -I check-bundle.py <copy>` must report 0 errors.
- `test/stitch-test.sh <copy>` stitches three generated frames with the bundle's own tools. It needs no photos and takes a few seconds.
- With real photos: `<copy>/stitch-pano -o <new file>.tif <images>`.

`.github/workflows/build.yml` runs the build, the bundle check and the stitch test on a GitHub Apple Silicon runner.

## Fixes the build applies

- libpano13: MacPorts endian-detection patch (`patches/`).
- enblend-enfuse 4.2: its `VERSION` file shadows `<version>` on case-insensitive APFS, so it is renamed. Built without OpenEXR (4.2 expects OpenEXR 2) and without man pages.
- Hugin's bundle mode builds with "Unix Makefiles"; Ninja misses a dependency on the generated translations.
- Hugin: the patches listed in [patches.md](patches.md).

## Releases

`release.sh LABEL` turns `dist/Hugin` into the release files: it signs the apps with a Developer ID and the hardened runtime, notarizes them, builds the `.tar.xz` and the DMG, and tests a copy taken from the DMG. `AGENTS.md` has the rules for a release.

## Open work

- Run the first notarized release with `release.sh`. Its apps have not yet been tested by hand under the hardened runtime that notarization requires.
- List each release's sources in `SOURCES.md` and attach `BUILD-INFO.txt`.
- A release for macOS 15 would need a build on macOS 15 (see above) and testing there.
- Rework the `@rpath` patch before offering it upstream: replace its folder search with per-image resolution.
- Stitch a real 5D II set (raw → darktable → panorama) and check the fitted field of view; the camera table's 5D II entry is untested.
- Read crop factors from a user config file as well as the built-in camera table. darktable cannot pass `--crop` or `--fov`, so a darktable user with another camera now gets exit 3.
