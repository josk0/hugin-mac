# Known problems

Problems of this build that are known and not yet solved. If you find another one, please report it (see the [README](../README.md#questions-and-bug-reports)).

- **The first stitch seems to hang.** When the images are in `~/Documents` or another protected folder, macOS asks whether PTBatcherGUI may access the folder. Stitching waits at 0% CPU until you answer the prompt.
- **GPU remapping fails on greyscale images** with "Unsupported framebuffer format" (Hugin [bug 2191159](https://bugs.launchpad.net/hugin/+bug/2191159)). Leave "Use GPU for remapping" in the preferences off for those, and do not use `nona -g`. With 8-bit and 16-bit RGB images the GPU gives the same result as the CPU, tested up to 12000 x 8000 on an M4 Pro.
- **`hugin_executor` on the command line** writes no EXIF data to the output, and it finds `exiftool` only on `PATH` (add `PTBatcherGUI.app/Contents/Resources/ExifTool`). Call it through `tools_mac/`; called directly from `Hugin.app/Contents/MacOS` it cannot find `nona` and hangs. Stitching from the GUI has neither problem, nor has `PTBatcherGUI -b -o project.pto prefix`.
- **The darktable export has been tested with one camera**, the Fujifilm X100F. For other cameras the field of view starts from the crop factor in darktable's lens database and is then fitted to the images; see [stitch-pano.md](stitch-pano.md).
