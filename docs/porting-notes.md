# Halium 16 on the Pixel 6a (bluejay) — porting plan

Written 2026-11-25 as the working plan of the port, then kept as its progress log (section 8).
Evidence for the statements below is in `halium16-a17-vendor-experiment.md`, in
`reference/a17-cp2a.260705.006/` (reference data from the phone's exact firmware) and in the
reference ports (`google-zumapro`, `volla-ansuz`; links in section 7).

> Paths under `work/` and `research/` refer to the author's workspace and are not part of this
> repository. Paths of port files (`overlay/`, `tools/`, `kernel-patches/`, ...) are relative to
> the repository root. The README has the reproducible build steps.

---

## 1. Decisions

| Layer | Choice | Why |
|---|---|---|
| Firmware | **Stay on stock Android 17, CP2A.260705.006.** Bootloader, modem, `vendor`, `vendor_dlkm`, `vendor_boot`, `dtbo` stay untouched | Already on the phone; no downgrade and no anti-rollback question. The link test against this vendor passed |
| Halium | **Halium 16** (UBports generic image, CI job `halium-16.0`) | Newest Halium that exists; there is no Halium 15. Already used on a Tensor Pixel (see below) |
| Kernel | **GKI 6.1, KMI `android14-11`**, built from UBports `kernel-android-common` branch `android14-6.1-halium` | Same kernel generation as the stock kernel (6.1.157-android14-11). The branch is the stock GKI source plus about 23 Halium patches |
| Kernel modules | **Step 1: the stock prebuilt modules** (203 in `vendor_boot`, 317 in `vendor_dlkm`). **Step 2 (Phase 7): build them from source** | Stock modules match the Android 17 vendor blobs exactly and need no build work. Source builds come later, for maintainability |
| Root filesystem | **Ubuntu Touch 24.04-2.x** as the reference userspace | It is what the build tools produce and what the Pixel 9 port runs. Its libhybris has had the fix Android 16 blobs need since 2026-11-05 |
| Port layout and tooling | Modelled on **`google-zumapro`** (UBports Pixel 9 / 9a port), built with `halium-generic-adaptation-build-tools` branch `personal/notkit/build-kleaf-modules` | Same SoC family, same kernel line, same Halium version, same authors as the Halium kernel branch |

### What changed since the earlier research

The dossier and the chat findings assumed Android 13, kernel 5.10, Halium 13, and "no Tensor Halium port exists".
Three of those are now wrong:

- **A Tensor Halium port exists.** `ubports/porting/community-ports/android16/google-pixel-9/google-zumapro`
  (Pixel 9, 9 Pro, 9 Pro XL, 9a) runs Halium 16 on Ubuntu Touch. It was started in July 2026 by TheKit and is
  maintained with Alfred Neumayer.
- **Its kernel repositories already contain bluejay.** `kernel-google-gs-6.1-devices` has `google/bluejay`,
  `google/gs101` and `google/raviole`. `kernel-google-gs-6.1-google-modules` has every bluejay driver
  (`gpu/borr_mali_kbase`, `wlan/bcm4389`, `touch/fts/ftm5_legacy`, `radio/samsung/s5300`,
  `edgetpu/abrolhos`, the `s6e3fc3_6a` panel). The first-stage module list in that source is identical to the
  stock one except for `fips140.ko`.
- **The "plain make versus Kleaf" build problem is solved** by the `build-kleaf-modules` branch of the build
  tools, which builds Google's external module trees with plain kbuild.

---

## 2. What is verified and what is not

Verified on the host today (nothing was run on the phone):

1. **Vendor binaries link against Halium 16.** All 742 Android 17 vendor ELFs resolve against both the LuneOS and the
   UBports Halium 16 images: no missing libraries, no missing bionic symbols. 94 of 100 vendor executables
   start under the real Android 16 linker in qemu (the other 6 are test-setup artifacts).
2. **Graphics libraries load.** `libGLES_mali.so`, `mapper.pixel.so`, `hwcomposer.gs101.so`,
   `gralloc.default.so`, `vulkan.mali.so` load into the `sphal` namespace.
3. **Two Pixel 9 workarounds are confirmed necessary for bluejay too:**
   - Mali needs `std::__1::__hash_memory`, which the Halium 16 `libc++.so` lacks and the vendor copy has.
   - The Pixel 9 port's patched `vndservicemanager` links cleanly against the Android 17 vendor libraries.
4. **The stock kernel is a plain GKI build.** `boot.img` carries commit `bd23337e42e7`, which is the public
   tag `android14-6.1-2025-12_r9`. The vendor modules were built against a *different* GKI build
   (`ge4470993d947-ab15260412`), so the phone already runs modules whose version string differs from the
   kernel's. Module loading is gated by symbol CRCs, not by the version string.
5. **Stock kernel config** (extracted from the image): no `DEVTMPFS`, `PID_NS`, `USER_NS`, `SYSVIPC`, `VT` and
   no USB RNDIS function. A Halium kernel is required; the stock kernel cannot run the rootfs.

Not verified (needs the phone):

- Whether the Halium kernel accepts the stock modules. The Halium branch is at 6.1.**145**; stock is 6.1.**157**.
- Whether all 203 first-stage modules load without the lockup seen in the earlier bench test.
- Runtime behaviour of Android 16 system services against Android 17 HALs. The Pixel 9 port runs an Android 16
  vendor; an Android 17 vendor under Halium 16 has not been run by anyone, as far as I found.

---

## 3. How the phone will boot

```
bootloader (stock, unlocked)
  ├─ boot_b        ← OUR image: Halium GKI kernel + Halium initramfs      (RAM-only via `fastboot boot` until Phase 3)
  ├─ vendor_boot_b ← stock: DTB, kernel cmdline, bootconfig, 203 first-stage modules
  └─ dtbo_b        ← stock
initramfs  → loads first-stage modules → maps `super` → mounts rootfs from logical partition `system_b`
rootfs (Ubuntu Touch, systemd)
  ├─ mounts stock `vendor_b`, `vendor_dlkm_b`, efs, persist, modem partitions
  ├─ LXC container "android": Halium 16 system image + stock Android 17 vendor  → HALs
  └─ libhybris → Mir/Lomiri, ofono, pulseaudio, …
userdata   → reformatted ext4, unencrypted at first
```

The bootloader concatenates the stock vendor ramdisks and our boot ramdisk, and our `/init` wins. This is how
the earlier UART test image worked, and it is why the stock modules are available without flashing
`vendor_boot`.

Partition budget: `super` is 7.945 GiB with a 7.941 GiB group per slot. A 4500 MiB rootfs in `system_b`, plus
stock `vendor_b` (630 MiB) and `vendor_dlkm_b` (51 MiB), fits once `product_b` (4.0 GiB) and `system_ext_b`
are deleted.

---

## 4. Phases

Each phase has an exit test. Phases 0–2 change nothing on the phone. **Phase 3 is the first destructive step.**

### Phase 0 — Preparation (no change to the phone)

1. Bench: `sudo usermod -aG dialout $USER`. UART output is enough for this plan; interactive access
   will come over USB from Phase 1, so the broken UART input is not a blocker.
2. Capture a reference from stock Android while it is still installed:
   - `adb bugreport` (kernel log, `lshal`, loaded modules, mounts, properties, process list).
   - `fastboot getvar all` (slot state, partition sizes, anti-rollback counters).
   - The full stock boot log over UART is already saved:
     `research/bluejay-fw/a17-cp2a.260705.006/uart-stock-android-boot.log`.
3. Download the full factory zip for CP2A.260705.006 into the project and check its SHA-256. This is the
   restore path (`flash-all.sh`). It is the same build, so restoring involves no downgrade.
4. Create the port repository (`bluejay-port/`, git) with the `google-zumapro` layout. Pin every input:
   kernel commit, Halium image build number and SHA-256, rootfs build.

Exit: bugreport and `getvar all` archived; factory zip verified; port repo exists.

### Phase 1 — Halium kernel with stock modules, RAM-only

Goal: our kernel boots, all first-stage stock modules load, storage and USB work. Nothing is flashed.

1. **Build the kernel.** Source `android14-6.1-halium`, config `gki_defconfig halium.config`,
   clang `r487747c`, `LOCALVERSION=-android14-11`, output `Image.lz4`. Use the build tools so the build is
   reproducible.
2. **Host gate before any boot: KMI check.** Write a script that reads the imported symbols and CRCs of every
   stock module (`modprobe --dump-modversions`) and compares them with our build's `Module.symvers`
   plus the symbols other stock modules export. Expected result: zero missing, zero mismatched.
   - If symbols are missing or CRCs differ: rebase the Halium patches onto tag `android14-6.1-2025-12_r9`
     (the exact stock source) and rebuild.
   - If one `halium.config` option causes the mismatch, drop that option. The Halium config already notes that
     `CGROUP_DEVICE` breaks the GKI ABI.
3. **Test image.** Reuse the earlier UART test recipe: header v4 `boot.img`, AVB
   hash footer with the test key, auto-reboot timer. Changes from the earlier image:
   - Use static **kmod `modprobe`** (the binary shipped in the reference ports), not busybox `insmod`.
   - Load modules in `modules.load` order, sequentially.
   - Symlink `/lib/firmware` to `/first_stage_ramdisk/lib/firmware`.
   - Skip `fips140.ko` at first (nothing depends on it). Keep `ufs-pixel-fips140.ko`: the UFS driver depends on it.
4. **Why the earlier 203-module attempt probably locked up.** Stock Android passes module parameters taken from
   the kernel command line, for example
   `ufs-pixel-fips140 fips_first_lba=… use_hw_keys=true` and `exynos_drm.panel_name=samsung-s6e3fc3_6a`, and it
   honours soft dependencies. Busybox `insmod` does neither. kmod does both. This is a hypothesis; if lockups
   continue, bisect the list in order and compare timing with the stock boot log.
5. Check storage and USB: UFS partitions visible, `parse-android-dynparts` maps `super`, `vendor_b` mounts
   read-only. Bring up a configfs USB gadget with **NCM** (the GKI kernel has no RNDIS function) plus an
   **ACM serial** function, then telnet in from the host.
6. At the first root shell, back up the device-unique partitions to the host: `efs`, `efs_backup`, `persist`,
   `modem_userdata`, `devinfo`, `misc`. Also save the full `/proc/cmdline` and `/proc/bootconfig` (the UART log
   truncates the command line at 954 characters).

Exit: no failed module other than the deliberate skip; 10 minutes idle without lockup; interactive shell over
USB; partition backups on the host.

### Phase 2 — Halium initramfs, still RAM-only

1. Build `boot.img` with the Halium `dynparts` initramfs plus a ramdisk overlay taken from `google-zumapro`:
   `scripts/halium`, the static `kmod`, and the udev rule that stops udev autoloading modules. That rule
   prevents a Trusty ordering race the Pixel 9 port hit (`trusty-virtio` before `trusty-ipc`).
2. **Patch the slot detection.** The script reads `androidboot.slot_suffix` from `/proc/cmdline` and falls back
   to `_a`. Pixels pass it in `/proc/bootconfig`, and this phone is on slot **b**. Read it from bootconfig.
3. Change the debug gadget in `scripts/panic/telnet` from RNDIS to NCM.
4. `deviceinfo` for bluejay: header version 4, **no `init_boot`**, boot partition 67108864 bytes, lz4,
   page size 2048, `systempart=/dev/mapper/system` in the boot image command line.
5. `fastboot boot` it. With no rootfs installed it should stop in the initramfs debug shell.

Exit: the Halium initramfs loads the modules itself, maps `super`, picks slot `_b`, and offers telnet at
192.168.2.15.

### Phase 3 — Install the rootfs (destructive: Android is removed)

**Needs your explicit go-ahead.** Android's data is wiped and its system partitions are replaced. Going back
means flashing the factory zip.

1. Build the device tarball and the flashable `ubuntu.img` with the build tools (`deviceinfo_halium_version=16`,
   `deviceinfo_ubuntu_touch_release=24.04-2.x`, `deviceinfo_system_partition_size=4500M`, sector size 4096).
2. Flash from userspace fastboot, with the stock `boot_b` still in place so fastbootd keeps working:
   ```
   fastboot reboot fastboot
   fastboot delete-logical-partition product_b
   fastboot delete-logical-partition system_ext_b
   fastboot resize-logical-partition system_b 4718592000
   fastboot flash system_b ubuntu.img
   fastboot erase userdata
   fastboot erase metadata
   fastboot reboot bootloader
   fastboot boot halium-boot.img
   ```
   Check the partition names against `fastboot getvar all` from Phase 0 before running this.
3. Keep booting with `fastboot boot` for the first iterations. Flash `boot_b` only once the boot is repeatable.
   After that, regaining fastbootd means flashing the stock `boot.img` back.

Exit: Ubuntu Touch reaches systemd multi-user on our kernel; SSH over USB works.

### Phase 4 — Android container and HALs

Port the device overlay from `google-zumapro`, adapting names. Items marked ✔ were confirmed relevant on the host.

| Item | Source | Note for bluejay |
|---|---|---|
| `mount-android-partitions`, `common.sh` | zumapro overlay | Boot device is `14700000.ufs`; slot b |
| Patched `vndservicemanager` + rc with `LD_PRELOAD=libselinux_stubs.so` | zumapro overlay | ✔ links against the Android 17 vendor. Without it no vendor HAL registers |
| Bind-mount vendor `libc++.so` and `libdmabufheap.so` over the system copies | zumapro `device-hacks` | ✔ Mali needs `__hash_memory` |
| `HYBRIS_LD_LIBRARY_PATH=/vendor/lib64/hw`, `GLIBC_TUNABLES=glibc.rtld.optional_static_tls=4096` | zumapro profile.d and lsc-wrapper | ✔ `hw/` is not in the `sphal` search path |
| `libcamera_metadata.so` added to the vendor→system linker link | our link test | ✔ camera only |
| `/dev/ashmem<boot_id>` symlink, `kernel.sysrq=0`, `kernel.pid_max=99999`, dma-heap permissions | zumapro | Copy as is |
| USB gadget HAL disabled | zumapro | Service is `vendor.usb-gadget-hal`; USB node is `11110000.usb` |
| `gbinder.conf` `ApiLevel = 36` | zumapro | Copy as is |

Second-stage modules: let the vendor's own `insmod.sh` load them from the stock `vendor_dlkm` inside the
container, as on Android. They match the kernel ABI, so the Pixel 9 port's "stale modules" problem does not
apply while we use stock modules. If the container cannot load modules, load them from the host before it starts.

Exit: container RUNNING; `servicemanager`, `hwservicemanager`, `vndservicemanager` stable;
`vendor.all.devices.ready=1`; composer (HIDL 2.4), allocator (AIDL v2), power, health and keymint registered.
Compare the HAL list with the Phase 0 bugreport.

### Phase 5 — Display and touch

1. Display stack is in the first-stage modules (`exynos-drm`, `panel-samsung-s6e3fc3_6a`); the bootloader
   passes the panel name.
2. Run `test_hwcomposer`. Then start the compositor with `MIR_ANDROID_FORCE_HWC2=1`, waiting for
   `init.svc.vendor.hwcomposer-2-4` (bluejay's composer is HIDL 2.4, not the AIDL composer3 the Pixel 9 waits for).
3. Set a default backlight brightness on first boot.
4. Touch: `ftm5.ko` loads in the second stage. If edge swipes are swallowed, disable touch offload as the Pixel 9
   port does.

Exit: Lomiri greeter on screen and touch input works.

### Phase 6 — Hardware enablement

In this order, because later items depend on earlier ones or are riskier.

| Feature | Vendor HAL on Android 17 | Ubuntu Touch side | Note |
|---|---|---|---|
| Wi-Fi | `bcmdhd4389` + AIDL wifi | wpa_supplicant on host | Check the bcmdhd authenticator quirks the Pixel 9 port documents |
| Bluetooth | AIDL, service `bcmbtlinux` | bluebinder | Wait on `init.svc.bcmbtlinux` |
| Audio | HIDL audio 7.1 + AoC | pulseaudio droid modules | |
| Vibration | AIDL, `vendor.vibrator.cs40l26` | hfd (`binder-aidl`) | |
| Sensors | AIDL multihal | sensorfwd | Gate on `vendor.sensors-hal-multihal` |
| Modem | **HIDL radio 1.6** (`rild_exynos`) | ofono binder plugin in HIDL mode | Differs from Pixel 9, which is AIDL. Needs efs and modem partitions mounted |
| Battery, charging, USB modes | AIDL health, usb | upower, usb-moded (NCM) | |
| GNSS | AIDL v3 (Broadcom) | | |
| Video codecs | Codec2 (Google + Samsung) | droidmedia | `debug.stagefright.c2inputsurface=-1` |
| Camera | AIDL provider in a vendor APEX + lwis | droidmedia | Needs the `libcamera_metadata` fix; expect the most work here |
| Fingerprint | AIDL Goodix, under-display | biometryd | Under-display support is still in merge requests upstream |
| Suspend, encryption | | repowerd, fscrypt | Last |

### Phase 7 — Source-built modules, packaging, upstream

1. Add the extra kernel repos to `deviceinfo` exactly as `google-zumapro` does, with
   `gki_defconfig private/devices/google/gs101/gs101_defconfig private/devices/google/bluejay/bluejay_defconfig halium.config`
   and the Kconfig extension files for gs101 and bluejay.
2. Generate the external-module list, DTB/DTBO lists and first-stage module list from the gs101 and bluejay
   `BUILD.bazel` files (adapt `scripts/gen-deviceinfo-lists.py`).
3. Packaging differs from the Pixel 9: bluejay has no `vendor_kernel_boot`, so first-stage modules and the DTB go
   in **`vendor_boot`**. The build tools support mixing prebuilt and built modules, so modules can be switched
   over one at a time.
4. Load second-stage modules from the rootfs with `systemd-modules-load`, as the Pixel 9 port does.
5. CI, a system-image channel, installer config, and a merge request to UBports community ports.

Do this phase earlier if a module needs a source patch, if the KMI check cannot be made to pass, or before any
kernel update.

---

## 5. Risks

| # | Risk | Likelihood | Response |
|---|---|---|---|
| 1 | Halium kernel (6.1.145) rejects stock modules built against 6.1.157 | Medium | Host KMI gate in Phase 1; rebase onto `android14-6.1-2025-12_r9`; last resort is Phase 7 early |
| 2 | Full first-stage module load locks up again | Medium | kmod with parameters and softdeps; skip `fips140.ko`; bisect against the stock log |
| 3 | Android 16 system services and Android 17 HALs disagree at runtime | Unknown | Only link-level evidence so far. Ask the Pixel 9 port authors. Fallback: move the firmware to an Android 16 build, which matches the Pixel 9 setup. Whether the bootloader allows that downgrade is unchecked; read the anti-rollback values from `fastboot getvar all` first |
| 4 | Protected KVM (`kvm-arm.mode=protected` is built into the GKI command line) misbehaves with our kernel | Low–medium | Add `kvm-arm.mode=nvhe`, as the Pixel 9 port does |
| 5 | Trusty, keymint or storage proxy fail | Medium | udev autoload mask from Phase 2; compare with the stock log |
| 6 | Halium 16 userspace is young (one port, since July 2026) | Certain | Pin versions; follow the `google-zumapro` repo |
| 7 | Bricking | Low | Never write bootloader, modem, `efs`, `persist` or `devinfo`. Only `boot`, later `vendor_boot`, logical partitions in `super`, `userdata`, `metadata`. Never relock the bootloader with custom images |
| 8 | Debug access | Managed | UART output, USB NCM telnet/SSH, ACM serial console, pstore after a crash, hold Power + Volume Down to force a reset |
| 9 | Charging and thermal handling while userspace is incomplete | Low | Kernel drivers still handle charging and thermal trips; keep early sessions supervised |

---

## 6. Decisions

Decided on 2026-11-25:

1. **Phase 3 wipe: approved.** The phone's Android install and data can be replaced.
2. **Userspace: Ubuntu Touch** (24.04-2.x).

Still open:

3. **Upstream contact.** I recommend telling TheKit and Alfred Neumayer early that a bluejay port is under way:
   their kernel trees already carry bluejay, and risk 3 is a question they can likely answer.

---

## 7. References in this project

| Path | What |
|---|---|
| `research/references/google-zumapro/` | Pixel 9 Halium 16 port: the template |
| `research/references/volla-ansuz/` | Volla Plinius port: Halium 14 on GKI 6.1 with prebuilt stock modules |
| `research/references/build-tools-kleaf/` | Build tools branch that builds Google's module trees |
| `research/references/build-tools-latest/` | Build tools `main` |
| `docs/reference/a17-cp2a.260705.006/` | Stock kernel config and version, vendor_boot cmdline and bootconfig, module lists, fstab, VINTF manifests, bluejay lists from the kernel source |
| `research/experiments/halium16-a17-linkcheck/` | Link-test scripts and results (LuneOS and UBports images) |
| `research/experiments/uart-test-ramdisk/`, `research/tools/` | The earlier test ramdisk, `mkbootimg`, `avbtool`, AVB test key |
| `halium-gki/` | Old halium-13 generic template; superseded by `google-zumapro` as the starting point |

Remote sources:

- Kernel: `gitlab.com/ubports/porting/community-ports/android12/generic/kernel-android-common`, branch `android14-6.1-halium`
- Kernel device trees and modules: `gitlab.com/ubports/porting/community-ports/android16/google-pixel-9/kernel-google-gs-6.1-devices` and `…-google-modules`, branch `halium-16.0`
- Halium 16 image: `ci.ubports.com` job `…/generic_arm64/job/halium-16.0` (build 144 tested, SHA-256 `d2d93e08…5f4c36`)
- Stock kernel source: `android.googlesource.com/kernel/common`, tag `android14-6.1-2025-12_r9`

---

## 8. Progress log

### 2026-11-25 — Phases 0–2 done; Phase 3 prepared, not executed

**Phase 0 (done).** `backups/phase0/`: `bugreport-stock.zip`, `getprop.txt`, `getvar-all.txt` (bootloader),
`getvar-all-fastbootd.txt`. Factory zip in `work/factory/`, SHA-256 `03992adc…a79cb33` (matches the name).
Port repo `bluejay-port/` (git) with `PINNED-INPUTS.md`. Not done: `usermod -aG dialout` (needs sudo; not
blocking, UART output still works with the earlier chmod).

**Finding: an OTA was staged in slot a.** `getvar` showed `current-slot:a`, `slot-successful:a:no`,
`snapshot-update-status:snapshotted`, bootloader 15681480 / baseband 260721 (newer than the factory zip).
`vendor_boot_a` holds kernel 6.1.162 modules that need 3 symbols missing from our 6.1.145 kernel
(`vh_mm.ko`). `vendor_boot_b` is byte-identical to the factory image. Slot **b** was made active again
(`fastboot --set-active=b`); booting Android on b afterwards rolled the update back
(`snapshot-update-status:none`). Android will try to re-download the OTA while it is installed.

**Phase 1 (done).** Kernel built by the build tools in ~9 min (`bluejay-port/deviceinfo`, `./build.sh -k`).
- KMI gate (`tools/kmi-check.py`): all 318 stock modules (vendor_boot + vendor_dlkm) vs our `Module.symvers`:
  **0 missing, 0 CRC mismatches** (negative control detects a changed CRC). Risk 1 closed; no rebase needed.
- Test image (`test/phase1/init`, `test/mk-test-boot.sh`): kmod `modprobe` in `modules.load` order,
  **202/203 modules load in 2.5 s, 0 failures**, no lockup over 10+ minutes idle. Risk 2 closed: the old
  lockup was busybox `insmod`. kmod passes the cmdline parameters (`ufs-pixel-fips140 fips_first_lba=…`).
- NCM + ACM gadget on `11110000.dwc3`; the host gets 192.168.2.x by DHCP; shell on 192.168.2.15:23/2323.
- Device-unique partitions backed up and hash-verified: `backups/device-unique/` (efs, efs_backup, persist,
  modem_userdata, devinfo, misc, mfg_data, fips, frp, metadata, full `/proc/cmdline` and `/proc/bootconfig`).
- Gotcha: the stock vendor ramdisk has `bin -> /system/bin` (toybox); test inits keep busybox in `/bb`.

**Phase 2 (done).** `bluejay-port/ramdisk-overlay/`: zumapro `scripts/halium` + `get_slot_suffix()` (reads
bootconfig), NCM in `scripts/panic/telnet`, udev autoload mask, `blacklist fips140`, and a non-destructive
`halium.break=postmodules` stop. Result: modules load, slot `_b` detected, telnet at 192.168.2.15.
- **Finding: `parse-android-dynparts` reads only LP metadata slot 0.** On this phone slot 0 held the OTA's
  slot-a layout, so it mapped `system_a`, `*-cow`. `tools/lpdump.py` shows slot 1 still describes stock slot b.
  fastbootd writes the current slot's table to every metadata slot, so editing `super` from slot b in
  Phase 3 makes slot 0 describe slot b too. Check with `lpdump.py` after Phase 3; if that fails, the initrd needs a
  slot-aware dynparts parser.
- Module loading in the Halium initrd takes ~40 s (verbose `modprobe -v` to kmsg at 115200 baud console).
  Optimise later.

**Phase 3 (prepared, stopped before flashing).**
- Device tarball: `./build.sh` → `bluejay-port/out/device_bluejay.tar.xz` (overlay ported from zumapro, see commit).
- `tools/mk-ubuntu-img.sh` builds `ubuntu.img` without root (fakeroot + `mke2fs -d`). Debug image
  `work/images/ubuntu-debug.img` (4500 MiB) adds `test/rootfs-debug/`: usb-moded `developer_mode`
  (ssh at 10.15.19.82) and root login with `work/ssh/bluejay_debug_ed25519`.
- Phone was left in fastbootd on slot b, nothing in `super` modified yet.

### 2026-11-25 — Phase 3 done; Phase 4 and 5 largely up on first boot

**Phase 3 (done).** In fastbootd on slot b: deleted `product_b`, `system_ext_b`, `system_b-cow`,
`system_ext_b-cow`, `product_b-cow`; resized `system_b` to 4718592000; flashed `ubuntu-debug.img` (138 s);
`erase userdata`, `erase metadata`; `fastboot boot work/images/halium-boot.img` (`boot_b` still stock).
- The fastbootd edit rewrote LP metadata slot 0: the initrd mapped **`/dev/mapper/system_b`**. The dynparts
  caveat from Phase 2 is resolved.
- The initrd formatted the wiped userdata as ext4 (107 GB) and switched root at ~48 s.
- `multi-user.target` and `graphical.target` active; `systemctl is-system-running` = degraded
  (failed: apparmor, biometryd, console-setup). **SSH works**: usb-moded developer_mode,
  `ssh -o IdentitiesOnly=yes -i work/ssh/bluejay_debug_ed25519 root@10.15.19.82`.

**Phase 4 state at first boot (no extra work yet).** Container RUNNING, `sys.boot_completed=1`,
`vendor.all.devices.ready=1`, `apexd.status=ready`, API level 36. Running: servicemanager,
hwservicemanager, vndservicemanager (patched), `vendor.hwcomposer-2-4`, allocator, power, keymint-trusty,
health-gs101, thermal, vibrator cs40l26, sensors multihal, wifi_hal_legacy, wificond, ril-daemon, gnss,
vendor.usb. The stock vendor `insmod.sh` loaded the second stage (299 modules total).
- `bcmbtlinux` crash-loops: `Abort message: 'bad_function_call was thrown in -fno-exceptions mode'`, right
  after bluebinder's "Turning bluetooth off" / `close` (Phase 6, Bluetooth).
- `vendor.camera-provider-2-7-google` restarting (expected: `libcamera_metadata` linker gap).
- `hwservicemanager` asks for `vendor.google.whitechapel.audio.audioext@4.0::IAudioExt/default`, which has no
  service (Phase 6, audio).

**Phase 5 state.** Lomiri renders: `work/screenshots/2026-11-25-first-boot-wizard.png` (first-run wizard,
1080x2400, captured with `mirscreencast` and `GLIBC_TUNABLES=glibc.rtld.optional_static_tls=4096`).
The panel came up blanked (DSI-1 DPMS Off, repowerd `setScreenPowerMode` returned false);
`com.lomiri.SystemCompositor.Display.TurnOn` turned it on. Touch: `fts` (ftm5) is event3; there are no
GTI offload nodes on bluejay. Touch input has not been verified by hand yet.

### 2026-11-25 — WiFi fixed (Phase 6)

- No `wlan0`: `rfkill` and `bluetooth` are built into the Halium kernel (`CONFIG_RFKILL=y`, `CONFIG_BT=y`), so the stock `rfkill.ko` fails ("exports duplicate symbol rfkill_alloc"). Android modprobe then skips every module that lists it in `modules.dep`: `cfg80211`, `mac80211`, `nfc`, `nitrous` (BT driver), and `bcmdhd4389` (loaded from `init.insmod.bluejay.cfg`).
- Fix (bluejay-port aa26599): halium-overlay `vendor/etc/init/bluejay-rfkill-modules.rc` insmods them on `vendor.all.modules.ready=1`. Because halium-overlay only bind-mounts over existing files, `vendor/etc/init` carries a `.halium-overlay-dir` marker so it is merged with overlayfs.
- Result: `wlan0` comes up at boot; user confirmed connecting to a WPA2 network works.
- Bluetooth fixed (bluejay-port, next commit). Because `nitrous` now loads after `init.gs101.rc`'s early-boot and post-fs-data chowns, `rfkill0/state` and `/proc/bluetooth/sleep/*` stayed root-owned. bcmbtlinux then failed PowerControl (EACCES), and its later `close()` aborted with `bad_function_call`. The same rc now repeats those chowns. Result: `hci0` is UP at boot, firmware `BCM.hcd` downloads, and BlueZ reports a powered "Google Pixel 6a" controller. Pairing is not yet tested.
- Device nodes need no udev rules: the container's own ueventd applies the vendor `ueventd.rc` permissions inside the container's `/dev`.

### 2026-11-26 — PulseAudio up (speaker sink, BT A2DP)

- User report: BT devices disconnect a few seconds after connecting. Cause: PulseAudio crashed on every start, so BlueZ had no A2DP endpoint ("a2dp-source profile connect failed: Protocol not available").
- Crash 1: the vendor `audio_policy_configuration.xml` offers only `PCM_FLOAT` on primary/deep-buffer outputs, which pulseaudio-modules-droid cannot open. Fixed with a `/run` copy using `PCM_16_BIT`, passed through `config=` in `PulseaudioModulesDroid_ExtraCardArgs`. The HAL opens the speaker at s16le/48 kHz.
- Crash 2: there is no EV_SW input device (no jack), which hits the `extevdev` NULL io_free bug (upstream fix mer-hybris dfda983, not yet in the rootfs). Worked around with a uinput headset-switch device (`tools/headset-switch.c`). Remove it once the package has the fix.
- The `vendor.audio-hal` service does not run in the container: PA loads `audio.primary.gs101.so` itself through hybris. The `audioext@4.0` lookups are just hwservicemanager noise.
- Open: confirm speaker output by ear, BT A2DP playback, mic/voice-call routing. PA shutdown hangs in HAL close (seen on a manual stop).

### 2026-11-26 — Bluetooth toggle crash loop fixed

- User report: "I think I broke bluetooth". The BT HAL was in a crash loop (97 aborts) after the user switched BT off.
- Cause 1: ayatana-indicator-bluetooth writes a type-wide `RFKILL_OP_CHANGE_ALL` to `/dev/rfkill`, and urfkill flight mode does the same. That also blocked `nitrous_bluetooth`, the switch bcmbtlinux uses for chip power. The chip lost power under the HAL, which aborted with "Host Received Unimplemented Packet Type".
- Fix 1 (kernel): `kernel-patches/0001-rfkill-add-hal_owned.patch` adds `rfkill.hal_owned=nitrous_bluetooth` (cmdline). Type-wide changes skip that switch, and bluebinder's `hci0` switch still powers the HAL down. `build.sh` applies `kernel-patches/` before the build tools run. KMI unchanged (318 modules, 0 missing/mismatch). Test boot image: `work/images/halium-boot-rfkill.img`.
- Cause 2: bluebinder 1.0.19's `binder_remote_died()` calls `close()` on the reconnected HAL without `initialize()`. bcmbtlinux aborts in `BluetoothHci::close()` with an empty `std::function` at `this+176` (set in `initialize()`), giving an endless loop. Fix 2: `bluejay-bluebinder-watch.service` restarts bluebinder on "Remote has died". Upstream fix to propose: reconnect with `configure_bt(proxy, proxy->bluetooth_powered)`.
- Verified: type-wide block/unblock cycles hci0 with 0 aborts, and a deliberately killed HAL recovers in about 10 s.
- Earlier the same day, A2DP SET_CONFIGURATION was rejected by a speaker ("Configuration not supported"). Still to look at if playback fails.

### 2026-11-26 — aptX investigation (phone → PC over A2DP)

- Symptom: with aptX/aptX HD the PC (Ubuntu 24.04, PipeWire 1.0.5) plays digital silence. SBC/SBC-XQ are bit-exact (-13.5 dBFS / 1 kHz test tone at both ends).
- Ruled out:
  - The phone's encoder. GStreamer `openaptxenc` output, offline, decodes perfectly with libfreeaptx.
  - The PC's decoder library.
  - Format negotiation. The PC node runs at S24LE/44.1 kHz.
- Phone bug found (PulseAudio 16.1 `a2dp-codec-aptx-gst.c`):
  - `get_block_size()` = `mtu/4` codeword groups, i.e. 1020-byte packets = 255 groups ≡ 7 (mod 8).
  - aptX's parity sync period is 8 groups, so the sync phase moves at every packet boundary.
  - `reset()` is a no-op, so a stream resumed after suspend starts at a random phase.
  - A non-resyncing decoder (PipeWire 1.0.5 uses plain `aptx_decode`) that joins at any packet but the first stays desynced for the whole session. Offline: only 48/382 join points decode with 1020-byte packets, versus 393/393 with 992-byte packets.
- Phone fix (tested, not yet shipped): binary patch of `libbluez5-util.so` (`work/pa-aptx/libbluez5-util.so.aptx-align`). It rounds the aptX/aptX HD block to a multiple of 8 groups by changing 4 shift instructions at 0x154a8, 0x154bc, 0x154f8 and 0x15500. On the air: 992-byte packets at real-time pacing, in phase from byte 0 across suspend/resume.
  - Tested via a bind mount from `/home/.bluejay-test/`. `/run` is noexec, so a bind mount from there fails with "failed to map segment".
  - Not persistent across reboot. Should go upstream as a source patch: `frame_count = (link_mtu / 4) & ~7`.
- Still open: the PC still outputs zeros with the fixed stream. A simulation of PipeWire 1.0.5's `decode_data()` decodes every packet, unless the contiguous decode-buffer space is under one packet's PCM (5952 B). Below that, every packet is dropped, which matches the silence.
  - Next steps: PipeWire debug log (`spa.bluez5.source.media`, needs a WirePlumber restart on the PC), and testing with a hardware aptX sink.
- Analysis scripts: `work/pa-aptx/tools/`.
- 2026-11-26: user confirmed A2DP audio working on TWS earbuds (SBC only; earbuds don't offer aptX).

### 2026-11-26 — Camera up; Phase 6 survey

- **Camera works** (bluejay-port 3af4cff). Two fixes, both in the halium overlay (`/usr/share/halium-overlay/system/`):
  1. The A17 camera APEX lists `libcamera_metadata.so` in `requireNativeLibs`. linkerconfig links an APEX's required libs to the system namespace only if `/system/etc/linker.config.pb` lists them under `provideLibs`. Adding the library to `llndk.libraries.txt` has no effect for APEX namespaces. The overlay ships a `linker.config.pb` with one extra `provideLibs` entry (`tools/linker-config-provide.py`).
  2. Halium 16's `libcamera_metadata.so` doesn't know A17 tags. `ANDROID_INFO_DEVICE_TYPE` (0x150006) gave "Unknown tag", `ConvertMetadataFromLyricToGch()` failed, and every camera device failed with -ENODEV. The overlay ships the A17 build from the stock `system.img` (CP2A.260705.006). It has the same 48 exports, only versioned (`LIBCAMERA_METADATA`), and its imports resolve against the Halium 16 liblog/libc++/libc.
  - Result: CameraService sees 2 cameras. The Camera app opens the rear camera and configures a 1920x1080 preview and a 4032x2268 snapshot. The sensor streams at about 15 fps and the preview renders (`work/screenshots/2026-11-26-camera-app.png`).
  - Not yet tested: photo save, video recording, front camera.
  - Harmless noise: the proxy camera provider keeps trying to bind an app-side ICameraProvider.
- **repowerd ordered after sensorfwd** (bluejay-port 60e75bd). At boot the AoC sensor HAL needs about 25 s. Before this fix, repowerd's sensorfw calls timed out (2 × 10 s) and it fell back to null light and proximity sensors for the whole session. After a live restart, repowerd uses both sensors and auto-brightness set the backlight to 102.
- **Survey** (no changes needed):
  - Vibrator: hfd uses the AIDL vibrator; `rumble` works.
  - Sensors: sensorfwd loads 9 plugins. Accelerometer reads about 1 g on z with the phone flat, ALS 16 lux, and proximity reports on change.
  - Battery and charging: upower `battery` charging, and the TCPC/USB supplies are online.
  - Modem: ofono `ril_0` is Online and Powered (radio HAL 1.6, `libsitril.so`). `SimManager.Present = 0`, so a SIM is needed to test calls and data.
  - GNSS: the vendor `gps.default.so` connects to `gpsd` and requests AGPS. A fix needs sky view.
  - Mic: `source.primary_input` records a non-zero noise floor (RMS about 15/32768).
- **Fingerprint:** biometryd segfaults because `libbiometry_fp_api.so` (HIDL path) isn't there, and the HAL is AIDL Goodix. Needs biometryd MR 54 (gbinder AIDL backend) plus the Lomiri UDFPS patches; `volla-ansuz` ships both as `local-patches`.
- Over ssh, `mirscreencast` also needs `HYBRIS_LD_LIBRARY_PATH=/vendor/lib64/hw`, otherwise it fails with "mapper.pixel.so not found".
- **Camera app slow / video mode hang (open):**
  - Cause of the slowness: `trust-stored-skeleton` for CameraService (`UnixDomainSocketRemoteAgent`, endpoint `/dev/socket/camera_service/camera_service_to_trust`) busy-loops on `recvfrom() = 0` once camera_service restarts, because it never reconnects.
  - Here, restarting camera_service by hand during bring-up started the loop. It ran at about 110% CPU for 2.5 h (load about 5). Fix: `systemctl --user restart cameraservice-trust-stored`.
  - It will happen again whenever camera_service crashes or restarts. A watchdog or an upstream fix (trust-store `UnixDomainSocketRemoteAgent` EOF handling) is still needed.
  - Video mode: the PulseAudio mic trust prompt (MirAgent, `trust-prompt-wayland` via `mir_socket_trusted`) was not visible. PA's request timed out after 30 s and PA then aborted (`pstream.c:447` assertion) when the client went away. Retest without the CPU hog: the prompt appears and video records with audio (H.264 4K + AAC, MFC encoder).
- **Video playback / shutter sound (fixed):**
  - The earlier PA abort (12:59) let systemd restart pulseaudio, but media-hub kept its dead pulsesink context. Every later playbin then failed `gst_pulseringbuffer_open_device` and stayed in READY: the video doesn't start and the shutter sound is silent.
  - The upstream `media-hub.service` only `BindsTo=pulseaudio.socket`, which survives the crash. The drop-in `media-hub.service.d/50-follow-pulseaudio.conf` (`PartOf=`/`After=pulseaudio.service`) restarts it with PA. Verified with `kill -ABRT` on pulseaudio: media-hub restarts and playback works.
  - The decode path is fine: gst-hybris `amcviddec-c2exynosh264decoder` decodes 4K frames through DecodingService and renders via the hybris sink (screenshot checked).
  - The `libcom.android.media.swcodec.apexcodecs.so not found` lines from the thumbnailer and mediascanner are harmless: an optional A16 ApexCodecs dlopen in `libcodec2_client`.
  - Also seen: the PA `pulseaudio-trust-stored` left over from the 12:59 incident segfaulted on the first mic request; after its restart the prompt worked. Watch for this on clean boots.

### 2026-11-26 — SIM, mobile data

- SIM (no PIN) is detected; the phone registers on LTE and receives SMS. The SIM was hot-inserted while running, with no reboot.
- **Mobile data (fixed):**
  - ofono-binder-plugin defaults to radio@1.2. On 1.2 this HAL returns `maxDataCalls = 0` (the last field of the debug line `binder_network_poll_data_state_cb() slot1 registered,lte,...`), so ofono gets no CID range and context activation fails with "Implementation not provided".
  - Fix: `radioInterface = 1.5` in `[slot1]` of `/etc/ofono/binder.d/bluejay.conf`. The plugin supports HIDL only up to 1.5; its 1.5 path uses a fixed 16 data calls.
  - Result: a data call on `rmnet0` with operator DNS; ping works and a download ran at 28 Mbit/s.
- Mobile data is off by default for a new SIM (`com.lomiri.connectivity1.Private.MobileDataEnabled`), so NetworkManager's activation is immediately undone with "user-requested". This is normal: switch it on in the indicator.
- Harmless noise: `SIM I/O error: GENERIC_FAILURE` on some EF reads, `getPreferredNetworkTypeBitmap error 1`, `getCellInfoList INVALID_RESPONSE`.
- Debugging recipe: put `ExecStart=/usr/libexec/lxc-android-config/ofonod-wrapper -d` in a `/run/systemd/system/ofono.service.d/` drop-in.
- Open: voice calls (CSFB or VoLTE, call audio routing through AoC), sending SMS, and MMS (the MMS context has an empty APN).
- Voice calls work in both directions (CSFB to UMTS; earpiece, mic and speaker OK).
- **Sending SMS (fixed):**
  - The vendor `rild_exynos` returns `sendSms` and `setRadioPower` results only through `IRadioResponse@1.6` (`sendSmsResponse_1_6: radioService[0]->mRadioResponseV1_6 == NULL`); the AOSP reference falls back to 1.0, Samsung's does not. oFono with 1.5 kept the SMS `pending` forever.
  - Fix: the mer-hybris `radio_1_6` branches of libgbinder-radio (71bfadf) and ofono-binder-plugin (1f3d296), built with the UBports packaging. The recipe is in `bluejay-port/packages/radio16/` (commit a9ab8c7) and the debs are in `work/radio16/`. The slot uses `radioInterface = 1.6`.
  - Upstream branch bug, fixed by our patch 0010: `setupDataCall_1_6` wrote `OptionalSliceInfo`/`OptionalTrafficDescriptor` inline instead of as buffer objects (24/56 zero bytes = noinit). rild's HIDL stub dropped the call silently and data timed out. Send upstream.
  - The SIM's EF_SMSP had no valid SMSC. The carrier's SMSC number was set and is now stored on the SIM; the earlier CMS 332 timeouts were probably from the missing SMSC.
  - Verified: SMS delivered (`cmsErrorCode(0)`), LTE data at 24 Mbit/s, calls.
  - To do: put these debs into the rebuilt `ubuntu.img`. Check after a reboot that the indicator's "Mobile data" switch autoconnects (in this session NetworkManager needed a manual `nmcli c up` after the earlier failures).

### 2026-11-27 — Halium boot image flashed to `boot_b`
- User approved. In the bootloader: `current-slot: b`, `unlocked: yes`, `boot_b` size 0x4000000 (64 MiB, same as the image).
- `fastboot flash boot_b work/images/halium-boot-rfkill.img` (md5 2fec7a17…, the image booted with `fastboot boot` since 2026-11-26), then `fastboot reboot`. Only `boot_b` was written. vbmeta stays stock; `boot` is a chained partition, so the unlocked bootloader accepts the testkey-signed image (orange state).
- Result: UT boots by itself from flash. ssh came up 86 s after `fastboot reboot`, `rfkill.hal_owned` is on the cmdline, slot `_b`, the Lomiri greeter runs, WiFi connects, hci0 is UP. The failed units are the usual three (apparmor, biometryd, console-setup). The SIM was removed for this boot, so the modem/data autoconnect check is still open.
- Rollback: `fastboot flash boot_b work/stock/boot.img` (md5 5fc76c03…, identical to `boot.img` in the factory zip). `fastboot boot <img>` still works for testing new kernels without touching the flashed one.

### 2026-11-27 — Repository published; clean-clone build verified
- Published as `github.com/frankplus/google-bluejay` (private for now). Before the first push, `libcamera_metadata.so` (Google binary) and the debug `authorized_keys` were removed from the history. `tools/extract-stock-blobs.sh` regenerates the library from the factory image, and the debug overlay takes `DEBUG_SSH_PUBKEY`.
- All inputs are pinned (`PINNED-INPUTS.md`): build tools and kernel commits, UBports packaging commits, CI builds and archive key by SHA-256. GitLab serves the pinned kernel commit with a shallow fetch.
- Clean clone, README steps 1–5: about 50 min. Most of it is the arm64 radio package build under qemu; the kernel takes about 8 min.
  - `boot.img`: same header and cmdline, identical ramdisk contents, identical kernel config and `Module.symvers`. The kernel bytes differ only in ThinLTO `.llvm.<hash>` symbol suffixes, which depend on the build directory.
  - `ubuntu.img`: every file changed by hand on the phone since the first flash is byte-identical in the new image, including the radio@1.6 binaries. Only the package changelogs differ (build date), and `/etc/fstab`, which the initramfs rewrites at boot.
  - The new image has not been flashed yet.

### 2026-11-30 — Suspend blocker, failed units, fingerprint stack

- **Suspend:** `suspend_stats` showed 0 attempts after 3 days. repowerd releases its wakelock and enables
  Android autosuspend (`enableAutosuspend(token)`; `false` = already started), but two kernel wakeup sources
  stayed active: `dwc3-otg` (USB cable; expected) and `epolld2:…[timerfd105:android.hardwar]`, the health
  HAL (`android.hardware.health-service.gs101`). debuggerd: stuck in `HealthLoop::StartLoop` →
  `WaitForProperty("bpf.progs_loaded", "1")`, which Halium never sets because it comments out
  `exec_start bpfloader`. The timerfd's EPOLLWAKEUP source stays active while it waits. Fix:
  `halium-bpf-progs-loaded.rc` (`on load-bpf-programs` → `setprop bpf.progs_loaded 1`). After a reboot the
  HAL runs its loop and the wakeup source is idle. Measuring real suspend needs the cable unplugged (ssh
  over WiFi works).
- **Failed units:** apparmor failed because lxc-android-config's `wipe-aa-cache-on-channel-switch.py`
  (ExecStartPre) exits 1 when `channel.ini` has no `build_number` (fastboot-flashed image), so no profile
  in /etc/apparmor.d was loaded at boot. Drop-in ignores its status; 159 profiles load. console-setup and
  dpkg-db-backup: skipped when their directory is read-only. logrotate: `touch-syslog` lacks `missingok`
  for the rsyslog files UT doesn't have. `systemctl --failed` is empty after a reboot.
- **Mobile data:** after the SIM was reinserted the connectivity setting was off; once on, it is saved
  (`~/.config/connectivity-service/config.ini`) and data came back by itself after the reboot.
- **MMS:** the LineageOS APN database ofono provisions from has one combined APN
  (`type="default,supl,mms"`), so the MMSC is on the internet context; the empty MMS context is a placeholder.
  Not tested with a real MMS.
- **Fingerprint:** with biometryd MR 54 (libgbinder AIDL backend) biometryd starts and opens a session with
  the Goodix HAL (`getSensorProps: x:540, y:1715, r:115`). The HAL drives the local HBM spot itself
  (`persist.vendor.udfps.lhbm_controlled_in_hal_supported`). Shell and settings side: lomiri MR 338 and
  lomiri-settings-components MR 48, mounted at boot by the volla-ansuz `local-patches` mechanism (manifests
  match our rootfs exactly), payload from `tools/local-patches-payload.sh`. `/dev/goodix_fp` and
  `/dev/fth_fd` were root 0600 (host udev resets the vendor rc's chown); udev rule added. Enrollment not
  tested yet.
- **Radio upstream:** mer-hybris/ofono-binder-plugin PR #101 (opened 2026-11-29 by another contributor)
  contains the same setupDataCall_1_6 fix as our patch 0010, plus a voice call API change for IRadio 1.6.
  No duplicate PR; building #101 to test it on bluejay and report there.
