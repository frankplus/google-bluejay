# radio@1.6 for ofono (bluejay)

The Exynos `rild` on bluejay delivers `sendSms` and `setRadioPower` results only
through `IRadioResponse@1.6` and has no fallback to older versions. Stock
ofono-binder-plugin stops at 1.5, so outgoing SMS hang in `pending`. These
packages add radio@1.6; `/etc/ofono/binder.d/bluejay.conf` then uses
`radioInterface = 1.6`.

Install on the device, replacing the UBports packages:

    libgbinder-radio1_1.6.7+radio16-0ubports1~bluejay1_arm64.deb
    libofonobinderpluginext_1.1.42+radio16-0ubports1~bluejay2_arm64.deb
    ofono-binder-plugin_1.1.42+radio16-0ubports1~bluejay2_arm64.deb

Tested 2026-11-26 on Iliad: SMS send and receive, voice calls, and LTE data
(24 Mbit/s).

`patches/0010` fixes a bug in the upstream radio_1_6 branch and should go
upstream: `setupDataCall_1_6` wrote `OptionalSliceInfo` and
`OptionalTrafficDescriptor` as inline bytes instead of buffer objects. rild's
HIDL stub dropped the call, so data never connected.

Drop these packages once the UBports archive ships radio@1.6 support.
