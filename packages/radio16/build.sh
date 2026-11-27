#!/bin/sh
# Build libgbinder-radio + ofono-binder-plugin with HIDL radio@1.6 for bluejay.
#
# Sources: mer-hybris radio_1_6 branches (JB#63650) + UBports packaging
# (ubports/latest), with these changes:
#   - ofono-binder-plugin: drop d/patches/0008 (IRadioConfig 1.0 watch; it
#     conflicts with the branch's RadioConfig 1.3 change and bluejay has
#     radio.config 1.1), add patches/0010 (setupDataCall_1_6 safe_unions).
#   - local versions 1.6.7+radio16-0ubports1~bluejay1 and
#     1.1.42+radio16-0ubports1~bluejay2.
#
# usage: build.sh <workdir>   (needs git, curl, docker and qemu-user binfmt for arm64)
# Output: <workdir>/*.deb, for EXTRA_DEBS in tools/mk-ubuntu-img.sh.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
W=${1:?workdir}
mkdir -p "$W"; cd "$W"
[ -d libgbinder-radio ] || git clone -b radio_1_6 https://github.com/mer-hybris/libgbinder-radio.git
[ -d ofono-binder-plugin ] || git clone -b radio_1_6 https://github.com/mer-hybris/ofono-binder-plugin.git
(cd libgbinder-radio && git checkout -q 71bfadff94)
(cd ofono-binder-plugin && git checkout -q 1f3d296bc6)
# UBports packaging (debian/ only), branch ubports/latest at these commits
UB_REV_libgbinder_radio=cd636f2871b5b1356e6c53b67c457e406c4ac2c6
UB_REV_ofono_binder_plugin=3d2afb0b64ad257e055a4be53b659debf3804f85
for r in libgbinder-radio ofono-binder-plugin; do
    [ -d ub-$r ] || git clone -q https://gitlab.com/ubports/development/core/packaging/$r.git ub-$r
    eval rev=\$UB_REV_$(echo $r | tr - _)
    git -C ub-$r checkout -q "$rev"
    rm -rf b-$r; cp -a $r b-$r; rm -rf b-$r/.git b-$r/debian; cp -a ub-$r/debian b-$r/
done
sed -i '/0008-Watch-IRadioConfig/d' b-ofono-binder-plugin/debian/patches/series
cp "$HERE"/patches/0010-*.patch b-ofono-binder-plugin/debian/patches/
echo 0010-setupDataCall_1_6-safe-union-buffers.patch >> b-ofono-binder-plugin/debian/patches/series
cl() { f=$1/debian/changelog; p=$(head -1 $f | cut -d' ' -f1)
  { printf "%s (%s) noble; urgency=medium\n\n  * HIDL radio@1.6 build for bluejay.\n\n -- Francesco Pham <pham.francesco@gmail.com>  %s\n\n" "$p" "$2" "$(date -R)"; cat $f; } > $f.new && mv $f.new $f; }
cl b-libgbinder-radio 1.6.7+radio16-0ubports1~bluejay1
cl b-ofono-binder-plugin 1.1.42+radio16-0ubports1~bluejay2
cat > inner.sh <<'IN'
#!/bin/sh
set -e
export DEBIAN_FRONTEND=noninteractive
cp /src/ubports.gpg /etc/apt/trusted.gpg.d/
echo "deb http://repo.ubports.com/ 24.04-2.x main" > /etc/apt/sources.list.d/ubports.list
apt-get update -qq
apt-get install -y -qq build-essential devscripts equivs pkg-config quilt >/dev/null
cd /src/b-libgbinder-radio
mk-build-deps -i -r -t "apt-get -y -qq --no-install-recommends" debian/control >/dev/null
dpkg-buildpackage -us -uc -b > /src/libgbinder-radio.build.log 2>&1
cd /src && apt-get install -y -qq ./libgbinder-radio1_*.deb ./libgbinder-radio1-dev_*.deb >/dev/null
cd /src/b-ofono-binder-plugin
mk-build-deps -i -r -t "apt-get -y -qq --no-install-recommends" debian/control >/dev/null
dpkg-buildpackage -us -uc -b > /src/ofono-binder-plugin.build.log 2>&1
ls -la /src/*.deb
IN
chmod +x inner.sh
# repo.ubports.com signing key (same file as /etc/apt/trusted.gpg.d/ubports.gpg on the phone)
[ -f ubports.gpg ] || curl -fsSL -o ubports.gpg http://repo.ubports.com/keyring.gpg
echo "b9834f239d7eef9c919292b454f4ecb5098b969704cdc6ea91d5ccc652bce0ca  ubports.gpg" | sha256sum -c
docker run --rm --platform linux/arm64 -v "$PWD":/src ubuntu:24.04 /src/inner.sh
