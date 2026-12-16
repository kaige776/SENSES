#!/bin/sh
# GingerBox: static aarch64 qemu-arm (renamed libqemu_arm.so) build, run INSIDE
# an aarch64 Alpine container so glib/zlib are native static and no cross glib
# is needed. Mirrors qemu/build-android.sh (SENSES) configure line.
#
# env: VER (qemu version), LTO (1/0), OPT (opt level), SRC_ROOT (repo root)
set -eu

VER="${VER:-8.2.4}"
LTO="${LTO:-1}"
OPT="${OPT:--O3}"
SRC_ROOT="${SRC_ROOT:-/w}"
QEMU_SHA256="${QEMU_SHA256:-ecf5537feab92641b99d7482f551f2195d3a5bd34acef9d52bfbff353a607397}"

echo "== packages"
apk add -q --no-progress build-base meson samurai pkgconf python3 py3-pip \
    py3-setuptools py3-distlib bison flex linux-headers glib-dev glib-static \
    zlib-static curl tar xz

echo "== qemu-$VER archive"
mkdir -p /tmp/qb && cd /tmp/qb
[ -f "q-$VER.tar.xz" ] || curl -fsSL "https://download.qemu.org/qemu-$VER.tar.xz" -o "q-$VER.tar.xz"
echo "$QEMU_SHA256  q-$VER.tar.xz" | sha256sum -c - || { echo "!! archive sha256 mismatch"; exit 1; }

if [ ! -d "qemu-$VER" ]; then
  tar xf "q-$VER.tar.xz"
fi
cd "qemu-$VER"

echo "== patches"
n=0
for p in "$SRC_ROOT"/qemu/patches/*.patch; do
  [ -e "$p" ] || continue
  echo "   apply $(basename "$p")"
  patch -p1 -N -s < "$p" || { echo "!! patch failed: $(basename "$p")"; exit 1; }
  n=$((n+1))
done
echo "   applied $n patches"

echo "== shim sources"
cp -f "$SRC_ROOT"/qemu/src/* linux-user/
ls linux-user/guest_binder.c >/dev/null

echo "== configure"
mkdir -p build-static && cd build-static
CFG="--static --target-list=arm-linux-user --disable-system --disable-tools \
     --disable-docs --disable-guest-agent --disable-werror \
     --without-default-features --extra-cflags=$OPT \
     --extra-ldflags=-Wl,-z,max-page-size=16384"
[ "$LTO" = 1 ] && CFG="$CFG --enable-lto"
# shellcheck disable=SC2086
../configure $CFG

echo "== ninja"
ninja qemu-arm

mkdir -p "$SRC_ROOT/out"
cp -f qemu-arm "$SRC_ROOT/out/libqemu_arm.so"
cp -f qemu-arm "$SRC_ROOT/out/libqemu_arm.debug.so"
strip "$SRC_ROOT/out/libqemu_arm.so"
ls -l "$SRC_ROOT/out/libqemu_arm.so"
file "$SRC_ROOT/out/libqemu_arm.so" 2>/dev/null || readelf -h "$SRC_ROOT/out/libqemu_arm.so" | head -12
sha256sum "$SRC_ROOT/out/libqemu_arm.so" "$SRC_ROOT/out/libqemu_arm.debug.so"
echo "== done"
