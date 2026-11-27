#!/bin/bash
# Build a flashable ubuntu.img (ext4 rootfs for system_b) without root:
# fakeroot + mke2fs -d instead of the loop mounts in build/system-image-from-ota.sh.
#
# usage: tools/mk-ubuntu-img.sh <rootfs.tar.gz> <halium_halium_arm64.tar.xz> <device_bluejay.tar.xz> <out.img> [debug-overlay-dir]
#
# Environment:
#   EXTRA_DEBS        .deb files installed over the rootfs (tools/install-debs.py),
#                     e.g. the radio@1.6 packages from packages/radio16/build.sh
#   DEBUG_SSH_PUBKEY  public key file for root ssh; only with test/rootfs-debug
#
# Same steps as build/prepare-fake-ota.sh (devel-flashable): rootfs, then the
# Halium generic tarball, the device tarball and a version tarball, each
# unpacked over system/; partitions/ is dropped.
set -e
[ "$(id -u)" -ne 0 ] && exec fakeroot -- "$0" "$@"

ROOTFS="$(realpath "$1")"; HALIUM="$(realpath "$2")"; DEVICE="$(realpath "$3")"; OUT="$(realpath -m "$4")"
DEBUG_OVERLAY="${5:+$(realpath "$5")}"
EXTRA_DEBS="$(for d in $EXTRA_DEBS; do realpath "$d"; done)"
[ -n "$DEBUG_SSH_PUBKEY" ] && DEBUG_SSH_PUBKEY="$(realpath "$DEBUG_SSH_PUBKEY")"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
. "$HERE/deviceinfo"
SIZE="${deviceinfo_system_partition_size:-4500M}"
W="${WORKDIR:-$(mktemp -d)}"
rm -rf "$W/system"; mkdir -p "$W/system"
cd "$W"

echo "rootfs: $ROOTFS"
tar xpzf "$ROOTFS" --numeric-owner -C system

# devel-flashable tweaks from prepare-fake-ota.sh
echo "start on startup" > system/etc/init/ssh.override 2>/dev/null || true
cat > system/etc/default/adbd <<EOF
# Written by mk-ubuntu-img.sh: no adbd host key verification, for debugging.
ADBD_SECURE=0
EOF

for t in "$HALIUM" "$DEVICE"; do
	echo "unpacking $t"
	xzcat "$t" | tar --numeric-owner -xf - --exclude='partitions*'
done
if [ -n "$EXTRA_DEBS" ]; then
	# shellcheck disable=SC2086
	python3 "$HERE/tools/install-debs.py" system $EXTRA_DEBS
fi
# UBports CI names it system.img in some builds
[ -e system/var/lib/lxc/android/system.img ] && \
	mv system/var/lib/lxc/android/system.img system/var/lib/lxc/android/android-rootfs.img

mkdir -p system/etc/system-image/config.d
cat > system/etc/system-image/channel.ini <<EOF
[service]
base: system-image.ubports.com
http_port: 80
https_port: 443
channel: ${deviceinfo_ubuntu_touch_release:-24.04-2.x}/arm64/android9plus/daily
device: $deviceinfo_codename
EOF
ln -sf ../client.ini system/etc/system-image/config.d/00_default.ini
ln -sf ../channel.ini system/etc/system-image/config.d/01_channel.ini

if [ -n "$DEBUG_OVERLAY" ]; then
	echo "debug overlay: $DEBUG_OVERLAY"
	(cd "$DEBUG_OVERLAY" && find . -mindepth 1 ! -name .mk-hook.sh) | while read -r f; do
		if [ -d "$DEBUG_OVERLAY/$f" ] && [ ! -L "$DEBUG_OVERLAY/$f" ]; then
			mkdir -p "system/$f"
		else
			cp -a "$DEBUG_OVERLAY/$f" "system/$f"
		fi
		chown -h 0:0 "system/$f"
	done
	[ -f "$DEBUG_OVERLAY/.mk-hook.sh" ] && . "$DEBUG_OVERLAY/.mk-hook.sh"
fi

rm -f "$OUT"
mke2fs -q -t ext4 -O '^metadata_csum,^orphan_file' -b "${deviceinfo_rootfs_image_sector_size:-4096}" \
	-L ubuntu -d system "$OUT" "$SIZE"
ls -la "$OUT"
