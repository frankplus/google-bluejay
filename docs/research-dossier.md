# Pixel 6a (bluejay / Tensor GS101) — Halium Port Research Dossier

> **Superseded in part (2026-11-25).** The plan is in `porting-plan.md`. This dossier assumed Android 13 / kernel 5.10 /
> Halium 13 and that no Tensor Halium port existed. The phone runs Android 17 / kernel 6.1, the target is Halium 16,
> and UBports has a Pixel 9 (Tensor) Halium 16 port whose kernel trees include bluejay. The partition, boot image
> and AVB facts below still hold.

Consolidated research gathered to prepare a detailed porting plan. Everything below is verified from
firmware dumps, cloned repos, or cited web research. Companion docs:
`halium-chat-findings.md`, `halium-gki-bluejay-analysis.md`. Plan to follow separately.

---

## 0. Strategic landscape (read first)

- **No Halium/libhybris port exists for ANY Google Tensor device** (Droidian, UBports, Sailfish, or
  standalone). Droidian's newest Google device is the Pixel 3a (sargo). We would be **first** to do
  Halium-on-Tensor. (Dead UBports Pixel 6 Pro/raven thread never booted.)
- **Two architecturally different routes exist:**
  - **Path A — Halium (libhybris + Android container).** Matches our goal (UT/OpenHarmony on Halium).
    Requires the **downstream Android GKI kernel + Android vendor HALs**. Unprecedented on Tensor.
  - **Path B — Mainline (postmarketOS).** The only *actively developed* base: the `gs101-mainline`
    fork (`github.com/gs101-mainline`) has real `gs101-bluejay.dts`, Panfrost GPU, touch, PMIC work,
    feeding postmarketOS. Boots to shell + USB + simplefb display, **no modem**, display is simplefb
    only (no DRM panel pipeline yet). This is **not Halium** and not how UT images are normally built.
- **Decision for this project:** the stated goal is "boot **Halium** as the base," so we pursue
  **Path A**. Path B is tracked as a fallback / source of DT and driver knowledge. (Mainline GS101 is
  *not* "finished" — the chat's "wait for Google to mainline" is overstated; mainline today = boot +
  USB + simplefb, no modem/wifi/real-display.)
- **Closest reusable prior art for Path A:** Gabriel Marcano's 2023 **postmarketOS-on-GKI bluejay**
  bring-up — downstream GKI 5.10 + stock vendor modules; **boots, SSH over USB-RNDIS works**, but no
  display/touch/wifi. Proves the GKI kernel + stock-module approach boots on bluejay.
  (`gabriel.marcanobrady.family/blog/2023/04/24/porting-postmarketos-to-the-pixel-6a/`)

---

## 1. bluejay hardware & partition facts (from A13 firmware dump)

Source: `dumps.tadiphone.dev/dumps/google/bluejay` @ `bluejay-user-13-TQ3A.230901.001-...`.
Local copies in `research/bluejay-fw/`.

- **SoC:** Google Tensor GS101. **UFS** storage (`14700000.ufs`), not eMMC.
- **A/B (virtual A/B)**, **dynamic partitions** in a single non-slotted **`super`** container.
- **Partitions:**
  - Physical/slotted: `boot`, `dtbo`, `vendor_boot`, `vbmeta`, `vbmeta_system`, `vbmeta_vendor`,
    `pvmfw` (protected-VM fw), `modem`, plus bootloader/radio bundles.
  - **No `init_boot`** (bluejay launched on A12 → generic ramdisk stays in `boot.img` on *all*
    firmware versions). **No `vendor_kernel_boot`** (Pixel 7+ only).
  - Logical (inside `super`): `system`, `system_ext`, `product`, `vendor`, `vendor_dlkm` (+ odm).
