# Stock module KMI manifest

`stock-module-versions.tsv` lists, for each of the 318 stock modules of
Android 17 CP2A.260705.006 (`vendor_boot` first-stage modules and
`vendor_dlkm`), the symbols it imports with their CRCs (`__versions`), the
symbols it exports with their CRCs (`__crc_*`), and undefined symbols without
a version entry. The kernel must provide every import with the same CRC, or
the stock modules fail to load.

Check a kernel build without the factory image:

    tools/kmi-check.py workdir/downloads/KERNEL_OBJ/Module.symvers kmi/stock-module-versions.tsv

Expected: `missing: 0; crc mismatches: 0`. Any kernel patch that changes a
struct or an exported function seen by a stock module shows up here as a
mismatch; additions that stock modules never see do not.

Regenerate only when the stock firmware changes. Extract the `.ko` files from
the factory image's `vendor_boot.img` ramdisk and `vendor_dlkm.img`, then:

    tools/kmi-check.py --dump kmi/stock-module-versions.tsv VENDOR_DLKM_DIR VENDOR_BOOT_RAMDISK_DIR

When a module name exists in both, the first directory wins.
