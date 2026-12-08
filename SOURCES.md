# Sources of the release builds

Where to get the source code of everything inside a release build. Each release names the commit of this repo it was built from; `build.sh` and `patches/` at that commit hold every change made to the sources below. The release build is offered under GPL version 3 for the components licensed "GPL-2.0-or-later" (gsl is GPL-3.0-or-later).

If a link below no longer works, open an issue in this repo and the archive will be provided.

## v2026.0.0-test1

Built from commit [b1596a7](https://github.com/josk0/hugin-mac/tree/b1596a7ed923df14a6ced1e4688aa25eab10a646).

Built from source by `build.sh` (SHA-256 in `build.sh`):

| Component | Version | Licence | Source |
|---|---|---|---|
| Hugin | 2026.0.0 | GPL-2.0-or-later | https://downloads.sourceforge.net/project/hugin/hugin/hugin-2026.0/hugin-2026.0.0.tar.bz2 |
| libpano13 | 2.9.23 | GPL-2.0-or-later | https://downloads.sourceforge.net/project/panotools/libpano13/libpano13-2.9.23/libpano13-2.9.23.tar.gz |
| vigra | 1.12.4 | MIT | https://github.com/ukoethe/vigra/archive/refs/tags/Version-1-12-4.tar.gz |
| enblend-enfuse | 4.2 | GPL-2.0-or-later | https://downloads.sourceforge.net/project/enblend/enblend-enfuse/enblend-enfuse-4.2/enblend-enfuse-4.2.tar.gz |
| ExifTool | 13.66 | Artistic-1.0 or GPL-1.0-or-later | https://downloads.sourceforge.net/project/exiftool/Image-ExifTool-13.66.tar.gz |

Homebrew builds, unchanged (each formula on https://github.com/Homebrew/homebrew-core is the build recipe):

| Component | Version | Licence | Source |
|---|---|---|---|
| boost | 1.92.0 | BSL-1.0 | https://github.com/boostorg/boost/releases/download/boost-1.92.0/boost-1.92.0-b2-nodocs.tar.xz |
| brotli | 1.2.1 | MIT | https://github.com/google/brotli/archive/refs/tags/v1.2.1.tar.gz |
| exiv2 | 0.28.9 | GPL-2.0-or-later | https://github.com/Exiv2/exiv2/archive/refs/tags/v0.28.9.tar.gz |
| fftw | 3.3.11 | GPL-2.0-or-later | https://fftw.org/fftw-3.3.11.tar.gz |
| flann | 1.9.2 | BSD-3-Clause | https://github.com/flann-lib/flann/archive/refs/tags/1.9.2.tar.gz |
| glew | 2.3.1 | BSD-3-Clause | https://downloads.sourceforge.net/project/glew/glew/2.3.1/glew-2.3.1.tgz |
| gsl | 2.9 | GPL-3.0-or-later | https://ftpmirror.gnu.org/gsl/gsl-2.9.tar.gz |
| imath | 3.2.3 | BSD-3-Clause | https://github.com/AcademySoftwareFoundation/Imath/archive/refs/tags/v3.2.3.tar.gz |
| jpeg-turbo | 3.2.1 | IJG, Zlib, BSD-3-Clause | https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/3.2.1/libjpeg-turbo-3.2.1.tar.gz |
| libomp | 23.1.7 | MIT | https://github.com/llvm/llvm-project/releases/download/llvmorg-23.1.7/llvm-project-23.1.7.src.tar.xz |
| libpng | 1.6.59 | libpng-2.0 | https://downloads.sourceforge.net/project/libpng/libpng16/1.6.59/libpng-1.6.59.tar.xz |
| libtiff | 4.7.2 | libtiff | https://download.osgeo.org/libtiff/tiff-4.7.2.tar.gz |
| little-cms2 | 2.20 | MIT | https://downloads.sourceforge.net/project/lcms/lcms/2.20/lcms2-2.20.tar.gz |
| lz4 | 1.11.1 | BSD-2-Clause | https://github.com/lz4/lz4/archive/refs/tags/v1.11.1.tar.gz |
| openexr | 3.5.5 | BSD-3-Clause | https://github.com/AcademySoftwareFoundation/openexr/archive/refs/tags/v3.5.5.tar.gz |
| openjph | 0.33.0 | BSD-2-Clause | https://github.com/aous72/OpenJPH/archive/refs/tags/0.33.0.tar.gz |
| sqlite | 3.54.1 | public domain | https://www.sqlite.org/2026/sqlite-autoconf-3540100.tar.gz |
| wxWidgets | 3.2.12 | LGPL-2.0-or-later with wxWindows exception | https://github.com/wxWidgets/wxWidgets/releases/download/v3.2.12/wxWidgets-3.2.12.tar.bz2 |
| zstd | 1.6.0 | BSD-3-Clause or GPL-2.0-only | https://github.com/meta/zstd/archive/refs/tags/v1.6.0.tar.gz |
