# Pinned inputs

Everything a build pulls from outside this repository. `tools/fetch-inputs.sh`
downloads the files and checks their hashes; `build.sh` and
`packages/radio16/build.sh` check out the pinned commits.

| Input | Version | Pin |
|---|---|---|
| Stock firmware (on the phone; restore path) | Android 17 CP2A.260705.006, `bluejay-cp2a.260705.006-factory-03992adc.zip` (dl.google.com) | SHA-256 `03992adc723742de3fa12c6a40fb19ecbcd7f388a9eaacf93e27af466a79cb33` |
| Kernel | `gitlab.com/ubports/porting/community-ports/android12/generic/kernel-android-common`, branch `android14-6.1-halium` (6.1.145) | `7e594be704ec938b1be2db4f49cd95f72a0b6878` |
| Clang | prebuilts/clang `main-kernel-build-2023` | `r487747c` (deviceinfo) |
| Build tools | `gitlab.com/ubports/porting/community-ports/halium-generic-adaptation-build-tools`, branch `personal/notkit/build-kleaf-modules` | `93560e3865171f1c8c3b6e97d54103cd123bd707` |
| Halium initrd | `halium/initramfs-tools-halium` release `dynparts` (`initrd.img-touch-arm64`) | fetched by the build tools |
| Halium 16 image | ci.ubports.com `generic_arm64` job `halium-16.0`, build 144, `halium_halium_arm64.tar.xz` | SHA-256 `d2d93e08948b7d795211b838bb99df2f7b6ff5649f28662a8c98ca7ad95f4c36` |
| Rootfs | ci.ubports.com `ubuntu-touch-rootfs` `ubports/24.04-2.x`, build 172, `ubuntu-touch-android9plus-rootfs-arm64.tar.gz` | SHA-256 `fd8792d5f4cc03c0a4e449f4dcdabb4fcbdcb7b7a5d30f36dae2fe640b40c97a` |
| libgbinder-radio | `github.com/mer-hybris/libgbinder-radio`, branch `radio_1_6` | `71bfadff94` |
| ofono-binder-plugin | `github.com/mer-hybris/ofono-binder-plugin`, branch `radio_1_6` | `1f3d296bc6` |
| UBports packaging | `gitlab.com/ubports/development/core/packaging/{libgbinder-radio,ofono-binder-plugin}`, branch `ubports/latest` | `cd636f2871b5`, `3d2afb0b64ad` |
| UBports archive key | `http://repo.ubports.com/keyring.gpg` | SHA-256 `b9834f239d7eef9c919292b454f4ecb5098b969704cdc6ea91d5ccc652bce0ca` |
| Fingerprint MR builds | repo.ubports.com pool: biometryd MR 54 `0.4.0+0~20260926150018.3`, lomiri MR 338 `0.5.0+0~20260925130945.3`, lomiri-settings-components MR 48 `1.2.0+0~20260604155504.25` | SHA-256 per .deb in `tools/local-patches-payload.sh` |

Not pinned: the build dependencies the radio packages install from the live
`repo.ubports.com` 24.04-2.x archive, and the clang/mkbootimg/avb downloads of
the build tools (pinned by their own scripts).

Generated, not stored here (`tools/extract-stock-blobs.sh`):

| File | Source | SHA-256 |
|---|---|---|
| `halium-overlay/system/lib64/libcamera_metadata.so` | factory `system.img`, `/system/lib64/` | `151401cead505ffaeaec5160dc7051f73667f13906ffd73dd705712c139085fe` |
| `halium-overlay/system/etc/linker.config.pb` (also committed) | Halium 16 `android-rootfs.img` + `provideLibs: libcamera_metadata.so` | `0390b382e1dd522b1552879171334b8791986c54ebbf4068ab8af63db9dfef38` |

The ci.ubports.com Jenkins builds expire eventually. If one is gone, pick a
newer build, test it, and update the URL and hash in `tools/fetch-inputs.sh`
and here.
