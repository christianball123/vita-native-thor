#!/bin/bash
# Vita Native for the AYN Thor: the arm64 AppImage, built on an x86_64 Linux machine.
#   thor/setup-toolchain.sh <downloads>     once (the aarch64 toolchain in ~/toolchains/thor, the x86_64 zig beside it)
#   thor/build-appimage.sh <downloads> [out.AppImage]
# What goes in: the pipeline, runtime, recompiler and packs as `vitarecomp dist` ships them (committed files only), the
# launcher built with VITA_NATIVE, the toolchain (zig's clang for aarch64, SDL3, zlib, FFmpeg's H.264 decoder, an FFmpeg
# program for the English movies), python-build-standalone 3.13 aarch64 with requirements.txt's packages for aarch64.
set -euo pipefail
DL=$(cd "${1:?usage: build-appimage.sh <downloads> [out.AppImage]}" && pwd)
H=$(cd "$(dirname "$0")" && pwd); ROOT=$(dirname "$H")
OUT=${2:-$ROOT/build/Vita-Native-aarch64.AppImage}
LT=${ATIV_THOR_TOOLCHAIN:-$HOME/toolchains/thor}; HZ=${ATIV_HOST_ZIG_DIR:-$HOME/toolchains/zig-host}
[[ -x $LT/bin/cc && -f $LT/SDL3/lib/libSDL3.so.0 && -x $HZ/zig ]] || { echo "no toolchain: run thor/setup-toolchain.sh first"; exit 1; }
[[ -z $(git -C "$ROOT" status --porcelain --untracked-files=no) ]] || { echo "commit your changes first: vitarecomp dist ships committed files"; exit 1; }
export ATIV_ZIG=$HZ/zig
W=$ROOT/build/appimage; A=$W/AppDir; N=$A/nativ
rm -rf "$A"; mkdir -p "$N"

# the launcher, Vita Native's
NATIV_LAUNCHER_FLAGS=-DVITA_NATIVE ATIV_LINUX_TOOLCHAIN=$LT zsh "$ROOT/launcher/build.sh" "$ROOT/launcher/nativ"
# the shipped tree (its version.txt is this commit's; updates.txt: the in-app update notice watches this repository)
NATIV_RELEASES=${VITA_NATIVE_RELEASES:-christianball123/vita-native-thor} python3 "$ROOT/pipeline/vitarecomp.py" dist "$N"

# the toolchain: what builds need, nothing of its downloads or build trees
mkdir -p "$N/toolchain"
for d in bin zig SDL3 zlib ffmpeg ffmpeg-cli; do rsync -a --delete "$LT/$d/" "$N/toolchain/$d/"; done
rm -rf "$N/toolchain/SDL3/lib/cmake" "$N/toolchain/SDL3/lib/pkgconfig" "$N/toolchain/ffmpeg/lib/pkgconfig" "$N/toolchain/cache"
rm -rf "$N/toolchain/zig/doc"

# Python 3.13 for aarch64 with the pipeline's packages (pip picks aarch64 wheels for it from here)
P=$W/python
if [[ ! -x $P/python/bin/python3 ]]; then
  rm -rf "$P"; mkdir -p "$P"; tar xzf "$DL/py-arm64.tar.gz" -C "$P"
  pip install -q --disable-pip-version-check --target "$P/python/lib/python3.13/site-packages" --platform manylinux2014_aarch64 \
    --platform manylinux_2_17_aarch64 --platform manylinux_2_28_aarch64 --only-binary=:all: --python-version 3.13 \
    --implementation cp --abi cp313 --abi abi3 --abi none -r "$ROOT/requirements.txt"
  find "$P" -name __pycache__ -prune -exec rm -rf {} + ; rm -rf "$P/python/lib/python3.13/test" "$P/python/lib/python3.13/idlelib" "$P/python/lib/python3.13/tkinter"
fi
rsync -a "$P/python/" "$N/python/"

# the AppImage's own files
install -m755 "$H/AppRun" "$A/AppRun"
cp "$ROOT/assets/brand/png/icon-256.png" "$A/vita-native.png"; ln -sf vita-native.png "$A/.DirIcon"
cat > "$A/vita-native.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Vita Native
Comment=Your PS Vita games rebuilt as native programs for the AYN Thor
Exec=AppRun
Icon=vita-native
Categories=Game;
Terminal=false
EOF
mkdir -p "$A/licenses"
cp "$ROOT/LICENSE" "$A/licenses/LICENSE-nativ.txt"; cp "$ROOT/THIRD_PARTY.md" "$A/licenses/"
cp "$LT/zig/LICENSE" "$A/licenses/LICENSE-zig.txt" 2>/dev/null || true

# squashfs + the type-2 runtime for aarch64
mkdir -p "$(dirname "$OUT")"; rm -f "$W/fs.squashfs"
mksquashfs "$A" "$W/fs.squashfs" -root-owned -noappend -comp zstd -Xcompression-level 19 -b 1M -quiet
cat "$DL/runtime-aarch64" "$W/fs.squashfs" > "$OUT.tmp"; chmod +x "$OUT.tmp"; mv -f "$OUT.tmp" "$OUT"
echo "built $OUT ($(du -h "$OUT" | cut -f1); $(cat "$N/version.txt"))"
