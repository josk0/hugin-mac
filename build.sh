#!/bin/zsh
# Build a self-contained Hugin for Apple Silicon into ./dist/Hugin.
# Dependencies Homebrew lacks are built into ./stage; Hugin's own bundle mode
# (MAC_SELF_CONTAINED_BUNDLE) copies every non-system dylib into the apps.
# Homebrew bottles set the minimum macOS: the result runs on the build Mac's macOS or newer.
set -euo pipefail
setopt err_return

ROOT=${0:A:h}
SRC=$ROOT/src; BLD=$ROOT/build; S=$ROOT/stage; DIST=$ROOT/dist
HB=/opt/homebrew
TARGET=${MACOSX_DEPLOYMENT_TARGET:-26.0}

PANO=2.9.23; VIGRA=1.12.4; ENBLEND=4.2; HUGIN=2026.0.0; EXIFTOOL=13.66

brew install cmake ninja pkgconf boost gsl wxwidgets@3.2 exiv2 openexr glew fftw flann \
  little-cms2 libtiff jpeg-turbo libpng sqlite lz4 libomp

mkdir -p $SRC $BLD $S
fetch() { [[ -s $SRC/$1 ]] || curl -fsSL -o $SRC/$1 $2; }
fetch libpano13-$PANO.tar.gz https://downloads.sourceforge.net/project/panotools/libpano13/libpano13-$PANO/libpano13-$PANO.tar.gz
fetch vigra-$VIGRA.tar.gz https://github.com/ukoethe/vigra/archive/refs/tags/Version-${VIGRA//./-}.tar.gz
fetch enblend-enfuse-$ENBLEND.tar.gz https://downloads.sourceforge.net/project/enblend/enblend-enfuse/enblend-enfuse-$ENBLEND/enblend-enfuse-$ENBLEND.tar.gz
fetch Image-ExifTool-$EXIFTOOL.tar.gz https://downloads.sourceforge.net/project/exiftool/Image-ExifTool-$EXIFTOOL.tar.gz
fetch hugin-$HUGIN.tar.bz2 https://downloads.sourceforge.net/project/hugin/hugin/hugin-${HUGIN%.*}/hugin-$HUGIN.tar.bz2

CMAKE_COMMON=(-DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=$S
  "-DCMAKE_PREFIX_PATH=$S;$HB" -DCMAKE_POLICY_VERSION_MINIMUM=3.5
  -DCMAKE_OSX_DEPLOYMENT_TARGET=$TARGET
  # Absolute install names: the bundle script copies libraries by the path otool shows.
  -DCMAKE_MACOSX_RPATH=OFF "-DCMAKE_INSTALL_NAME_DIR=$S/lib")

if [[ -z ${SKIP_DEPS:-} ]]; then  # SKIP_DEPS=1 reuses the libraries already in ./stage
# --- libpano13 (MacPorts endian-detection patch) ---
cd $BLD && rm -rf libpano13-$PANO && tar xf $SRC/libpano13-$PANO.tar.gz && cd libpano13-$PANO
patch -p0 < $ROOT/patches/libpano13-endian-detection.diff
cmake -S . -B _b -G Ninja $CMAKE_COMMON -DBUILD_DOC=OFF && cmake --build _b && cmake --install _b

