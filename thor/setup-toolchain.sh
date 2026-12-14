#!/bin/bash
# Vita Native for the AYN Thor: the self-contained Linux arm64 toolchain, built on an x86_64 Linux machine.
# Same layout as runtime/platform/linux/setup-toolchain.sh (zig's clang aimed at glibc $GLIBC, SDL3, zlib, FFmpeg's H.264
# decoder), but every library and the shipped compiler are aarch64. Builds here use the x86_64 zig (ATIV_ZIG) to
# cross-compile; the wrappers in bin/ use the shipped aarch64 zig when ATIV_ZIG isn't set (on the Thor).
#   thor/setup-toolchain.sh <downloads folder>
# The downloads folder holds: the two ziglang 0.15.2 wheels from PyPI (x86/ and arm/), SDL3-3.4.16.tar.gz,
# zlib-1.3.1.tar.gz, ffmpeg-src/ (git tag n7.1.1), ffmpeg-cli-arm64.tar.xz (BtbN linuxarm64-gpl, the movie encoder for the
# English pack), py-arm64.tar.gz (python-build-standalone 3.13 aarch64).
set -euo pipefail
DL=$(cd "${1:?usage: setup-toolchain.sh <downloads>}" && pwd)
GLIBC=2.28
TGT=aarch64-linux-gnu.$GLIBC
D=${ATIV_THOR_TOOLCHAIN:-$HOME/toolchains/thor}
HZ=${ATIV_HOST_ZIG_DIR:-$HOME/toolchains/zig-host}
mkdir -p "$D/bin" "$D/work"
verify() { local h; h=$(sha256sum "$1" | awk '{print $1}'); [[ $h == "$2" ]] || { echo "checksum mismatch: $1"; exit 1; }; }
verify "$DL/SDL3-3.4.16.tar.gz" 7322236cd12090c3eb40b9728be4d49c76f66ad17d04369584d4ecad5cf77c68
verify "$DL/zlib-1.3.1.tar.gz" 9a93b2b7dfdac77ceba5a558a580e74667dd6fede4585b91eefb60f03b72df23

unwheel() {   # <wheel> <dest>: the wheel's ziglang/ folder (zig and its lib/) as <dest>
  rm -rf "$2.tmp"; mkdir -p "$2.tmp"; python3 -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$1" "$2.tmp"
  rm -rf "$2"; mv "$2.tmp/ziglang" "$2"; rm -rf "$2.tmp"; chmod +x "$2/zig"
  rm -rf "$2/__init__.py" "$2/__main__.py" "$2/__pycache__"
}
[[ -x $HZ/zig ]] || unwheel "$(ls "$DL"/x86/ziglang-*.whl)" "$HZ"
[[ -x $D/zig/zig ]] || unwheel "$(ls "$DL"/arm/ziglang-*.whl)" "$D/zig"
file "$D/zig/zig" | grep -q aarch64 || { echo "the shipped zig isn't aarch64"; exit 1; }

