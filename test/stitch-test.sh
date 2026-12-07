#!/bin/zsh
# Copyright (C) 2026 Johannes Himmelreich
# SPDX-License-Identifier: GPL-2.0-or-later
# End-to-end test of a built bundle with no photos: render three overlapping
# views (50 degrees wide, 15 degrees apart) of a generated scene with the
# bundle's nona, stitch them with stitch-pano (start value 45 degrees, so the
# refit runs), and check the panorama's shape.
# Usage: test/stitch-test.sh [BUNDLE DIR]   (default: dist/Hugin)
set -euo pipefail

ROOT=${0:A:h:h}
HUGIN=${1:-$ROOT/dist/Hugin}
HUGIN=${HUGIN:A}
TOOLS=$HUGIN/tools_mac
EXIFTOOL=($HUGIN/PTBatcherGUI.app/Contents/Resources/ExifTool/exiftool)
W=$(mktemp -d ${TMPDIR:-/tmp}/stitch-test.XXXXXX)
print "work folder: $W"

python3 -I $ROOT/test/make_scene.py $W/scene.png 3000 1500
for n yaw in 1 -15 2 0 3 15; do
  print -l "p f0 w1200 h800 v50 n\"TIFF\"" \
    "i w3000 h1500 f0 v90 y$yaw p0 r0 n\"$W/scene.png\"" > $W/view$n.pto
  $TOOLS/nona -o $W/frame$n.tif $W/view$n.pto
done

$HUGIN/stitch-pano --fov 45 --projection 0 -o $W/pano.tif $W/frame{1,2,3}.tif

size=($($EXIFTOOL -s3 -ImageWidth -ImageHeight $W/pano.tif))
print "panorama: ${size[1]} x ${size[2]}"
# The three frames span 80 degrees: about 2.7 times as wide as high in a
# rectilinear panorama. A lost frame or a failed fit changes that; the shape
# hardly depends on the fitted field of view, so this does not check its value.
(( size[1] > 2.3 * size[2] && size[1] < 3.1 * size[2] )) \
  || { print -u2 "FAIL: unexpected panorama shape (work folder kept)"; exit 1; }
print "OK"
rm -rf $W