# --- vigra (OpenEXR 3 from Homebrew works) ---
cd $BLD && rm -rf vigra-Version-${VIGRA//./-} && tar xf $SRC/vigra-$VIGRA.tar.gz && cd vigra-Version-${VIGRA//./-}
cmake -S . -B _b -G Ninja $CMAKE_COMMON -DWITH_VIGRANUMPY=OFF -DWITH_HDF5=OFF -DWITH_OPENEXR=ON \
  -DWITH_BOOST_GRAPH=OFF -DAUTOEXEC_TESTS=OFF -DAUTOBUILD_TESTS=OFF
cmake --build _b --target vigraimpex && cmake --install _b

# --- enblend-enfuse 4.2 ---
# Fix: the top-level VERSION file shadows <version> on case-insensitive APFS.
# OpenEXR off (4.2 wants OpenEXR 2). help2man is missing, so it is stubbed out.
cd $BLD && rm -rf enblend-enfuse-$ENBLEND && tar xf $SRC/enblend-enfuse-$ENBLEND.tar.gz && cd enblend-enfuse-$ENBLEND
./configure --prefix=$S --without-openexr --disable-openmp \
  CPPFLAGS="-I$S/include -I$HB/include" LDFLAGS="-L$S/lib -L$HB/lib" \
  CXXFLAGS="-O2 -std=c++14 -mmacosx-version-min=$TARGET" PKG_CONFIG_PATH=$S/lib/pkgconfig \
  ac_cv_prog_latex=false ac_cv_path_CONVERT=false ac_cv_path_DOT=false ac_cv_path_DVIPS=false \
  ac_cv_path_GNUPLOT=false ac_cv_path_MAKEINDEX=false ac_cv_path_SVGCONVERT=false
mv VERSION VERSION.txt
make -j8 HELP2MAN=true  # help2man is missing; man pages are not needed
mkdir -p $S/bin && cp src/enblend src/enfuse $S/bin/
fi

# --- ExifTool (Perl; Hugin copies it into the stitcher apps and runs it with /usr/bin/perl) ---
rm -rf $S/Image-ExifTool-*(N); tar xf $SRC/Image-ExifTool-$EXIFTOOL.tar.gz -C $S

# --- Hugin ---
# Fixes: drop the hard-coded 10.9 deployment target; link lz4 explicitly (FLANN's
# exported link line passes it as a bad relative path). OpenMP: Apple clang plus
# Homebrew libomp. Bundle mode looks for its inputs in mac/ExternalPrograms/repository.
cd $BLD && rm -rf hugin-$HUGIN && tar xf $SRC/hugin-$HUGIN.tar.bz2 && cd hugin-$HUGIN
sed -i '' 's|set(CMAKE_OSX_DEPLOYMENT_TARGET "10.9")|# deployment target set on the command line|' CMakeLists.txt
patch -p0 < $ROOT/patches/hugin-openmp-flags.diff
patch -p0 < $ROOT/patches/hugin-bundle-rpath-libs.diff
patch -p0 < $ROOT/patches/hugin-bundle-toolbox.diff
export HUGIN_RPATH_SEARCH="$S/lib $HB/lib"  # where the bundle script resolves @rpath/ references
ln -sfn $S mac/ExternalPrograms/repository
OMP=$HB/opt/libomp
OMPFLAGS="-Xpreprocessor -fopenmp"
LDEXTRA="-L$HB/lib -llz4 -L$OMP/lib -lomp"
cmake -S . -B _b -G "Unix Makefiles" $CMAKE_COMMON -DCMAKE_INSTALL_PREFIX=$DIST -DMAC_SELF_CONTAINED_BUNDLE=ON \
  -DwxWidgets_CONFIG_EXECUTABLE=$HB/bin/wx-config-3.2 -DBUILD_HSI=OFF \
  "-DOpenMP_C_FLAGS=$OMPFLAGS" "-DOpenMP_CXX_FLAGS=$OMPFLAGS" \
  "-DCMAKE_C_FLAGS=-I$OMP/include" "-DCMAKE_CXX_FLAGS=-I$OMP/include" \
  "-DCMAKE_EXE_LINKER_FLAGS=$LDEXTRA" "-DCMAKE_SHARED_LINKER_FLAGS=$LDEXTRA"
grep -q 'Compiler supports OpenMP' <(cmake -S . -B _b 2>&1) || { echo "OpenMP not found"; exit 1; }
cmake --build _b -j 10
rm -rf $DIST && cmake --install _b

# --- Check and sign ---
# Every load command must point inside the bundle or at the system.
bad=$(find $DIST/Hugin -type f \( -perm -u+x -o -name '*.dylib' \) | while read f; do
  file -b "$f" | grep -q Mach-O || continue
  otool -L "$f" | tail -n +2 | awk '{print $1}' | { grep -vE '^(@executable_path|@loader_path|/usr/lib/|/System/)' || true; } | sed "s|^|$f: |"
done)
[[ -z $bad ]] || { echo "Unbundled library references:"; echo $bad; exit 1; }
# Ad-hoc signature, inside out (install_name_tool invalidates the linker's signatures).
find $DIST/Hugin -type f \( -name '*.dylib' -o -perm -u+x \) | while read f; do
  if file -b "$f" | grep -q Mach-O; then codesign --force --sign - "$f"; fi
done
for app in $DIST/Hugin/*.app; do codesign --force --sign - "$app"; done
for app in $DIST/Hugin/*.app; do codesign --verify "$app"; done  # not --strict: upstream links Hugin.app/Contents/Resources/HuginStitchProject.app to its sibling

echo "Done: $DIST/Hugin"
