# Panoramas from darktable

`hugin_stitch.lua` adds the export target "stitch panorama (Hugin)" to [darktable](https://www.darktable.org/). Setting it up is described in the [main README](../README.md#panoramas-from-darktable).

To stitch, select the frames, choose the target "stitch panorama (Hugin)" in the export module, set the format to TIFF at 16 bit, and export. darktable's export job waits for the stitch and then imports the panorama as `<first>-<last>_pano.tif`. With the option "review in Hugin before stitching", the prepared project opens in Hugin first: save and quit Hugin to stitch it, or quit without saving to cancel.

The export target finds Hugin in `/Applications/Hugin` and in `~/Applications/Hugin`. If your copy is elsewhere, open darktable's preferences > Lua options and set "hugin stitch: stitch-pano script" to the `stitch-pano` file in your Hugin folder.

What to know before you use it:

- **Cameras.** The script needs the camera's crop factor to work out the field of view. It takes the crop factor from the lens database that comes with darktable, which lists about a thousand cameras. Only the Fujifilm X100F has been tested with real panoramas; reports about other cameras are welcome. For a camera that the database lacks, the export stops with the message "unknown camera"; from Terminal you can stitch such frames with `stitch-pano --crop <factor>`.
- **Frames.** All frames must come from the same camera at the same focal length and have the same pixel size. Export them uncropped: the script assumes that a frame shows the whole sensor.
- **Auto-applied presets.** The panorama keeps the camera make and model of the first frame. A preset that darktable applies automatically for that camera (lens correction, denoise, local contrast) is therefore applied to the panorama too, a second time. Limit such presets to raw files (format "raw" only in the preset editor).
- **Failures.** A failed run names its log file in darktable's message. The exported TIFFs are deleted; export again to retry.

Tested with darktable 5.6.2. How the script works, its command-line options and its limits are in [docs/stitch-pano.md](../docs/stitch-pano.md).
