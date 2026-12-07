#!/bin/zsh
# Copyright (C) 2026 Johannes Himmelreich
# SPDX-License-Identifier: GPL-2.0-or-later
# Build a self-contained Hugin for Apple Silicon into ./dist/Hugin.
# Dependencies Homebrew lacks are built into ./stage; Hugin's own bundle mode
# (MAC_SELF_CONTAINED_BUNDLE) copies every non-system dylib into the apps.
# Homebrew bottles set the minimum macOS; check-bundle.py reports the real floor.
#
# Every mandatory step is its own command, so errexit stops on any failure
# (errexit does not fire for a failure on the left of &&).
set -euo pipefail

ROOT=${0:A:h}
SRC=$ROOT/src; BLD=$ROOT/build; S=$ROOT/stage; DIST=$ROOT/dist
HB=/opt/homebrew
[[ $(uname -m) == arm64 ]] || { print -u2 "build on an Apple Silicon Mac"; exit 1; }
TARGET=${MACOSX_DEPLOYMENT_TARGET:-26.0}

PANO=2.9.23; VIGRA=1.12.4; ENBLEND=4.2; HUGIN=2026.0.0; EXIFTOOL=13.66

$HB/bin/brew install cmake ninja pkgconf boost gsl wxwidgets@3.2 exiv2 openexr glew fftw flann \
  little-cms2 libtiff jpeg-turbo libpng sqlite lz4 libomp

# --- Sources: download to a temporary name, verify the pinned SHA-256, then rename ---
mkdir -p $SRC $BLD
fetch() {  # fetch <file> <sha256> <url>
  local file=$SRC/$1
  if [[ -f $file ]]; then
    print -r -- "$2  $file" | shasum -a 256 -c --quiet - \
      || { print -u2 -r -- "cached $file has the wrong checksum: delete it and rerun"; exit 1; }
    return
  fi
  curl -fsSL -o $file.part $3
  print -r -- "$2  $file.part" | shasum -a 256 -c --quiet -
  mv $file.part $file
}
fetch libpano13-$PANO.tar.gz e7c076d37a14c39434962115e47ddbe18452ca3de5ce40e2aaefa7cf5815ea28 \
  https://downloads.sourceforge.net/project/panotools/libpano13/libpano13-$PANO/libpano13-$PANO.tar.gz
fetch vigra-$VIGRA.tar.gz fa516eeb19f72ae98a6d5a284c033bc0e0070cb73a8c72985696d2ad73a9292a \
  https://github.com/ukoethe/vigra/archive/refs/tags/Version-${VIGRA//./-}.tar.gz
fetch enblend-enfuse-$ENBLEND.tar.gz 8703e324939ebd70d76afd350e56800f5ea2c053a040a5f5218b2a1a4300bd48 \
  https://downloads.sourceforge.net/project/enblend/enblend-enfuse/enblend-enfuse-$ENBLEND/enblend-enfuse-$ENBLEND.tar.gz
fetch Image-ExifTool-$EXIFTOOL.tar.gz be9c8de50a16c122b19737d3793db9c4b8846aaaa6443f75ad358e3b405e3acc \
  https://downloads.sourceforge.net/project/exiftool/Image-ExifTool-$EXIFTOOL.tar.gz
fetch hugin-$HUGIN.tar.bz2 61de89179d97c2b601b4636ba17dfdcf25d423e75f6ad50f86acbdd9bff4dde4 \
  https://downloads.sourceforge.net/project/hugin/hugin/hugin-${HUGIN%.*}/hugin-$HUGIN.tar.bz2

# unpack <archive> <dir>: fresh source tree in $BLD/<dir>, then cd into it
unpack() {
  cd $BLD
  rm -rf $2
  tar xf $SRC/$1
  cd $2
}

