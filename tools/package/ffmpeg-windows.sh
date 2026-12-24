#!/bin/bash
# Builds the FFmpeg the Windows installer ships, on this server: LGPL shared libraries for x64 with every
# decoder, demuxer, parser and protocol FFmpeg has itself, as the Mac build has them (macos/dependencies.sh).
# Added: dav1d (AV1), soxr (the audio resampler), zlib, bzip2 and NVIDIA's decoder (hevc_cuvid).
# Of the devices only DirectShow, for a camera or a capture stick behind the lyrics (core/src/cameras.rs).
# Left out: encoders, filters, the other devices and every muxer but MOV (core/src/import/canva.rs); nothing calls them.
#   ffmpeg-windows.sh         build once; the archive must match ffmpeg-windows.sha256. Prints its path.
#   ffmpeg-windows.sh --pin   build again and write ffmpeg-windows.sha256, after a change here
# The same script gives the same bytes on every run. vm-build.sh sends the archive to the Windows VM.
set -euo pipefail
umask 022
here=$(cd "$(dirname "$0")" && pwd)
store=${FFMPEG_STORE:-/var/lib/mypresenter-build}
commit=22b33bc19642b4bb46470fb06dd78706c07d8eb9 # n8.1.4-18, the commit of BtbN's build in 0.4.20 and before
name=ffmpeg-n8.1.4-18-win64-lgpl
pin=$here/ffmpeg-windows.sha256
archive=$store/$name-$(sha256sum "$here/ffmpeg-windows.sh" | cut -c1-12).tar
if [[ ${1:-} != --pin && -f $archive ]] && echo "$(cut -d' ' -f1 "$pin")  $archive" | sha256sum -c --quiet - >&2; then
  echo "$archive"
  exit
fi

