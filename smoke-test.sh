#!/bin/zsh
# Smoke test for an installed Hugin bundle: stitch a folder of overlapping images
# with no manual control points, using only the bundled command-line tools.
# Usage: smoke-test.sh <Hugin folder> <image folder> <work folder>
# The work folder must not exist; it gets the project files and <work>/pano.tif.
set -euo pipefail

HUGIN=${1:A}; IMAGES=${2:A}; WORK=$3
[[ -d $HUGIN/tools_mac ]] || { print -u2 "no tools_mac in $HUGIN"; exit 1; }
[[ ! -e $WORK ]] || { print -u2 "$WORK exists"; exit 1; }
mkdir -p $WORK
WORK=${WORK:A}
cd $WORK
export PATH=$HUGIN/tools_mac:/usr/bin:/bin  # nothing from Homebrew

imgs=($IMAGES/*.(tif|tiff|TIF|TIFF|jpg|jpeg|JPG|JPEG)(N))
(( ${#imgs} >= 2 )) || { print -u2 "need at least 2 images in $IMAGES"; exit 1; }

{
  pto_gen -o 1.pto $imgs
  cpfind --multirow --celeste -o 2.pto 1.pto
  cpclean -o 3.pto 2.pto
  linefind -o 4.pto 3.pto
  autooptimiser -a -m -l -s -o 5.pto 4.pto
  pano_modify --projection=1 --fov=AUTO --canvas=AUTO --crop=AUTO -o pano.pto 5.pto
} > prepare.log 2>&1

checkpto pano.pto > check.log 2>&1
grep -q 'All images are connected' check.log || { print -u2 "images not connected; see $WORK/check.log"; exit 1; }
hugin_executor --stitching --prefix=pano pano.pto > stitch.log 2>&1
[[ -s pano.tif ]] || { print -u2 "no pano.tif; see $WORK/stitch.log"; exit 1; }

print "OK: $WORK/pano.tif $(sips -g pixelWidth -g pixelHeight pano.tif | awk '/pixel/{printf "%s ", $2}')"
grep -A3 'Control points statistics' check.log | sed -n 2p
