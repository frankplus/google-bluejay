#!/bin/bash
# Build the payload of /usr/libexec/local-patches: files from UBports merge
# request builds that the port mounts over the stock rootfs at boot, for the
# under-display fingerprint reader. Same set as the volla-ansuz port, without
# repowerd (the bluejay fingerprint HAL drives the local HBM itself).
#
#   biometryd MR 54                  AIDL fingerprint HAL over libgbinder
#   lomiri MR 338                    unlock with the UDFPS on the greeter
#   lomiri-settings-components MR 48 UDFPS enrollment in System Settings
#
# usage: tools/local-patches-payload.sh <downloads-dir> <system-dir>
# The files land in <system-dir>/usr/lib/local-patches/. The manifests next to
# them (overlay/system/usr/lib/local-patches/*.manifest) list the rootfs files
# they were made against; update both together.
set -e
DL=$1; SYS=$2
[ -n "$DL" ] && [ -n "$SYS" ] || { echo "usage: $0 <downloads-dir> <system-dir>" >&2; exit 1; }
POOL=https://repo.ubports.com/pool/main
BIO=0.4.0+0~20260926150018.3+ubports24.04.2~1.gbpb6cff1
LOM=0.5.0+0~20260925130945.3+ubports24.04.2~1.gbpeddaec
SET=1.2.0+0~20260604155504.25+ubports24.04.2~1.gbp5a969d

mkdir -p "$DL"
fetch() { # <pool path> <sha256>
	f="$DL/$(basename "$1")"
	[ -f "$f" ] || curl -fL --retry 3 -o "$f.part" "$POOL/$1" && { [ -f "$f" ] || mv "$f.part" "$f"; }
	echo "$2  $f" | sha256sum -c --quiet
	echo "$f"
}
libbio=$(fetch b/biometryd/libbiometry2_${BIO}_arm64.deb 9c0eff68e4c86344ced2ae734d9eb89231c65650ab7ff8b2fdb10b2430327bff)
biobin=$(fetch b/biometryd/biometryd-bin_${BIO}_arm64.deb fec614346248df16fa9236d51a4d9c936217ae6138cec280879542f7e90e7c24)
lomiri=$(fetch l/lomiri/lomiri_${LOM}_arm64.deb b9447e70d06121fd201c5dea61f6e7849b2d94689c3c703ccbefac5d1da9eb13)
lcommon=$(fetch l/lomiri/lomiri-common_${LOM}_all.deb 9b70754fc5e0c7a9285f2230a5104cd69116be63446887a8abbfdf76551156c4)
lpriv=$(fetch l/lomiri/lomiri-private_${LOM}_arm64.deb 1f2dc03aecc483b166482d5df9af1167400bfca2025270ee262cdb1c064fd021)
setfp=$(fetch l/lomiri-settings-components/qml-module-lomiri-settings-fingerprint_${SET}_arm64.deb 032933170e33ba05e6fa33531631b3c75e8d3bb7b0eabe1891cdca1cb6a30d91)

L="$SYS/usr/lib/local-patches"
rm -rf "$L/settings-fingerprint" "$L/lomiri-qml" "$L/lomiri" "$L/biometryd"
mkdir -p "$L/settings-fingerprint" "$L/lomiri-qml" "$L/lomiri" "$L/biometryd"
FPQ=./usr/lib/aarch64-linux-gnu/qt5/qml/Lomiri/Settings/Fingerprint
dpkg --fsys-tarfile "$setfp" | tar -C "$L/settings-fingerprint" --strip-components=9 -xf - \
	$FPQ/libLomiriSettingsFingerprintQml.so $FPQ/Setup.qml $FPQ/qmldir $FPQ/UDFPSComponent.qml
dpkg --fsys-tarfile "$lpriv" | tar -C "$L/lomiri-qml" --strip-components=6 -xf - \
	./usr/lib/aarch64-linux-gnu/lomiri/qml/Powerd/libPowerd-qml.so \
	./usr/lib/aarch64-linux-gnu/lomiri/qml/Utils/libUtils-qml.so
dpkg --fsys-tarfile "$lcommon" | tar -C "$L/lomiri" --strip-components=4 -xf - \
	./usr/share/lomiri/Components/UDFPSDimmer.qml
dpkg --fsys-tarfile "$lomiri" | tar -C "$L/lomiri" --strip-components=4 -xf - \
	./usr/share/lomiri/Greeter/CoverPage.qml ./usr/share/lomiri/Greeter/Greeter.qml \
	./usr/share/lomiri/Greeter/GreeterView.qml ./usr/share/lomiri/Greeter/graphics/fingerprint.svg \
	./usr/share/lomiri/Greeter/UDFPSensorIcon.qml ./usr/share/lomiri/Shell.qml
dpkg --fsys-tarfile "$libbio" | tar -C "$L/biometryd" --strip-components=4 -xf - \
	./usr/lib/aarch64-linux-gnu/libbiometry.so.2.0.0
dpkg --fsys-tarfile "$biobin" | tar -C "$L/biometryd" --strip-components=3 -xf - \
	./usr/bin/biometryd
find "$L" -type f | sort
