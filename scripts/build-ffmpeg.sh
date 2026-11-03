#!/bin/sh
# Builds a minimal, self-contained LGPL ffmpeg + ffprobe for bundling into Hap Cutter.app.
# Output: build/ffmpeg/bin/{ffmpeg,ffprobe}, plus licence files in build/ffmpeg/licenses.
#
# - All of ffmpeg's built-in decoders/demuxers (H.264, HEVC, ProRes, DNxHD, VP9, MPEG-2, HAP, …).
# - Snappy (built from source, static, BSD) for the HAP encoder.
# - VideoToolbox for the hardware H.264 encoder used by preview copies.
# - No GPL or non-free components, no network, nothing linked beyond macOS itself.
#
# Needs: Xcode Command Line Tools and pkg-config. Nothing from Homebrew is linked in.
set -eu
cd "$(dirname "$0")/.."

FFMPEG_VERSION=9.0.2
# Matches Homebrew's ffmpeg formula for this version.
FFMPEG_SHA256=8c3850283eb25fa026482078a04051e0be17347b09ef81a0849bec15a96e002e
SNAPPY_VERSION=1.3.1
# Matches Homebrew's snappy formula for this version.
SNAPPY_SHA256=893f708a0bf4b5529d555ffcee390e940e932fcf90261f682604475a76cd0247
MACOS_MIN=14.0

WORK="$PWD/build/ffmpeg"
TARBALL="$WORK/download/ffmpeg-$FFMPEG_VERSION.tar.xz"
SNAPPY_TARBALL="$WORK/download/snappy-$SNAPPY_VERSION.tar.gz"
SRC="$WORK/src/ffmpeg-$FFMPEG_VERSION"
SNAPPY_SRC="$WORK/src/snappy-$SNAPPY_VERSION"
DEPS="$WORK/deps"
OUT="$WORK/bin"

mkdir -p "$WORK/download" "$WORK/src"
if [ ! -f "$TARBALL" ]; then
    curl -fL -o "$TARBALL" "https://ffmpeg.org/releases/ffmpeg-$FFMPEG_VERSION.tar.xz"
fi
if [ ! -f "$SNAPPY_TARBALL" ]; then
    curl -fL -o "$SNAPPY_TARBALL" "https://github.com/google/snappy/archive/refs/tags/$SNAPPY_VERSION.tar.gz"
fi
echo "$FFMPEG_SHA256  $TARBALL" | shasum -a 256 -c
echo "$SNAPPY_SHA256  $SNAPPY_TARBALL" | shasum -a 256 -c
rm -rf "$SRC" "$SNAPPY_SRC"
tar -xf "$TARBALL" -C "$WORK/src"
tar -xzf "$SNAPPY_TARBALL" -C "$WORK/src"

# --- Snappy: compiled directly (no CMake), targeting the same macOS version as ffmpeg.
rm -rf "$DEPS"
mkdir -p "$DEPS/lib" "$DEPS/include" "$DEPS/obj"
SNAPPY_MAJOR=$(echo "$SNAPPY_VERSION" | cut -d. -f1)
SNAPPY_MINOR=$(echo "$SNAPPY_VERSION" | cut -d. -f2)
SNAPPY_PATCH=$(echo "$SNAPPY_VERSION" | cut -d. -f3)
sed -e 's/${HAVE_SYS_UIO_H_01}/1/g' \
    -e "s/\${PROJECT_VERSION_MAJOR}/$SNAPPY_MAJOR/" \
    -e "s/\${PROJECT_VERSION_MINOR}/$SNAPPY_MINOR/" \
    -e "s/\${PROJECT_VERSION_PATCH}/$SNAPPY_PATCH/" \
    "$SNAPPY_SRC/snappy-stubs-public.h.in" > "$SNAPPY_SRC/snappy-stubs-public.h"
