# stitch-pano

`stitch-pano` stitches a set of overlapping images with no manual control points, using only the bundled tools. The darktable export target "stitch panorama (Hugin)" calls it; you can also run it yourself:

    /Applications/Hugin/stitch-pano -o <new file>.tif <2 or more overlapping images>

`stitch-pano -h` lists the options and exit codes. Setting up the darktable export is described in the [README](../README.md#panoramas-from-darktable), using it in [darktable/README.md](../darktable/README.md).

## What it does

1. It runs `pto_gen` → `cpfind --multirow --celeste` → `cpclean` → `linefind` → `autooptimiser -a` → field-of-view refit → `autooptimiser -m -l -s` (picks the projection) → `pano_modify` → `hugin_executor`.
2. It copies an allowlist of metadata from the first frame with the bundled ExifTool: camera, date, exposure, GPS, darktable tags. It never copies darktable's edit history, which darktable would replay on the panorama, nor lens data, which could trigger lens correction.
3. It publishes the panorama with a hard link, so it never writes over an existing file. On volumes without hard links, such as exFAT, it falls back to a checked rename.

Each tool runs under a timeout that also stops the processes it started. Each run logs to `stitch.log` in its work folder under `$TMPDIR`; the folder is kept on failure.

## Field of view

Never let Hugin derive the field of view from darktable's TIFFs: darktable writes a wrong `FocalPlaneXResolution`, and `pto_gen` then guesses 116° for the X100F. The script takes `FocalLength` and a crop factor from its camera table (X100F, Canon EOS 5D Mark II; `--crop` or `--fov` for others) as the start value.

- `autooptimiser -a` refits the field of view by itself when the control points allow. Test sets of 4 and 9 X100F frames of one scene gave 47.3–47.7°, against 54.2° nominal, perhaps because of darktable's lens correction. That is one scene, not a calibration.
- The script then refits the field of view and distortion once more, which matters for 2 frames: `-a` keeps 54.2°, the refit gives 49.9°.
- Any result more than 25 % from the start value is refused, and then only positions are optimised at the start value. `--fixed-fov` does that directly.
- The start value matters: control points found from 116° refit to 38–53°.

The 5D II entry is checked against real EXIF (Model string, focal length), but no 5D II panorama has been stitched yet.

## Inputs

- All frames must share camera, focal length, pixel size and EXIF orientation 1, and every frame needs readable metadata (exit 3 otherwise).
- A TIFF exported without EXIF gets exit 3 from darktable, which offers no `--fov`.
- The start value assumes the export shows the whole sensor. A frame cropped in darktable starts too wide, and if the true value is more than 25 % off, the refit is refused. Use `--fov` with `--fixed-fov` from the command line.

## From darktable

- For a camera that the script's table lacks, the export target looks up the crop factor in the lensfun database that darktable ships (and in `~/.local/share/lensfun/updates`, if present) and runs the script again with `--crop`. It matches the EXIF model, and the maker when a model is listed more than once; when the entries for a model disagree, it does not guess. Cameras in the script's own table are not looked up. Tested with a mock darktable only; the fit has been checked with real panoramas for the X100F alone.
- The export target refuses 8-bit TIFF.
- The panorama's name `<first>-<last>_pano.tif` uses the first and last image in selection order. The export target picks a free name, also free of a leftover `.xmp`.
- Review mode waits as long as Hugin stays open. If darktable quits meanwhile, the stitch still finishes later, but nothing is imported.
- A failed run keeps its log under darktable's tmp folder and names it in the message. The exported TIFFs are deleted.
- The path to `stitch-pano` is a setting: darktable preferences > Lua options > "hugin stitch: stitch-pano script". When the file named there is missing, the export target looks in `~/Applications/Hugin` and `/Applications/Hugin`.

## Mean error

The mean error printed at the end is in output pixels, so it grows with the canvas. Compare runs only at the same canvas size.

## Tests

- Tested in the GUI with darktable 5.6.2: success, review cancelled, review saved. The panorama has an empty history.
- `darktable/test/mock_test.lua` runs the export callbacks against a mock darktable (`brew install lua`).
- A darktable 5.6.0 started with a scratch `--configdir` loads the script without errors.
