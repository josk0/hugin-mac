# Changes to Hugin's source

The `hugin-*.diff` files in `patches/` apply to the Hugin 2026.0.0 release; `build.sh` applies all of them. Each one fixes a Hugin bug found while making this build.

## Fixed upstream after 2026.0.0

Drop each patch once a Hugin release contains the fix.

- **OpenMP** (`hugin-openmp-standard-module.diff`, changeset a3f0ff3be8f6). Apple clang with a separate libomp was not found by `FindOpenMPMac`. Upstream now uses CMake's own FindOpenMP and its imported target on every platform.
- **hugin_toolbox** (`hugin-bundle-toolbox.diff`, changeset d6686d3ef0eb). `hugin_toolbox.app` was not packaged like the other apps.
- **HuginStitchProject as a sibling** (`hugin-stitchproject-sibling.diff`, changeset ba910e9207d4). `Hugin.app/Contents/Resources/HuginStitchProject.app` is a symlink out of the bundle, which Developer ID signing rejects. Hugin now looks for the app next to `Hugin.app`.
- **Stitching with ⌘ held down hangs** (`hugin-stitchproject-no-icon.diff`, changeset 037c75c0b0ea). HuginStitchProject loads `xrc/data/hugin.png` for its window icon, which its bundle lacks, and the error dialog opens while the app waits for a helper program during startup, so it gets no input. The patch skips the icon in the Mac bundle, where macOS takes it from the bundle. Any other log message at that point would still freeze the app.
- **Deployment target** (`hugin-deployment-target-default.diff`, changeset e0d7c6aa7a70). The hard-coded 10.9 deployment target overrides `-DCMAKE_OSX_DEPLOYMENT_TARGET` and `MACOSX_DEPLOYMENT_TARGET`; the patch keeps 10.9 only as the default.
- **Finding PTBatcherGUI** (`hugin-ptbatchergui-sibling.diff`, changeset 33451e9ea6fb). Hugin finds PTBatcherGUI through Launch Services, which returns any registered copy, such as an older install, not the one next to `Hugin.app`. The lookup function also ignores its bundle-ID argument and reads an uninitialised URL when nothing is found. "Send to assistant queue" opened the project as a document, which PTBatcherGUI queues as a stitching job, not an assistant job. The patch looks next to `Hugin.app` first, starts PTBatcherGUI with the same arguments as on Linux, and opens the app bundle for "Run batch processor", so that a running PTBatcherGUI comes to the front.
- **Blank icons** (`hugin-bundle-icons.diff`, changeset 151cb9410560). Four apps show a blank icon. PTBatcherGUI and HuginStitchProject name their icon with a source path (`../hugin/…icns`), which goes into `Info.plist` as it is; calibrate_lens_gui and hugin_toolbox set no icon. The patch names the file only and gives the last two Hugin's icon, as on Windows.

## Patched here, not yet offered upstream

- **`@rpath` references** (`hugin-bundle-rpath-libs.diff`). `PackageMacAppBundleLibs.sh` does not resolve `@rpath` references, which Homebrew's libraries use. The patch is not ready for upstream: its folder search should be replaced by per-image resolution.

## Not patched

- GPU remapping fails on greyscale input ([bug 2191159](https://bugs.launchpad.net/hugin/+bug/2191159)).
- `hugin_executor` from the command line finds `exiftool` only on `PATH` and looks for its metadata arg file in the wrong folder ([known-problems.md](known-problems.md)).
