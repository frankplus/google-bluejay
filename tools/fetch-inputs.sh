#!/bin/sh
# Download the pinned build inputs into inputs/ and check their SHA-256.
#
# usage: tools/fetch-inputs.sh [rootfs] [halium] [factory] [keyring]
#        (no arguments: all of them)
#
#   rootfs   Ubuntu Touch 24.04-2.x rootfs (ci.ubports.com, ~930 MiB)
#   halium   Halium 16 generic arm64 tarball with android-rootfs.img (~140 MiB)
#   factory  Google factory image CP2A.260705.006 (~3.5 GiB). Needed for
#            libcamera_metadata.so (tools/extract-stock-blobs.sh) and as the
#            restore path to stock Android.
#   keyring  repo.ubports.com signing key, for packages/radio16/build.sh
#
# Files that exist with the right hash are not downloaded again. Jenkins
# builds expire eventually: if a pinned build is gone, pick a newer one, test
# it, and update its URL and hash here and in PINNED-INPUTS.md.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
OUT=${INPUTS:-$HERE/inputs}
mkdir -p "$OUT"

CI=https://ci.ubports.com/job
ROOTFS_URL="$CI/ubuntu-touch-rootfs/job/ubports%252F24.04-2.x/172/artifact/ubuntu-touch-android9plus-rootfs-arm64.tar.gz"
ROOTFS_SHA=fd8792d5f4cc03c0a4e449f4dcdabb4fcbdcb7b7a5d30f36dae2fe640b40c97a
HALIUM_URL="$CI/UBportsCommunityPortsJenkinsCI/job/ubports%252Fporting%252Fcommunity-ports%252Fjenkins-ci%252Fgeneric_arm64/job/halium-16.0/144/artifact/halium_halium_arm64.tar.xz"
HALIUM_SHA=d2d93e08948b7d795211b838bb99df2f7b6ff5649f28662a8c98ca7ad95f4c36
FACTORY_URL=https://dl.google.com/dl/android/aosp/bluejay-cp2a.260705.006-factory-03992adc.zip
FACTORY_SHA=03992adc723742de3fa12c6a40fb19ecbcd7f388a9eaacf93e27af466a79cb33
KEYRING_URL=http://repo.ubports.com/keyring.gpg
KEYRING_SHA=b9834f239d7eef9c919292b454f4ecb5098b969704cdc6ea91d5ccc652bce0ca

fetch() { # name url sha256
	f="$OUT/$1"
	if [ -f "$f" ] && echo "$3  $f" | sha256sum -c --status; then
		echo "ok: $1"; return
	fi
	echo "downloading $1"
	curl -fL --retry 3 -C - -o "$f.part" "$2"
	echo "$3  $f.part" | sha256sum -c --status || { echo "SHA-256 mismatch: $1" >&2; exit 1; }
	mv "$f.part" "$f"
}

[ $# -eq 0 ] && set -- rootfs halium factory keyring
for i in "$@"; do
	case $i in
	rootfs)  fetch ubuntu-touch-android9plus-rootfs-arm64.tar.gz "$ROOTFS_URL" $ROOTFS_SHA ;;
	halium)  fetch halium_halium_arm64.tar.xz "$HALIUM_URL" $HALIUM_SHA ;;
	factory) fetch bluejay-cp2a.260705.006-factory-03992adc.zip "$FACTORY_URL" $FACTORY_SHA ;;
	keyring) fetch ubports-keyring.gpg "$KEYRING_URL" $KEYRING_SHA ;;
	*) echo "unknown input: $i" >&2; exit 1 ;;
	esac
done