cat > "$SNAPPY_SRC/config.h" <<'CONFIG'
#ifndef THIRD_PARTY_SNAPPY_OPENSOURCE_CMAKE_CONFIG_H_
#define THIRD_PARTY_SNAPPY_OPENSOURCE_CMAKE_CONFIG_H_
#define HAVE_ATTRIBUTE_ALWAYS_INLINE 1
#define HAVE_BUILTIN_CTZ 1
#define HAVE_BUILTIN_EXPECT 1
#define HAVE_BUILTIN_PREFETCH 1
#define HAVE_FUNC_MMAP 1
#define HAVE_FUNC_SYSCONF 1
#define HAVE_LIBLZO2 0
#define HAVE_LIBZ 0
#define HAVE_LIBLZ4 0
#define HAVE_SYS_MMAN_H 1
#define HAVE_SYS_RESOURCE_H 1
#define HAVE_SYS_TIME_H 1
#define HAVE_SYS_UIO_H 1
#define HAVE_UNISTD_H 1
#define HAVE_WINDOWS_H 0
#define SNAPPY_HAVE_SSSE3 0
#define SNAPPY_HAVE_X86_CRC32 0
#define SNAPPY_HAVE_BMI2 0
#define SNAPPY_HAVE_NEON 1
#define SNAPPY_RVV_1 0
#define SNAPPY_RVV_0_7 0
#define SNAPPY_HAVE_NEON_CRC32 0
#define SNAPPY_IS_BIG_ENDIAN 0
#endif
CONFIG
for f in snappy snappy-c snappy-sinksource snappy-stubs-internal; do
    clang++ -std=c++17 -O2 -DNDEBUG -arch arm64 -mmacosx-version-min=$MACOS_MIN \
        -I"$SNAPPY_SRC" -c "$SNAPPY_SRC/$f.cc" -o "$DEPS/obj/$f.o"
done
ar rcs "$DEPS/lib/libsnappy.a" "$DEPS"/obj/*.o
cp "$SNAPPY_SRC/snappy-c.h" "$SNAPPY_SRC/snappy.h" "$SNAPPY_SRC/snappy-sinksource.h" \
    "$SNAPPY_SRC/snappy-stubs-public.h" "$DEPS/include/"

# ffmpeg's configure hard-codes -lstdc++, which macOS no longer ships: give it an empty
# stand-in. The real C++ runtime comes from -lc++ below.
echo "" | clang -x c -c - -o "$DEPS/obj/empty.o"
ar rcs "$DEPS/lib/libstdc++.a" "$DEPS/obj/empty.o"

# --- ffmpeg
cd "$SRC"
./configure \
    --cc=clang \
    --arch=arm64 \
    --enable-static --disable-shared \
    --disable-autodetect \
    --disable-programs --enable-ffmpeg --enable-ffprobe \
    --disable-doc --disable-network \
    --enable-videotoolbox \
    --enable-zlib --enable-bzlib --enable-iconv \
    --enable-libsnappy \
    --extra-cflags="-I$DEPS/include -mmacosx-version-min=$MACOS_MIN" \
    --extra-ldflags="-L$DEPS/lib -mmacosx-version-min=$MACOS_MIN" \
    --extra-libs="-lc++ -liconv"
make -j"$(sysctl -n hw.ncpu)" ffmpeg ffprobe

rm -rf "$OUT" "$WORK/licenses"
mkdir -p "$OUT" "$WORK/licenses"
cp ffmpeg ffprobe "$OUT/"
strip "$OUT/ffmpeg" "$OUT/ffprobe"
cp COPYING.LGPLv2.1 "$WORK/licenses/FFmpeg-LGPL-2.1.txt"
cp "$SNAPPY_SRC/COPYING" "$WORK/licenses/Snappy-BSD.txt"
cat > "$WORK/licenses/README.txt" <<EOF
Hap Cutter bundles FFmpeg $FFMPEG_VERSION (https://ffmpeg.org), licensed under the
GNU LGPL v2.1 or later, built without GPL or non-free components. The source code is
available at https://ffmpeg.org/releases/ffmpeg-$FFMPEG_VERSION.tar.xz and the exact build
configuration is in scripts/build-ffmpeg.sh of the Hap Cutter source.

FFmpeg is statically linked with Snappy $SNAPPY_VERSION (https://github.com/google/snappy),
BSD licence; see Snappy-BSD.txt.
EOF

# Must only link against macOS system libraries.
if otool -L "$OUT/ffmpeg" "$OUT/ffprobe" | grep -v ':$' | grep -v -E '/usr/lib/|/System/Library/'; then
    echo "error: ffmpeg links against non-system libraries (above)" >&2
    exit 1
fi
"$OUT/ffmpeg" -hide_banner -h encoder=hap >/dev/null
echo "Built $OUT/ffmpeg and $OUT/ffprobe ($("$OUT/ffmpeg" -version | head -1))"
