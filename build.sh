#!/bin/zsh
# Build Hugin and its non-Homebrew dependencies for Apple Silicon into ./stage.
# Trial build: links Homebrew dylibs, so the result runs only on the build Mac's macOS or newer.
set -euo pipefail

ROOT=${0:A:h}
SRC=$ROOT/src; BLD=$ROOT/build; S=$ROOT/stage
HB=/opt/homebrew
TARGET=${MACOSX_DEPLOYMENT_TARGET:-26.0}

PANO=2.9.23; VIGRA=1.12.4; ENBLEND=4.2; HUGIN=2026.0.0

brew install cmake ninja pkgconf gsl wxwidgets@3.2 exiv2 openexr glew fftw flann \
  little-cms2 libtiff jpeg-turbo libpng sqlite lz4 libomp

mkdir -p $SRC $BLD $S
fetch() { [[ -s $SRC/$1 ]] || curl -fsSL -o $SRC/$1 $2; }
fetch libpano13-$PANO.tar.gz https://downloads.sourceforge.net/project/panotools/libpano13/libpano13-$PANO/libpano13-$PANO.tar.gz
fetch vigra-$VIGRA.tar.gz https://github.com/ukoethe/vigra/archive/refs/tags/Version-${VIGRA//./-}.tar.gz
fetch enblend-enfuse-$ENBLEND.tar.gz https://downloads.sourceforge.net/project/enblend/enblend-enfuse/enblend-enfuse-$ENBLEND/enblend-enfuse-$ENBLEND.tar.gz
fetch hugin-$HUGIN.tar.bz2 https://downloads.sourceforge.net/project/hugin/hugin/hugin-${HUGIN%.*}/hugin-$HUGIN.tar.bz2

CMAKE_COMMON=(-G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=$S
  "-DCMAKE_PREFIX_PATH=$S;$HB" -DCMAKE_POLICY_VERSION_MINIMUM=3.5
  -DCMAKE_OSX_DEPLOYMENT_TARGET=$TARGET "-DCMAKE_INSTALL_RPATH=$S/lib")

# --- libpano13 (MacPorts endian-detection patch) ---
cd $BLD && rm -rf libpano13-$PANO && tar xf $SRC/libpano13-$PANO.tar.gz && cd libpano13-$PANO
patch -p0 < $ROOT/patches/libpano13-endian-detection.diff
cmake -S . -B _b $CMAKE_COMMON -DBUILD_DOC=OFF && cmake --build _b && cmake --install _b

# --- vigra (OpenEXR 3 from Homebrew works) ---
cd $BLD && rm -rf vigra-Version-${VIGRA//./-} && tar xf $SRC/vigra-$VIGRA.tar.gz && cd vigra-Version-${VIGRA//./-}
cmake -S . -B _b $CMAKE_COMMON -DWITH_VIGRANUMPY=OFF -DWITH_HDF5=OFF -DWITH_OPENEXR=ON \
  -DWITH_BOOST_GRAPH=OFF -DAUTOEXEC_TESTS=OFF -DAUTOBUILD_TESTS=OFF
cmake --build _b --target vigraimpex && cmake --install _b

# --- enblend-enfuse 4.2 ---
# Fix: the top-level VERSION file shadows <version> on case-insensitive APFS.
# OpenEXR off (4.2 wants OpenEXR 2). help2man is missing, so it is stubbed out.
cd $BLD && rm -rf enblend-enfuse-$ENBLEND && tar xf $SRC/enblend-enfuse-$ENBLEND.tar.gz && cd enblend-enfuse-$ENBLEND
./configure --prefix=$S --without-openexr --disable-openmp \
  CPPFLAGS="-I$S/include -I$HB/include" LDFLAGS="-L$S/lib -L$HB/lib -Wl,-rpath,$S/lib" \
  CXXFLAGS="-O2 -std=c++14 -mmacosx-version-min=$TARGET" PKG_CONFIG_PATH=$S/lib/pkgconfig \
  ac_cv_prog_latex=false ac_cv_path_CONVERT=false ac_cv_path_DOT=false ac_cv_path_DVIPS=false \
  ac_cv_path_GNUPLOT=false ac_cv_path_MAKEINDEX=false ac_cv_path_SVGCONVERT=false
mv VERSION VERSION.txt
make -j8 HELP2MAN=true  # help2man is missing; man pages are not needed
mkdir -p $S/bin && cp src/enblend src/enfuse $S/bin/

# --- Hugin ---
# Fixes: drop the hard-coded 10.9 deployment target; link lz4 explicitly (FLANN's
# exported link line passes it as a bad relative path).
cd $BLD && rm -rf hugin-$HUGIN && tar xf $SRC/hugin-$HUGIN.tar.bz2 && cd hugin-$HUGIN
sed -i '' 's|set(CMAKE_OSX_DEPLOYMENT_TARGET "10.9")|# deployment target set on the command line|' CMakeLists.txt
cmake -S . -B _b $CMAKE_COMMON "-DCMAKE_INSTALL_RPATH=$S/lib" \
  -DwxWidgets_CONFIG_EXECUTABLE=$HB/bin/wx-config-3.2 -DBUILD_HSI=OFF \
  -DINSTALL_OSX_BUNDLE_DIR=$S/Applications \
  "-DCMAKE_EXE_LINKER_FLAGS=-L$HB/lib -llz4" "-DCMAKE_SHARED_LINKER_FLAGS=-L$HB/lib -llz4"
cmake --build _b && cmake --install _b

echo "Done: apps in $S/Applications, tools in $S/bin"
