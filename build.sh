#!/bin/bash
# Build the bluejay (Pixel 6a) Halium 16 adaptation: kernel, boot.img and the
# device tarball (out/device_bluejay.tar.xz) with overlay/ for the rootfs.
#
# usage: ./build.sh [build-tools args...]   e.g. ./build.sh -k   (kernel + boot.img only)
#
# Outputs: workdir/tmp/partitions/boot.img, out/device_bluejay.tar.xz
# Run tools/fetch-inputs.sh halium factory && tools/extract-stock-blobs.sh
# first: the device tarball needs the A17 libcamera_metadata.so.
set -xe
HERE=$(cd "$(dirname "$0")" && pwd)
cd "$HERE"

BUILD_TOOLS_REPO="${BUILD_TOOLS_REPO:-https://gitlab.com/ubports/porting/community-ports/halium-generic-adaptation-build-tools.git}"
BUILD_TOOLS_BRANCH="${BUILD_TOOLS_BRANCH:-personal/notkit/build-kleaf-modules}"
BUILD_TOOLS_REV="${BUILD_TOOLS_REV:-93560e3865171f1c8c3b6e97d54103cd123bd707}"
KERNEL_REV="${KERNEL_REV:-7e594be704ec938b1be2db4f49cd95f72a0b6878}"

if [ ! -d build ]; then
	git clone -b "$BUILD_TOOLS_BRANCH" "$BUILD_TOOLS_REPO" build
	git -C build checkout -q "$BUILD_TOOLS_REV"
fi
[ "$(git -C build rev-parse HEAD)" = "$BUILD_TOOLS_REV" ] || echo "WARNING: build/ is not at $BUILD_TOOLS_REV"

CAM=overlay/system/usr/share/halium-overlay/system/lib64/libcamera_metadata.so
if [ ! -f "$CAM" ] && [ -z "$ALLOW_MISSING_BLOBS" ]; then
	set +x
	echo "missing $CAM: run tools/fetch-inputs.sh halium factory && tools/extract-stock-blobs.sh"
	echo "(or set ALLOW_MISSING_BLOBS=1 to build without it; the camera will not work)"
	exit 1
fi

# The kernel source at a pinned commit, plus the patches this port carries
# (kernel-patches/*.patch). The build tools reuse an existing clone
# (clone_if_not_existing), so prepare it here and apply each patch once.
. ./deviceinfo
KDIR="workdir/downloads/$(basename "${deviceinfo_kernel_source%.git}")"
if [ ! -d "$KDIR" ]; then
	mkdir -p "$KDIR"
	git -C "$KDIR" init -q
	git -C "$KDIR" remote add origin "$deviceinfo_kernel_source"
	git -C "$KDIR" fetch --depth 1 origin "$KERNEL_REV"
	git -C "$KDIR" checkout -q FETCH_HEAD
	git -C "$KDIR" submodule update --init --recursive --depth 1
fi
[ "$(git -C "$KDIR" rev-parse HEAD)" = "$KERNEL_REV" ] || echo "WARNING: $KDIR is not at $KERNEL_REV"
for p in kernel-patches/*.patch; do
	[ -e "$p" ] || continue
	if git -C "$KDIR" apply -R --check "$HERE/$p" 2>/dev/null; then
		echo "kernel patch already applied: $p"
	else
		git -C "$KDIR" apply "$HERE/$p"
	fi
done

# Files from UBports merge request builds that /usr/libexec/local-patches
# mounts at boot (under-display fingerprint). The build tools copy
# <release>-overlay/system/ into the device tarball after overlay/.
REL_OVERLAY="${deviceinfo_ubuntu_touch_release:-24.04-2.x}-overlay"
rm -rf "$REL_OVERLAY"
tools/local-patches-payload.sh workdir/downloads/local-patches "$REL_OVERLAY/system"

./build/build.sh "$@"