# the compiler as plain executables, relative to where the toolchain sits. ATIV_ZIG: another zig to run (the build
# machine's x86_64 one); the target is always aarch64 Linux, glibc $GLIBC (ArmadaOS has far newer)
for t in cc:cc c++:c++ ar:ar ranlib:ranlib; do n=${t%%:*}; sub=${t##*:}
  tgt=; [[ $n == cc || $n == c++ ]] && tgt="-target $TGT"
  if [[ -n $tgt ]]; then run='L=$(mktemp -d "${TMPDIR:-/tmp}/nativ-zig.XXXXXX") || exit 1
ZIG_LOCAL_CACHE_DIR=$L "$Z" '"$sub $tgt"' "$@"; r=$?; rm -rf "$L"; exit $r'
  else run='exec "$Z" '"$sub"' "$@"'; fi
  cat > "$D/bin/$n" <<EOF
#!/bin/sh
D=\$(cd "\$(dirname "\$0")/.." && pwd)
Z=\${ATIV_ZIG:-\$D/zig/zig}
: "\${ZIG_GLOBAL_CACHE_DIR:=\$D/cache}"; export ZIG_GLOBAL_CACHE_DIR
$run
EOF
  chmod +x "$D/bin/$n"
done
export ATIV_ZIG=$HZ/zig
CC="$D/bin/cc"; CXX="$D/bin/c++"
cd "$D/work"

if [[ ! -f $D/zlib/lib/libz.a ]]; then
  rm -rf zlib-src; mkdir zlib-src; tar xzf "$DL/zlib-1.3.1.tar.gz" -C zlib-src --strip-components 1
  mkdir -p "$D/zlib/lib" "$D/zlib/include" "$D/zlib/share/licenses"
  ( cd zlib-src && for f in adler32 crc32 deflate infback inffast inflate inftrees trees zutil compress uncompr gzclose gzlib gzread gzwrite; do "$CC" -O2 -fPIC -D_LARGEFILE64_SOURCE=1 -DHAVE_UNISTD_H -c $f.c -o $f.o; done
    "$D/bin/ar" rcs "$D/zlib/lib/libz.a" *.o; cp zlib.h zconf.h "$D/zlib/include/"; cp LICENSE "$D/zlib/share/licenses/" )
fi

if [[ ! -f $D/SDL3/lib/libSDL3.so.0 ]]; then
  # SDL's backends' headers without the build machine's C library headers (zig's glibc headers stay the only ones). The
  # headers are only declarations: X11, Wayland (KDE and gamescope on ArmadaOS), PipeWire, PulseAudio, ALSA, udev, dbus
  # are all loaded at run time
  rm -rf sdl-inc; mkdir sdl-inc
  for h in X11 xkbcommon KHR EGL GL GLES2 GLES3 drm libdrm gbm.h libudev.h alsa pulse pipewire-0.3 spa-0.2 libdecor-0 dbus-1.0 libusb-1.0 \
           wayland-client.h wayland-client-core.h wayland-client-protocol.h wayland-cursor.h wayland-egl.h wayland-egl-core.h wayland-util.h wayland-version.h; do
    [[ -e /usr/include/$h ]] && ln -s "/usr/include/$h" "sdl-inc/$h"
  done
  mkdir -p sdl-inc/dbus-arch-root/dbus
  cp "$(ls /usr/lib/*/dbus-1.0/include/dbus/dbus-arch-deps.h | head -1)" sdl-inc/dbus-arch-root/dbus/   # (LP64: the same on aarch64)
  INC="-isystem $D/work/sdl-inc -isystem $D/work/sdl-inc/dbus-1.0 -isystem $D/work/sdl-inc/dbus-arch-root -isystem $D/work/sdl-inc/pipewire-0.3 -isystem $D/work/sdl-inc/spa-0.2 -isystem $D/work/sdl-inc/libdecor-0 -isystem $D/work/sdl-inc/libdrm -isystem $D/work/sdl-inc/libusb-1.0"
  # (cross-compiling, CMake's FindX11 looks for aarch64 libraries: hand it the build machine's. SDL only reads their sonames
  # -- libX11.so.6 and so on, the same on every architecture -- and loads them at run time; nothing links against them)
  X11LIBS=; L=/usr/lib/x86_64-linux-gnu
  for x in X11:X11 Xext:Xext Xcursor:Xcursor Xi:Xi Xrandr:Xrandr Xss:Xss Xfixes:Xfixes Xtst:Xtst Xrender:Xrender; do
    v=${x%%:*}; f=${x##*:}; if [[ -e $L/lib$f.so ]]; then X11LIBS="$X11LIBS -DX11_${v}_LIB=$L/lib$f.so"; fi; done
  X11LIBS="$X11LIBS -DX11_X11_INCLUDE_PATH=/usr/include"
  rm -rf sdl-src sdl-build; mkdir sdl-src; tar xzf "$DL/SDL3-3.4.16.tar.gz" -C sdl-src --strip-components 1
  cmake -S sdl-src -B sdl-build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$D/SDL3" -DCMAKE_INSTALL_LIBDIR=lib \
    -DCMAKE_SYSTEM_NAME=Linux -DCMAKE_SYSTEM_PROCESSOR=aarch64 $X11LIBS \
    -DCMAKE_C_COMPILER="$CC" -DCMAKE_CXX_COMPILER="$CXX" -DCMAKE_AR="$D/bin/ar" -DCMAKE_RANLIB="$D/bin/ranlib" \
    -DCMAKE_C_FLAGS="$INC" -DCMAKE_CXX_FLAGS="$INC" -DPKG_CONFIG_EXECUTABLE=/usr/bin/pkg-config \
    -DSDL_SHARED=ON -DSDL_STATIC=OFF -DSDL_TESTS=OFF -DSDL_EXAMPLES=OFF -DSDL_INSTALL_DOCS=OFF \
    -DCMAKE_LINK_DEPENDS_USE_LINKER=OFF -DSDL_X11=ON -DSDL_WAYLAND=ON -DSDL_VULKAN=ON -DSDL_PIPEWIRE=ON -DSDL_PULSEAUDIO=ON -DSDL_ALSA=ON \
    -DSDL_HIDAPI_LIBUSB=OFF -DSDL_JACK=OFF -DSDL_SNDIO=OFF -DSDL_KMSDRM=OFF -DSDL_RPATH=OFF > sdl-configure.log
  cmake --build sdl-build > sdl-build.log 2>&1 && cmake --install sdl-build >> sdl-build.log 2>&1
  for b in VIDEO_DRIVER_X11 VIDEO_DRIVER_WAYLAND GPU_VULKAN AUDIO_DRIVER_PIPEWIRE AUDIO_DRIVER_PULSEAUDIO JOYSTICK_LINUX; do
    grep -q "define SDL_$b 1" sdl-build/include-config-release/build_config/SDL_build_config.h || { echo "SDL was configured without $b"; rm -f "$D/SDL3/lib/libSDL3.so.0"; exit 1; }; done
fi

if [[ ! -f $D/ffmpeg/lib/libavcodec.a ]]; then
  rm -rf ffmpeg-build; cp -a "$DL/ffmpeg-src" ffmpeg-build; rm -rf ffmpeg-build/.git
  # (zig cc assembles FFmpeg's NEON .S files itself: --as is the C compiler; HAVE_SYSCTL off as upstream's script does)
  ( cd ffmpeg-build && ./configure --prefix="$D/ffmpeg" --enable-cross-compile --arch=aarch64 --target-os=linux \
      --cc="$CC" --cxx="$CXX" --as="$CC" --ar="$D/bin/ar" --ranlib="$D/bin/ranlib" --nm=nm \
      --enable-static --disable-shared --enable-pic --disable-everything --disable-programs --disable-doc --disable-network --disable-autodetect \
      --disable-avdevice --disable-avformat --disable-swscale --disable-swresample --disable-avfilter --disable-debug \
      --enable-decoder=h264 --enable-parser=h264 --enable-parser=hevc > ../ffmpeg-configure.log \
    && sed -i 's/^#define HAVE_SYSCTL 1/#define HAVE_SYSCTL 0/' config.h \
    && make -j"$(nproc)" > ../ffmpeg-build.log 2>&1 && make install >> ../ffmpeg-build.log 2>&1 )
  mkdir -p "$D/ffmpeg/share/licenses"; cp ffmpeg-build/LICENSE.md ffmpeg-build/COPYING.LGPLv2.1 "$D/ffmpeg/share/licenses/"
  printf 'FFmpeg 7.1.1 (LGPL 2.1 or later), unmodified: https://github.com/FFmpeg/FFmpeg/tree/n7.1.1\nbuilt by thor/setup-toolchain.sh with only the H.264 decoder and parsers enabled.\n' > "$D/ffmpeg/share/licenses/SOURCE.txt"
fi

# the FFmpeg program the English pack re-encodes the movies with (libx264): BtbN's static linuxarm64 GPL build, as is
if [[ ! -x $D/ffmpeg-cli/ffmpeg ]]; then
  rm -rf ffcli; mkdir ffcli; tar xJf "$DL/ffmpeg-cli-arm64.tar.xz" -C ffcli --strip-components 1
  mkdir -p "$D/ffmpeg-cli"; cp ffcli/bin/ffmpeg "$D/ffmpeg-cli/"; cp ffcli/LICENSE.txt "$D/ffmpeg-cli/LICENSE.txt" 2>/dev/null || true
  echo "FFmpeg (GPL) from https://github.com/BtbN/FFmpeg-Builds (latest linuxarm64-gpl), unmodified" > "$D/ffmpeg-cli/SOURCE.txt"
fi
echo "toolchain: $D (zig $("$HZ/zig" version) for $TGT; SDL3 $([[ -f $D/SDL3/lib/libSDL3.so.0 ]] && echo built || echo MISSING); zlib; FFmpeg $([[ -f $D/ffmpeg/lib/libavcodec.a ]] && echo built || echo MISSING))"