- **fstab (`vendor/etc/fstab.gs101`):** system/system_ext/product/vendor/vendor_dlkm are
  `logical, first_stage_mount, slotselect, avb=vbmeta_*` → this is exactly why the original porter's
  `readlink -f /system` returned `/system` (no static by-name node; they're dm devices from `super`).
  `/data` is **f2fs** with **FBE** (`inlinecrypt`, `wrappedkey_v0`, metadata encryption) → userdata
  encryption is hardware-wrapped; plan to wipe/format or use rootfs-in-`super` to avoid it.
  efs/modem/metadata/misc/pvmfw/vbmeta are physical under `…/14700000.ufs/by-name/`.

## 2. Boot image facts

- **boot.img: header v4**, cmdline **empty**, contains GKI kernel + generic ramdisk.
- **Kernel is lz4** (`KERNEL_FMT lz4_legacy`) → `deviceinfo_kernel_image_name="Image.lz4"`,
  `deviceinfo_ramdisk_compression="lz4"`.
- **The real cmdline lives in `vendor_boot`** (header v4), verbatim:
  ```
  disable_dma32=on dyndbg="func alloc_contig_dump_pages +p" earlycon=exynos4210,0x10A00000
  console=ttySAC0,115200 androidboot.console=ttySAC0 printk.devkmsg=on
  cma_sysfs.experimental=Y swiotlb=noforce at24.write_timeout=100 log_buf_len=1024K bootconfig
  ```
  → **GKI 2.0 `bootconfig`** in use; `androidboot.force_normal_boot` comes via bootconfig (the
  halium-13 ramdisk already detects this). `androidboot.slot_suffix` is injected by the bootloader.
- **Serial console exists:** `console=ttySAC0,115200 earlycon=exynos4210,0x10A00000`. Quirk: a robust
  earlycon string is `earlycon=exynos4210,mmio32,0x10A00000` (needs 32-bit accesses).

## 3. VNDK ↔ firmware mapping (decides Halium version)

| Firmware | `ro.vndk.version` | maps to |
|---|---|---|
| **Android 13** (TQ3A.230901.001) | **33** | **Halium 13** ← target |
| Android 14 (UP1A.231005.007) | 34 | Halium 14 |
| Android 15 (BP1A.250405.005) | *(removed)* | VNDK gone; `ro.board.api_level=202404` |

`ro.product.first_api_level=32` on all. **Decision: flash bluejay to Android 13 (`TQ3A.230901.001`),
VNDK 33**, to match the halium-13 GSI. Avoid A15 (no VNDK). Factory images:
`developers.google.com/android/images#bluejay`.

## 4. Flashing / AVB / unlock (verified)

- **Unlock:** enable OEM unlocking + USB debugging → `fastboot flashing unlock` (wipes).
  Caveats: on the factory-shipped stock OS, OEM unlocking may be grayed out until you OTA to
  June-2022+ and factory reset; **carrier-locked (e.g. Verizon) units can NEVER unlock** → use a
  Google-Store/unlocked SKU.
- **Disable verified boot for custom images:**
  `fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img` (root vbmeta disables the
  chained vbmeta_system/vbmeta_vendor). `pvmfw` is not part of AVB flags.
- **Custom ramdisk → flash to `boot`** (boot_a/boot_b) on every firmware (no init_boot on bluejay).
- **Logical partitions** (system/vendor/product in super): only via **fastbootd**
  (`fastboot reboot fastboot`) — `flash`/`create`/`delete`/`resize-logical-partition`.
- **Serial console:** `fastboot oem uart enable` (needs unlock). Physical access = USB-C **SBU pins**
  at **1.8 V, 115200 8N1** (SBU1=phone TX, SBU2=host TX). Use Google's open-source **USB-Cereal**
  adapter (`github.com/google/usb-cereal`) or a DIY 1.8 V FTDI on SBU1/SBU2. (Chromebook SuzyQ is NOT
  directly usable — it routes SBU to a USB hub, not raw UART.)

## 5. The halium-gki tooling (how a port is built)

Cloned: `halium-gki/` (the halium-13 generic port) and `research/repos/build-tools/`
(`halium-generic-adaptation-build-tools`).

- **Build:** `./build.sh` → clones build-tools → `build-kernel.sh` (plain `make O=$OUT $defconfig` +
  `make` + `modules_install`, clang/LLVM) → `make-bootimage.sh` → outputs `boot.img`,
  `vendor_boot.img`, (`init_boot.img` if enabled), `dtbo.img`, plus a device rootfs tarball. CI
  (`gsi-port-ci.yml`) then builds `system.img`/`rootfs.img` from a UT OTA (focal/20.04 arm64).
- **`make-bootimage.sh` key behaviors:**
  - Header v4: builds `boot.img` (kernel [+ ramdisk if no init_boot]) and `vendor_boot.img`
    (vendor_ramdisk + `--vendor_cmdline` + optional `--vendor_bootconfig`).
  - **Module packing:** reads `vendor-ramdisk-overlay/lib/modules/modules.load`, resolves deps from
    the freshly built kernel's modules, copies them + rewrites `modules.dep` into the vendor_boot
    ramdisk (GKI `/lib/modules/*.ko` flat layout). **This is the mechanism to ship GS101 early-boot
    modules** — but it requires the kernel build to actually *produce* those modules.
  - AVB: `avbtool add_hash_footer` per image; can `append_vbmeta`.
- **`deviceinfo` fields that matter for bluejay** (from `deviceinfo.sample` + dump):
  - `deviceinfo_bootimg_header_version="4"`, `ramdisk_compression="lz4"`, `kernel_image_name="Image.lz4"`
  - `deviceinfo_bootimg_has_init_boot_partition="false"` ← **override** (generic tree has it `true`!)
  - `deviceinfo_bootimg_has_vendor_kernel_boot_partition="false"`
  - `deviceinfo_kernel_vendor_cmdline="… systempart=/dev/mapper/system"` (+ serial bits)
  - `deviceinfo_kernel_disable_modules="false"` (we need modules), and a `vendor-ramdisk-overlay/`
  - `deviceinfo_halium_version="13"`, rootfs release focal (20.04) or 24.04
- **The halium-13 initramfs** (`halium-gki/ramdisk-overlay/scripts/halium`, from the `dynparts`
  release) already: parses `super` (`parse-android-dynparts /dev/disk/by-partlabel/super | sh` +
  `dmsetup`), handles A/B slot suffix, GKI 2.0 `bootconfig`/`force_normal_boot`, multiple rootfs
  layouts (incl. rootfs-in-`system`-partition = phh's approach), and a configfs telnet debug gadget
  on **192.168.2.15:23**.

## 6. Kernel & modules — the central challenge

GS101 = **GKI core kernel + a large set of EXTERNAL vendor modules**. From the cloned LineageOS
`android_kernel_google_gs101` (branch **lineage-20** = Android 13, in
`research/references/lineage-gs101-kernel/`):

- Board config: `arch/arm64/configs/slider_gki.fragment` (178 lines: `CONFIG_SOC_GS101=y`,
  `CONFIG_BOARD_SLIDER=y`, Exynos UFS/clk/pinctrl/PMU as **modules**, Samsung dma-buf heaps, etc.),
  merged onto `gki_defconfig`. ("slider" = the gs101 board family incl. bluejay.)
- **External modules** (`Makefile.ext_modules.slider`, from a separate `../google-modules` tree):
  `display/samsung`, `touch/common` + `touch/fts/ftm5` + `touch/sec`, `wlan/bcmdhd4389`,
  `bluetooth/broadcom`, `gpu/mali_kbase` + `gpu/mali_pixel`, `aoc` (+alsa/usb), `bms`, `nfc`, `lwis`
  (camera), `edgetpu/abrolhos`, `video/gchips`, `amplifiers/*`, `uwb`. These produce the ~100 `.ko` in
  stock `vendor_dlkm` (boot set lists 30 incl. `panel-samsung-s6e3fc3-p10.ko`, `ftm5.ko`,
  `bcmdhd4389.ko`).
- The official build uses **Kleaf/Bazel + `build.config.slider`** (not plain make). The halium
  build-tools use plain `make`. **This mismatch is the core build problem.**

**Two module strategies (the key engineering fork):**
- **(A) Generic GKI kernel + reuse STOCK vendor modules.** Build only `kernel-android-common`
  (android13-5.10-halium) + `halium.config`; keep stock `vendor_boot`/`vendor_dlkm`. *Risk:* stock
  modules check **vermagic + KMI**; they load only if our kernel's release string/KMI matches Google's
  exactly. GKI's stable KMI helps, but vermagic mismatch typically blocks loading. This is the chat's
  "slightly broken module loading."
- **(B) Build the full gs101 device kernel + its modules.** Use LineageOS lineage-20 gs101 +
  `google-modules`, add `halium.config`. *Pro:* modules match the kernel. *Con:* must reproduce
  Google's Kleaf/ext-modules build (heavy), or coax it into the halium plain-`make` flow by listing
  fragments (`make gki_defconfig slider_gki.fragment halium.config`) **and** separately building the
  ext modules — non-trivial.

`halium.config` fragment (11 lines, the Halium kernel needs): `CONFIG_PID_NS`, `CONFIG_USER_NS`,
`CONFIG_VT`, `CONFIG_NULL_TTY`, `CONFIG_DEVTMPFS`, `CONFIG_LTO_CLANG_THIN`, `CONFIG_BT_HCIVHCI`
(bluebinder), `# CONFIG_USB_DUMMY_HCD is not set`.

## 7. Candidate bases & where they live (inventory)

Already cloned/pulled into the project:
| Path | What |
|---|---|
| `halium-gki/` | halium-13 generic GKI port template (fork point) |
| `research/repos/build-tools/` | halium-generic-adaptation-build-tools (build system) |
| `research/repos/initramfs-tools-halium/` | dynparts ramdisk source |
| `research/repos/kernel-halium.config`, `kernel-gki_defconfig` | the GKI + Halium kernel fragments |
| `research/references/lineage-gs101-kernel/` | **LineageOS gs101 kernel, lineage-20 (A13), 1.4 GB** |
| `research/bluejay-fw/` | bluejay A13 fstab, modules.load, cmdline, board-info, all_files.txt |

Not cloned (referenced; pull when needed):
- `google-modules` GS101 external module tree (needed for strategy B; comes via the LineageOS kernel
  manifest / `github.com/LineageOS android_kernel_google_gs101` manifest, or Google `kernel/gs`).
- `github.com/gs101-mainline/{linux,firmware-gs101}` — mainline fork (Path B / DT reference); has
  `gs101-bluejay.dts` on branches `bluejay-dts`, `gs101-7.0`, `gs101-6.18`.
- `github.com/GrapheneOS/device_google_bluejay-kernels_6.1` — prebuilt 6.1 GKI kernels.
- `droidian-devices/{adaptation-google-sargo,linux-android-google-sargo,android-system-google-sargo-bin}`
  — Pixel 3a Droidian adaptation = **structural template** for a `bluejay` adaptation.
- LineageOS 20/21 `android_device_google_bluejay` — Android-side device tree (cmdline, AVB, board).

## 8. Open questions / risks to resolve in the plan

1. **Module compatibility (biggest risk):** does a self-built GKI kernel load stock GS101 vendor
   modules (vermagic/KMI)? If not, we must build the full gs101 kernel + google-modules (strategy B).
   → First experiment: build generic GKI, try loading stock `vendor_dlkm` modules over serial.
2. **Build-system mismatch:** halium plain-`make` vs gs101 Kleaf. Can we build lineage-20 gs101 +
   ext modules with plain make + fragment merge, or do we run Google's `build/build.sh`/Kleaf and feed
   artifacts (`Image.lz4`, `*.ko`, `Module.symvers`) into the halium boot-image step?
3. **Display bring-up:** Halium uses HWComposer via libhybris (HWC2). Needs the Samsung display
   module loaded + the Android display HAL from the VNDK-33 GSI vendor. Gabriel never got display on
   pmOS (different, non-Android-HAL approach) — Halium's Android-container path is actually more likely
   to light the panel *if* modules load and the GSI vendor HAL matches.
4. **rootfs placement:** use the `partition` layout (Halium rootfs into the `system` logical partition
   via fastbootd, Android `system.img` nested) vs `halium` layout (rootfs.img+system.img on userdata,
   avoiding FBE userdata). The dynparts ramdisk supports both.
5. **GSI source:** which VNDK-33 Halium/UT `system.img` (UBports focal android9plus arm64) and whether
   it boots against bluejay's stock vendor.
6. **vbmeta specifics:** confirm `vbmeta`/`vbmeta_system`/`vbmeta_vendor` flag requirements on real HW
   via `fastboot getvar all`.

## 9. Readiness

We have: the device's exact partition/boot/cmdline/module/AVB facts, the build toolchain and ramdisk
(already dynamic-partition aware), the target firmware/VNDK (A13/33), the candidate kernel source
(lineage-20 gs101, cloned), a structural adaptation template (Droidian sargo), debugging access
(serial + telnet), and the two viable kernel/module strategies with their risks. This is sufficient to
write a detailed, step-by-step porting plan.
