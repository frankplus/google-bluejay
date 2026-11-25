#!/bin/bash
# Build a RAM-only test boot.img (for `fastboot boot`) from our kernel and a test init.
# usage: test/mk-test-boot.sh <phase-dir> <out.img> [extra cmdline]
set -e
HERE="$(cd "$(dirname "$0")/.." && pwd)"
PROJ="$(cd "$HERE/.." && pwd)"
PHASE="$1"; OUTIMG="$2"; CMDLINE="${3:-}"
KOBJ="$HERE/workdir/downloads/KERNEL_OBJ"
TOOLS="$PROJ/research/tools"
BUSYBOX="${BUSYBOX:-$PROJ/research/experiments/uart-test-ramdisk/root/bin/busybox}"
KMOD="${KMOD:-$PROJ/research/references/volla-ansuz/ramdisk-overlay/bin/kmod}"

W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
mkdir -p "$W/root/bb"
install -m 0755 "$PHASE/init" "$W/root/init"
install -m 0755 "$BUSYBOX" "$W/root/bb/busybox"
install -m 0755 "$KMOD" "$W/root/bb/kmod"
install -m 0755 "$HERE/test/tools/rebootbl" "$W/root/bb/rebootbl"
[ -f "$PHASE/skip" ] && install -m 0644 "$PHASE/skip" "$W/root/phase1.skip"
[ -d "$PHASE/extra" ] && cp -a "$PHASE/extra/." "$W/root/"
(cd "$W/root" && find . | sort | cpio -o -H newc -R 0:0 --quiet) | lz4 -l -9 -q > "$W/ramdisk.lz4"

python3 "$TOOLS/mkbootimg.py" --header_version 4 \
	--kernel "$KOBJ/arch/arm64/boot/Image.lz4" --ramdisk "$W/ramdisk.lz4" \
	--cmdline "$CMDLINE" --os_version 17.0.0 --os_patch_level 2026-07 -o "$OUTIMG"
python3 "$TOOLS/avbtool.py" add_hash_footer --image "$OUTIMG" --partition_name boot \
	--partition_size 67108864 --algorithm SHA256_RSA4096 --key "$TOOLS/testkey_rsa4096.pem" \
	--rollback_index 1783209600
ls -la "$OUTIMG"