mkdir -p "$store"
work=$(mktemp -d "${FFMPEG_WORK:-${TMPDIR:-/tmp}}/ffmpeg-windows.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
{
downloads=${FFMPEG_DOWNLOADS:-$work/downloads}
mkdir -p "$downloads" "$work/src" "$work/out"
get() { # <sha256> <url> [file name]: a verified download, unpacked in the source folder
  local file=$downloads/${3:-${2##*/}}
  [[ -f $file ]] || { curl -fLsS --connect-timeout 20 --retry 5 --retry-all-errors -o "$file.part" "$2"; mv "$file.part" "$file"; }
  echo "$1  $file" | sha256sum -c -
  [[ $file == *.whl ]] || tar -xf "$file" -C "$work/src"
}
get 7f4e94c4c3a22644d55d161c15c3c0cb4aae2373a83af87e460bb8c0af7058be https://github.com/mstorsjo/llvm-mingw/releases/download/20261215/llvm-mingw-20261215-ucrt-ubuntu-22.04-x86_64.tar.xz
get 87336eba53b4acfe917424ab5d500d2b0054d9f5148d35c2273ccf2cfb712f0d https://www.nasm.us/pub/nasm/releasebuilds/3.02/nasm-3.02.tar.xz
get 7a0a42fbad2c72b18cfb78c6149e2005a8c425081380f7c6efdfd724afa389e2 https://files.pythonhosted.org/packages/c3/82/555c6632edbca6b5f76e37f1d82e9120a0bcad0f198a0180b6ed0fdcc10c/meson-1.13.0-py3-none-any.whl
get 65a24341b5ac09fcadcc37082660be40a94174e51a937fabf6e2cae26225fa2c https://files.pythonhosted.org/packages/6e/53/ebfed7b689c338dd8ebeec9c0730c8d56821292f14e2536e5f3ef1a05744/ninja-1.13.2-py3-none-manylinux2014_x86_64.manylinux_2_17_x86_64.whl
get 4f11c512053d7bab8d9e9b89bde3575add3e4c50a383b42ef6cb837035fc5a7c https://github.com/madler/zlib/releases/download/v1.4/zlib-1.4.tar.xz
get ab5a03176ee106d3f0fa90e381da478ddae405918153cca248e682cd0c4a2269 https://sourceware.org/pub/bzip2/bzip2-1.0.8.tar.gz
get ca96b1d0ba3f01f55de7231d775892b64994ba061aaeeaaa4f662a390b3abf9e https://downloads.videolan.org/pub/videolan/dav1d/1.5.5/dav1d-1.5.5.tar.xz
get b111c15fdc8c029989330ff559184198c161100a59312f5dc19ddeb9b5a15889 https://downloads.sourceforge.net/project/soxr/soxr-0.1.3-Source.tar.xz
get eab9d02d461035a4baded23d4f2e2834e5b17934820b79cea45baaf0c85383eb https://github.com/FFmpeg/nv-codec-headers/releases/download/n13.0.19.1/nv-codec-headers-13.0.19.1.tar.gz
get 29036ae975674902f9cccb72bc2e68413692cca510d76a9a98447edddb579fa5 "https://github.com/FFmpeg/FFmpeg/archive/$commit.tar.gz"

export SOURCE_DATE_EPOCH=1765324800 # 2025-12-10, fixed so that the archive never changes
jobs=${BUILD_JOBS:-16}
cd "$work/src"
mv llvm-mingw-* "$work/llvm"
cross=x86_64-w64-mingw32
root=$work/llvm/$cross # the libraries go into the compiler's own folder, so no build path reaches a DLL
export PATH="$work/llvm/bin:$work/src/nasm-3.02:$work/python/bin:$PATH"
export PKG_CONFIG_LIBDIR=$root/lib/pkgconfig
(cd nasm-3.02 && ./configure && make -j"$jobs" nasm)
python3 -I -m venv "$work/python"
"$work/python/bin/pip" install --no-index --no-deps --disable-pip-version-check "$downloads"/{meson,ninja}-*.whl

(cd zlib-1.4 && CHOST=$cross CC=$cross-gcc AR=$cross-ar RANLIB=$cross-ranlib ./configure --static --prefix="$root" && make -j"$jobs" install)
(cd bzip2-1.0.8 && make -j"$jobs" CC=$cross-gcc AR=$cross-ar RANLIB=$cross-ranlib libbz2.a && cp bzlib.h "$root/include/" && cp libbz2.a "$root/lib/")
cat > "$work/cross.meson" <<END
[binaries]
c = '$cross-gcc'
ar = '$cross-ar'
strip = '$cross-strip'
windres = '$cross-windres'
[host_machine]
system = 'windows'
cpu_family = 'x86_64'
cpu = 'x86_64'
endian = 'little'
END
(cd dav1d-1.5.5 && meson setup build --cross-file "$work/cross.meson" --prefix="$root" --libdir=lib --buildtype=release \
  --default-library=static -Denable_tools=false -Denable_tests=false && ninja -j"$jobs" -C build install)
(cd soxr-0.1.3-Source && cmake -S . -B build -DCMAKE_SYSTEM_NAME=Windows -DCMAKE_SYSTEM_PROCESSOR=x86_64 \
  -DCMAKE_C_COMPILER=$cross-gcc -DCMAKE_RC_COMPILER=$cross-windres -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$root" \
  -DBUILD_SHARED_LIBS=OFF -DBUILD_TESTS=OFF -DBUILD_EXAMPLES=OFF -DWITH_OPENMP=OFF && make -C build -j"$jobs" install)
make -C nv-codec-headers-13.0.19.1 PREFIX="$root" install

# --disable-autodetect: only what stands here. The configuration line is part of the licence record.
(cd "FFmpeg-$commit" && ./configure --prefix=/ffmpeg --enable-cross-compile --cross-prefix=$cross- --arch=x86_64 --target-os=mingw32 \
  --pkg-config=pkg-config --pkg-config-flags=--static --extra-ldflags=-Wl,--no-insert-timestamp,--build-id=none \
  --enable-shared --disable-static --disable-doc --disable-debug --disable-programs --enable-ffprobe \
  --disable-indevs --enable-indev=dshow --disable-outdevs --disable-avfilter --disable-encoders --disable-muxers --enable-muxer=mov \
  --disable-autodetect --enable-w32threads --enable-schannel --enable-zlib --enable-bzlib \
  --enable-libdav1d --enable-libsoxr --enable-ffnvcodec --enable-cuda --enable-cuvid || { tail -50 ffbuild/config.log; exit 1; }
for part in LIBDAV1D_DECODER HEVC_CUVID_DECODER H264_DECODER HEVC_DECODER VP8_DECODER VP9_DECODER PRORES_DECODER HAP_DECODER \
  MPEG4_DECODER MPEG2VIDEO_DECODER MJPEG_DECODER WMV3_DECODER VC1_DECODER AAC_DECODER MP3FLOAT_DECODER OPUS_DECODER VORBIS_DECODER \
  FLAC_DECODER ALAC_DECODER WMAV2_DECODER PCM_S24BE_DECODER MOV_DEMUXER MATROSKA_DEMUXER AVI_DEMUXER ASF_DEMUXER MPEGPS_DEMUXER \
  MPEGTS_DEMUXER OGG_DEMUXER AIFF_DEMUXER WAV_DEMUXER FLAC_DEMUXER MP3_DEMUXER AAC_DEMUXER FILE_PROTOCOL MOV_MUXER DSHOW_INDEV RAWVIDEO_DECODER; do
  grep -qx "#define CONFIG_$part 1" config_components.h || { echo "FFmpeg was configured without $part" >&2; exit 1; }
done
grep -qx '#define CONFIG_LIBSOXR 1' config.h && grep -qx '#define FFMPEG_LICENSE "LGPL version 2.1 or later"' config.h
make -j"$jobs" && make DESTDIR="$work/out" install)

out=$work/$name
mkdir -p "$out/licenses"
mv "$work/out/ffmpeg/bin" "$work/out/ffmpeg/include" "$out/"
mkdir "$out/lib"
mv "$out"/bin/*.lib "$out/lib/"
cp "FFmpeg-$commit/COPYING.LGPLv2.1" "$out/LICENSE.txt"
cp dav1d-1.5.5/COPYING "$out/licenses/dav1d.txt"
cp soxr-0.1.3-Source/LICENCE "$out/licenses/soxr.txt"
cp soxr-0.1.3-Source/COPYING.LGPL "$out/licenses/soxr-LGPL.txt"
cp zlib-1.4/LICENSE "$out/licenses/zlib.txt"
cp bzip2-1.0.8/LICENSE "$out/licenses/bzip2.txt"
sed -n '1,/\*\//p' "$root/include/ffnvcodec/dynlink_loader.h" > "$out/licenses/nv-codec-headers.txt"
cp "$here/ffmpeg-windows.sh" "$out/build.sh"
for dll in "$out"/bin/*.dll; do # nothing but Windows' own libraries and each other
  $cross-objdump -p "$dll" | awk '/DLL Name:/ {print $3}' | while read -r need; do
    [[ -f $out/bin/$need || ${need,,} =~ ^(api-ms-win-.*|kernel32|user32|advapi32|bcrypt|secur32|crypt32|ncrypt|ws2_32|ole32|oleaut32|shlwapi|shell32|psapi)(\.dll)?$ ]] ||
      { echo "${dll##*/} needs $need" >&2; exit 1; }
  done
done
tar --format=ustar --sort=name --mtime="@$SOURCE_DATE_EPOCH" --owner=0 --group=0 --numeric-owner --mode=u=rwX,go=rX \
  -cf "$work/archive.tar" -C "$work" "$name"
sum=$(sha256sum "$work/archive.tar" | cut -d' ' -f1)
if [[ ${1:-} == --pin ]]; then
  echo "$sum  $name.tar" > "$pin"
elif [[ $sum != "$(cut -d' ' -f1 "$pin")" ]]; then
  echo "This build has the hash $sum, not the pinned one" >&2
  exit 1
fi
mv "$work/archive.tar" "$archive"
ls -l "$out/bin"
} >&2
echo "$archive"
