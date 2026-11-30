# Ubuntu Touch on the Google Pixel 6a (bluejay)

A Halium 16 adaptation of Ubuntu Touch 24.04-2.x for the Pixel 6a (gs101 /
Tensor G1). The phone keeps its stock Android 17 firmware. Only the kernel and
initramfs (`boot`) and the system partition (`system`, inside `super`) are
replaced.

The repository follows the layout of the UBports community ports
(`deviceinfo`, `build.sh` over halium-generic-adaptation-build-tools,
`overlay/`, `ramdisk-overlay/`). That keeps it ready to move upstream, and it
keeps the Halium layer reusable for OpenHarmony (see
[Reuse for OpenHarmony](#reuse-for-openharmony)).

## Status

Works:

- Boot from flash, Lomiri, touch, display brightness and auto-brightness
- WiFi; Bluetooth with A2DP audio (SBC)
- Audio: speaker, earpiece, microphone
- Cameras front and back: photo, video recording (H.264 4K + AAC), video
  playback through the hardware decoders
- Modem: SIM, LTE data, voice calls both ways, SMS send and receive
  (needs the radio@1.6 packages from `packages/radio16`)
- Sensors (accelerometer, light, proximity), vibration, battery and charging

Not working or not tested yet:

- Fingerprint: biometryd reaches the Goodix HAL and the shell shows the
  sensor (MR builds mounted by `local-patches`); enrollment not tested yet
- Suspend: no longer blocked by the health HAL; not yet measured unplugged
- MMS (the APN database gives one combined APN; not tested), VoLTE, eSIM
- GPS fix (the HAL connects; not tested outdoors)
- aptX (investigated, not shipped)
- Permission services (trust-stored for camera and PulseAudio) break when
  their peer service restarts; restart them by hand

The full bring-up log, with root causes, is in
[docs/porting-notes.md](docs/porting-notes.md).

## How it boots

| Partition | Content |
|---|---|
| bootloader, modem, `vendor_boot`, `dtbo`, `vendor`, `vendor_dlkm`, vbmeta | **stock** Android 17 CP2A.260705.006, never written |
| `boot_b` | Halium GKI kernel 6.1.145 (`android14-6.1-halium` + `kernel-patches/`) and the Halium `dynparts` initramfs with `ramdisk-overlay/` |
| `system_b` (in `super`) | `ubuntu.img`: the Ubuntu Touch rootfs, the Halium 16 Android system (`android-rootfs.img`) and `overlay/` |
| `userdata` | ext4, formatted by the initramfs on first boot |

The kernel loads the 203 stock first-stage modules from `vendor_boot`, and the
Android 17 vendor partition loads the rest. All 318 stock modules match the
kernel's KMI (`tools/kmi-check.py` against `kmi/stock-module-versions.tsv`). The Halium 16 Android system runs in an
LXC container next to the stock vendor services. Ubuntu Touch reaches the HALs
through libhybris and binder. `boot` is a chained AVB partition, so the
unlocked bootloader starts the test-key-signed image in orange state with the
stock vbmeta.

Only slot `b` has been tested.

## Repository layout

| Path | What |
|---|---|
| `deviceinfo` | Device, kernel and boot image parameters for the build tools |
| `build.sh` | Kernel, `boot.img` and the device tarball, at pinned commits |
| `kernel-patches/` | Kernel patches applied before the build (rfkill `hal_owned`, vhci `no_suspend_notifier`, `pm_no_vt_switch`) |
| `kmi/` | What the stock modules import and export, for the KMI check without the factory image |
| `ramdisk-overlay/` | Additions to the Halium initramfs (slot detection, module loading) |
| `overlay/system/` | Files for the rootfs: systemd units and drop-ins, ofono, PulseAudio, repowerd, usb-moded, lxc-android-config hooks |
| `overlay/system/usr/share/halium-overlay/` | Files bind-mounted into the Android container (vendor init rc, linker config, `libcamera_metadata.so`) |
| `packages/radio16/` | Build of libgbinder-radio and ofono-binder-plugin with HIDL radio@1.6 |
| `tools/` | Input fetching, stock blob extraction, fingerprint patch payload, image builder, KMI check, LP metadata dump |
| `test/` | RAM-only test boot images and the debug rootfs overlay (ssh over USB) |
| `docs/` | Porting notes, research, and reference data from the stock firmware |
| `PINNED-INPUTS.md` | Every external input with its version and hash |

## Build

Host: Linux x86_64 with about 40 GB free, and `git curl unzip xz-utils
e2fsprogs fakeroot python3 fastboot`. The radio packages build in an arm64
`ubuntu:24.04` container, so they also need Docker with qemu-user binfmt
(`docker run --rm --platform linux/arm64 ubuntu:24.04 true` must work).

```sh
# 1. Inputs: rootfs, Halium 16 image, factory image, UBports key (about 4.5 GiB)
tools/fetch-inputs.sh

# 2. libcamera_metadata.so from the factory image (not redistributed here)
tools/extract-stock-blobs.sh

# 3. Kernel, boot.img and device tarball
./build.sh
#    -> workdir/tmp/partitions/boot.img, out/device_bluejay.tar.xz

# 4. radio@1.6 packages
packages/radio16/build.sh "$PWD/workdir/radio16"

# 5. The system image
EXTRA_DEBS="$(ls workdir/radio16/libgbinder-radio1_*.deb \
                 workdir/radio16/libofonobinderpluginext_*.deb \
                 workdir/radio16/ofono-binder-plugin_*.deb)" \
tools/mk-ubuntu-img.sh inputs/ubuntu-touch-android9plus-rootfs-arm64.tar.gz \
    inputs/halium_halium_arm64.tar.xz out/device_bluejay.tar.xz out/ubuntu.img
```

For a debug image that starts sshd with root login over USB networking, add
the debug overlay and your own public key to step 5:

```sh
DEBUG_SSH_PUBKEY=~/.ssh/id_ed25519.pub EXTRA_DEBS=... \
tools/mk-ubuntu-img.sh ... out/ubuntu.img test/rootfs-debug
# then: ssh root@10.15.19.82
```

## Install

> This wipes Android and its data. Going back means flashing the factory
> image. Never relock the bootloader with these images installed.

Requirements: an unlocked bootloader, and stock **CP2A.260705.006** on the
active slot `b` (flash the factory image from step 1 first if needed). The
stock modules on `vendor_boot`/`vendor_dlkm` must match that build.

The partition edits need userspace fastboot (fastbootd), which lives in the
stock `boot` image, so do them before flashing `boot_b`:

```sh
fastboot reboot fastboot
fastboot delete-logical-partition product_b
fastboot delete-logical-partition system_ext_b
fastboot delete-logical-partition system_b-cow       # if present
fastboot delete-logical-partition system_ext_b-cow   # if present
fastboot delete-logical-partition product_b-cow      # if present
fastboot resize-logical-partition system_b 4718592000
fastboot flash system_b out/ubuntu.img
fastboot erase userdata
fastboot erase metadata
fastboot reboot bootloader

# Try it from RAM first
fastboot boot workdir/tmp/partitions/boot.img

# Then make it permanent
fastboot flash boot_b workdir/tmp/partitions/boot.img
fastboot reboot
```

The first boot formats `userdata`, so it takes longer than later boots.

Later kernels can be tried with `fastboot boot` without touching `boot_b`. To
flash `system_b` again, put the stock `boot.img` from the factory image back
on `boot_b` first so fastbootd is available, or update the rootfs in place
over ssh (`mount -o remount,rw /`).

To restore Android, run the factory image's `flash-all.sh`.

## Reuse for OpenHarmony

The Halium part of this port is meant to be the base for OpenHarmony on the
Pixel 6a, the way Oniro's `hybris_generic` target runs on the Volla phones
([device_board_oniro](https://github.com/eclipse-oniro4openharmony/device_board_oniro)):
a Halium boot image chain-loads OHOS `init`, and an `androidd` process runs the
Android HAL services so the OHOS graphics and HAL stack reaches the hardware
through libhybris. That target takes a UBports port repo plus a kernel and
patches each of them, and pulls the Halium Android system from UBports CI.

Shared with an OpenHarmony build:

- The kernel at the pinned commit with `kernel-patches/`, the `deviceinfo`
  boot image parameters, and the use of the stock first-stage modules
- The Halium initramfs changes in `ramdisk-overlay/` (slot from bootconfig,
  dynamic partitions on slot `b`)
- `overlay/system/usr/share/halium-overlay/`: what the Android 17 vendor needs
  from a Halium 16 system (rfkill-dependent module loading, camera linker
  config and `libcamera_metadata.so`, vndservicemanager)
- The HAL findings in `docs/porting-notes.md`: the Bluetooth HAL rfkill
  ownership, the Exynos rild's radio@1.6-only responses, audio policy, camera

Specific to Ubuntu Touch: the rest of `overlay/system/` (systemd units,
ofono, PulseAudio, repowerd, usb-moded) and `packages/radio16`.

## Upstreaming

- `packages/radio16/patches/0010`: fix for the mer-hybris
  `ofono-binder-plugin` `radio_1_6` branch (setupDataCall_1_6 safe_unions);
  ask for that branch to be merged so UBports can ship radio@1.6.
- media-hub restart with PulseAudio
  (`overlay/system/usr/lib/systemd/user/media-hub.service.d/`): UBports media-hub.
- bluebinder closing a reconnected HAL without init (worked around by
  `bluejay-bluebinder-watch`): mer-hybris bluebinder.
- trust-store reconnect after a peer restart: UBports trust-store.
- `bpf.progs_loaded` never set because Halium skips bpfloader, which stalls
  the A17 health HAL and blocks suspend
  (`halium-overlay/vendor/etc/init/halium-bpf-progs-loaded.rc`): Halium
  (android_system_core init.rc) or lxc-android-config.
- `wipe-aa-cache-on-channel-switch.py` exiting 1 on images without a
  system-image build number, which fails apparmor.service:
  lxc-android-config.
- `touch-syslog` without `missingok`: lxc-android-config.
- Fingerprint: biometryd MR 54, lomiri MR 338, lomiri-settings-components
  MR 48 (all open); drop `local-patches` once they ship.
- The port itself: UBports community ports
  (`community-ports/android16/google-pixel-6a/google-bluejay`) once it builds
  in their CI.

## License

Apache-2.0 (see `LICENSE`). Parts of `overlay/` and `ramdisk-overlay/` come
from the UBports `google-zumapro` port, and `local-patches` with its
manifests from the `volla-ansuz` port, under the same license. The kernel
patch is GPL-2.0, like the kernel.
