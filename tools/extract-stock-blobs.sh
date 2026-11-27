#!/bin/sh
# Generate the halium-overlay files that come from Google or Halium images,
# so the repository does not redistribute them.
#
# usage: tools/extract-stock-blobs.sh [--check]
#   needs inputs/ from tools/fetch-inputs.sh (factory, halium), unzip, debugfs
#
# - system/lib64/libcamera_metadata.so: the Android 17 build from the stock
#   system.img. Halium 16's copy lacks the A17 camera tags (0x150006), so the
#   camera HAL fails every device with -ENODEV.
# - system/etc/linker.config.pb: Halium 16's file plus a provideLibs entry
#   for libcamera_metadata.so, which the A17 camera APEX requires.
#
# --check only verifies the files already in the overlay.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
IN=${INPUTS:-$HERE/inputs}
DST=$HERE/overlay/system/usr/share/halium-overlay/system
FACTORY=$IN/bluejay-cp2a.260705.006-factory-03992adc.zip
HALIUM=$IN/halium_halium_arm64.tar.xz
CAM_SHA=151401cead505ffaeaec5160dc7051f73667f13906ffd73dd705712c139085fe
LCP_SHA=0390b382e1dd522b1552879171334b8791986c54ebbf4068ab8af63db9dfef38

check() {
	echo "$CAM_SHA  $DST/lib64/libcamera_metadata.so" | sha256sum -c &&
	echo "$LCP_SHA  $DST/etc/linker.config.pb" | sha256sum -c
}
if [ "$1" = --check ]; then check; exit; fi

W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir -p "$DST/lib64" "$DST/etc"

# Factory zip -> image zip -> system.img (ext4) -> /system/lib64/libcamera_metadata.so
unzip -q -o "$FACTORY" '*/image-bluejay-*.zip' -d "$W"
unzip -q -o "$W"/*/image-bluejay-*.zip system.img -d "$W"
debugfs -R "dump /system/lib64/libcamera_metadata.so $DST/lib64/libcamera_metadata.so" "$W/system.img" 2>/dev/null
rm -rf "$W"/*

# Halium tarball -> android-rootfs.img (ext4) -> /system/etc/linker.config.pb
xz -dc "$HALIUM" | tar -x -C "$W" system/var/lib/lxc/android/android-rootfs.img
debugfs -R "dump /system/etc/linker.config.pb $W/base.pb" "$W/system/var/lib/lxc/android/android-rootfs.img" 2>/dev/null
python3 "$HERE/tools/linker-config-provide.py" "$W/base.pb" "$DST/etc/linker.config.pb" libcamera_metadata.so

check
