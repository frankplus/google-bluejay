#!/bin/bash
# Build the bluejay (Pixel 6a) Halium 16 adaptation.
# usage: ./build.sh [build-tools args...]   e.g. ./build.sh -k   (kernel + boot.img only)
set -xe
BUILD_TOOLS_REPO="${BUILD_TOOLS_REPO:-https://gitlab.com/ubports/porting/community-ports/halium-generic-adaptation-build-tools.git}"
BUILD_TOOLS_BRANCH="${BUILD_TOOLS_BRANCH:-personal/notkit/build-kleaf-modules}"
[ -d build ] || git clone -b "$BUILD_TOOLS_BRANCH" "$BUILD_TOOLS_REPO" build

# Kernel patches carried by this port (kernel-patches/*.patch). The build tools
# reuse an existing clone (clone_if_not_existing), so clone it the same way
# here and apply each patch once.
. ./deviceinfo
KDIR="workdir/downloads/$(basename "${deviceinfo_kernel_source%.git}")"
if [ ! -d "$KDIR" ]; then
	mkdir -p workdir/downloads
	git clone "$deviceinfo_kernel_source" -b "$deviceinfo_kernel_source_branch" "$KDIR" --depth 1 --recursive
fi
for p in kernel-patches/*.patch; do
	[ -e "$p" ] || continue
	if git -C "$KDIR" apply -R --check "$PWD/$p" 2>/dev/null; then
		echo "kernel patch already applied: $p"
	else
		git -C "$KDIR" apply "$PWD/$p"
	fi
done

./build/build.sh "$@"