CMAKE_COMMON=(-DCMAKE_BUILD_TYPE=Release
  "-DCMAKE_PREFIX_PATH=$S;$HB" -DCMAKE_POLICY_VERSION_MINIMUM=3.5
  -DCMAKE_OSX_DEPLOYMENT_TARGET=$TARGET -DCMAKE_OSX_ARCHITECTURES=arm64
  # Absolute install names: the bundle script copies libraries by the path otool shows.
  -DCMAKE_MACOSX_RPATH=OFF "-DCMAKE_INSTALL_NAME_DIR=$S/lib")

if [[ ${SKIP_DEPS:-0} == 1 ]]; then
  # SKIP_DEPS=1 reuses the libraries already in ./stage (rebuild Hugin only).
  [[ -f $S/lib/libpano13.dylib && -f $S/lib/libvigraimpex.dylib && -x $S/bin/enblend && -x $S/bin/enfuse ]] \
    || { print -u2 "SKIP_DEPS=1 but ./stage is incomplete"; exit 1; }
else
  rm -rf $S
  mkdir -p $S

  # --- libpano13 (MacPorts endian-detection patch) ---
  unpack libpano13-$PANO.tar.gz libpano13-$PANO
  patch -p0 < $ROOT/patches/libpano13-endian-detection.diff
  cmake -S . -B _b -G Ninja $CMAKE_COMMON -DCMAKE_INSTALL_PREFIX=$S -DBUILD_DOC=OFF
  cmake --build _b
  cmake --install _b

  # --- vigra (OpenEXR 3 from Homebrew works) ---
  unpack vigra-$VIGRA.tar.gz vigra-Version-${VIGRA//./-}
  cmake -S . -B _b -G Ninja $CMAKE_COMMON -DCMAKE_INSTALL_PREFIX=$S -DWITH_VIGRANUMPY=OFF \
    -DWITH_HDF5=OFF -DWITH_OPENEXR=ON -DWITH_BOOST_GRAPH=OFF -DAUTOEXEC_TESTS=OFF -DAUTOBUILD_TESTS=OFF
  cmake --build _b --target vigraimpex
  cmake --install _b

  # --- enblend-enfuse 4.2 ---
  # The top-level VERSION file shadows <version> on case-insensitive APFS: rename it
  # (only autoreconf reads it). OpenEXR off (4.2 wants OpenEXR 2). help2man is missing.
  unpack enblend-enfuse-$ENBLEND.tar.gz enblend-enfuse-$ENBLEND
  mv VERSION VERSION.txt
  ./configure --prefix=$S --without-openexr --disable-openmp \
    CPPFLAGS="-I$S/include -I$HB/include" LDFLAGS="-L$S/lib -L$HB/lib" \
    CXXFLAGS="-O2 -std=c++14 -mmacosx-version-min=$TARGET" PKG_CONFIG_PATH=$S/lib/pkgconfig \
    ac_cv_prog_latex=false ac_cv_path_CONVERT=false ac_cv_path_DOT=false ac_cv_path_DVIPS=false \
    ac_cv_path_GNUPLOT=false ac_cv_path_MAKEINDEX=false ac_cv_path_SVGCONVERT=false
  make -j8 HELP2MAN=true
  mkdir -p $S/bin
  cp src/enblend src/enfuse $S/bin/
fi

# --- ExifTool (Perl; Hugin copies it into the stitcher apps and runs it with /usr/bin/perl) ---
TMPX=$(mktemp -d $BLD/exiftool.XXXX)
tar xf $SRC/Image-ExifTool-$EXIFTOOL.tar.gz -C $TMPX
rm -rf $S/Image-ExifTool-*(N)
mv $TMPX/Image-ExifTool-$EXIFTOOL $S/
rmdir $TMPX

# --- Hugin ---
# Fixes: drop the hard-coded 10.9 deployment target; link lz4 explicitly (FLANN's
# exported link line passes it as a bad relative path). OpenMP: Apple clang plus
# Homebrew libomp. Bundle mode looks for its inputs in mac/ExternalPrograms/repository.
# Bundle mode needs "Unix Makefiles": Ninja misses a dependency on the translations.
rm -rf $DIST  # no stale result survives a failed build
unpack hugin-$HUGIN.tar.bz2 hugin-$HUGIN
sed -i '' 's|^  set(CMAKE_OSX_DEPLOYMENT_TARGET "10.9")|  # deployment target set on the command line|' CMakeLists.txt
if grep -q 'CMAKE_OSX_DEPLOYMENT_TARGET "10.9"' CMakeLists.txt; then
  print -u2 "deployment-target edit did not apply"; exit 1
fi
patch -p0 < $ROOT/patches/hugin-openmp-flags.diff
patch -p0 < $ROOT/patches/hugin-bundle-rpath-libs.diff
patch -p0 < $ROOT/patches/hugin-bundle-toolbox.diff
OMP=$HB/opt/libomp
export HUGIN_RPATH_SEARCH="$S/lib $HB/lib $OMP/lib"  # where the bundle script resolves @rpath/ names
ln -sfn $S mac/ExternalPrograms/repository
OMPFLAGS="-Xpreprocessor -fopenmp"
LDEXTRA="-L$HB/lib -llz4 -L$OMP/lib -lomp"
cmake -S . -B _b -G "Unix Makefiles" $CMAKE_COMMON -DCMAKE_INSTALL_PREFIX=$DIST \
  -DMAC_SELF_CONTAINED_BUNDLE=ON -DwxWidgets_CONFIG_EXECUTABLE=$HB/bin/wx-config-3.2 -DBUILD_HSI=OFF \
  "-DOpenMP_C_FLAGS=$OMPFLAGS" "-DOpenMP_CXX_FLAGS=$OMPFLAGS" \
  "-DCMAKE_C_FLAGS=-I$OMP/include" "-DCMAKE_CXX_FLAGS=-I$OMP/include" \
  "-DCMAKE_EXE_LINKER_FLAGS=$LDEXTRA" "-DCMAKE_SHARED_LINKER_FLAGS=$LDEXTRA" > $BLD/hugin-configure.log
if ! grep -q 'Compiler supports OpenMP' $BLD/hugin-configure.log; then
  print -u2 "OpenMP not found; see $BLD/hugin-configure.log"; exit 1
fi
cmake --build _b -j 10
cmake --install _b

# --- Check and sign ---
# Delete dead runpaths, then require every dependency to resolve inside its own app.
python3 -I $ROOT/check-bundle.py --strip-rpaths $DIST/Hugin
# Ad-hoc signature, inside out (install_name_tool invalidates the linker's signatures).
find $DIST/Hugin -type f -print0 | while IFS= read -r -d '' f; do
  magic=$(head -c 4 "$f" | xxd -p)  # an assignment: a failed probe stops the build
  if [[ $magic == (cffaedfe|cafebabe) ]]; then
    codesign --force --sign - "$f"
  fi
done
for app in $DIST/Hugin/*.app; do codesign --force --sign - "$app"; done
# Not --strict: upstream links Hugin.app/Contents/Resources/HuginStitchProject.app to its sibling.
for app in $DIST/Hugin/*.app; do codesign --verify "$app"; done

# Build manifest: what this bundle was built from.
{
  print "Hugin $HUGIN; libpano13 $PANO; vigra $VIGRA; enblend-enfuse $ENBLEND; ExifTool $EXIFTOOL"
  print "Built $(date -u +%Y-%m-%dT%H:%MZ) on macOS $(sw_vers -productVersion), $(xcodebuild -version | head -1), deployment target $TARGET"
  print "Homebrew libraries:"
  $HB/bin/brew list --versions boost gsl wxwidgets@3.2 exiv2 openexr imath glew fftw flann \
    little-cms2 libtiff jpeg-turbo libpng sqlite lz4 libomp zstd brotli openjph
} > $DIST/Hugin/BUILD-INFO.txt

# The panorama script for darktable (see README), next to the tools it calls.
install -m 755 $ROOT/stitch-pano $DIST/Hugin/stitch-pano

print "Done: $DIST/Hugin"
