#!/bin/bash
# Re-pack a built boot.img with extra kernel command line options (test builds only).
# usage: test/repack-cmdline.sh <in boot.img> <out.img> "<extra cmdline>"
set -e
PROJ="$(cd "$(dirname "$0")/../.." && pwd)"; T="$PROJ/research/tools"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
python3 "$T/unpack_bootimg.py" --boot_img "$1" --out "$W" > "$W/info"
base=$(sed -n 's/^command line args: //p' "$W/info")
python3 "$T/mkbootimg.py" --header_version 4 --kernel "$W/kernel" --ramdisk "$W/ramdisk" \
	--cmdline "$base $3" --os_version 17.0.0 --os_patch_level 2026-07 -o "$2"
python3 "$T/avbtool.py" add_hash_footer --image "$2" --partition_name boot --partition_size 67108864 \
	--algorithm SHA256_RSA4096 --key "$T/testkey_rsa4096.pem" --rollback_index 1783209600
echo "cmdline: $base $3"
