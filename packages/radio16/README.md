# radio@1.6 for ofono (bluejay)

The Exynos `rild` on bluejay delivers `sendSms` and `setRadioPower` results only
through `IRadioResponse@1.6` and has no fallback to older versions. Stock
ofono-binder-plugin stops at 1.5, so outgoing SMS hang in `pending`. These
packages add radio@1.6; `/etc/ofono/binder.d/bluejay.conf` then uses
`radioInterface = 1.6`.

Build them in an arm64 container (docker with qemu-user binfmt):

    packages/radio16/build.sh work/radio16

This produces, replacing the UBports packages:

    libgbinder-radio1_1.6.7+radio16-0ubports1~bluejay1_arm64.deb
    libofonobinderpluginext_1.1.42+radio16-0ubports1~bluejay2_arm64.deb
    ofono-binder-plugin_1.1.42+radio16-0ubports1~bluejay2_arm64.deb

`tools/mk-ubuntu-img.sh` installs them into the image when they are listed in
`EXTRA_DEBS`. On a running phone, `dpkg -i` them after `mount -o remount,rw /`
(stop ofono first) and remount read-only afterwards.

Sources are pinned (mer-hybris and UBports packaging commits in `build.sh`);
build dependencies come from the live repo.ubports.com 24.04-2.x archive.

Tested 2026-11-26 on an Italian carrier: SMS send and receive, voice calls, and LTE data
(24 Mbit/s).

`patches/0010` fixes a bug in the upstream radio_1_6 branch and should go
upstream: `setupDataCall_1_6` wrote `OptionalSliceInfo` and
`OptionalTrafficDescriptor` as inline bytes instead of buffer objects. rild's
HIDL stub dropped the call, so data never connected.

Drop these packages once the UBports archive ships radio@1.6 support.
