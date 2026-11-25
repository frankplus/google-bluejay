#!/usr/bin/env python3
"""Host-side KMI gate: can our kernel load the stock prebuilt modules?

For every stock .ko, compare each imported symbol CRC (__versions) with the
CRC exported by our kernel (Module.symvers) or by another stock module
(__crc_* symbols in __kcrctab*). Also flag undefined symbols that nobody
exports.

usage: kmi-check.py Module.symvers MODULE_DIR [MODULE_DIR...]
exit status: 0 if zero missing and zero mismatched.
"""
import os
import struct
import sys


def read_elf(path):
    data = open(path, 'rb').read()
    if data[:4] != b'\x7fELF' or data[4] != 2 or data[5] != 1:
        raise ValueError(f'{path}: not ELF64 LE')
    e_shoff, = struct.unpack_from('<Q', data, 0x28)
    e_shentsize, e_shnum, e_shstrndx = struct.unpack_from('<HHH', data, 0x3A)
    secs = []
    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        name, typ, flags, addr, offset, size, link, info, align, entsize = \
            struct.unpack_from('<IIQQQQIIQQ', data, off)
        secs.append(dict(name=name, type=typ, offset=offset, size=size,
                         link=link, entsize=entsize))
    shstr = secs[e_shstrndx]

    def cstr(base, off):
        end = data.index(b'\0', base + off)
        return data[base + off:end].decode()

    for s in secs:
        s['name'] = cstr(shstr['offset'], s['name'])
    return data, secs, cstr


def parse_module(path):
    data, secs, cstr = read_elf(path)
    imports = {}
    exports = {}
    undef = set()
    byname = {s['name']: s for s in secs}
    v = byname.get('__versions')
    if v:
        for off in range(v['offset'], v['offset'] + v['size'], 64):
            crc, = struct.unpack_from('<Q', data, off)
            name = data[off + 8:off + 64].split(b'\0', 1)[0].decode()
            imports[name] = crc & 0xffffffff
    for s in secs:
        if s['type'] != 2:  # SHT_SYMTAB
            continue
        strtab = secs[s['link']]
        for off in range(s['offset'], s['offset'] + s['size'], 24):
            st_name, st_info, st_other, st_shndx, st_value, st_size = \
                struct.unpack_from('<IBBHQQ', data, off)
            name = cstr(strtab['offset'], st_name)
            if not name:
                continue
            if st_shndx == 0 and (st_info >> 4) in (1, 2):  # GLOBAL/WEAK UND
                undef.add(name)
            elif name.startswith('__crc_') and 0 < st_shndx < len(secs):
                sec = secs[st_shndx]
                crc, = struct.unpack_from('<I', data, sec['offset'] + st_value)
                exports[name[6:]] = crc
    return imports, exports, undef


def main():
    symvers, dirs = sys.argv[1], sys.argv[2:]
    kernel = {}
    for line in open(symvers):
        f = line.rstrip('\n').split('\t')
        kernel[f[1]] = (int(f[0], 16), f[2])
    mods = {}
    for d in dirs:
        for root, _, files in os.walk(d):
            for fn in files:
                if fn.endswith('.ko'):
                    p = os.path.join(root, fn)
                    mods.setdefault(fn, p)
    parsed = {fn: parse_module(p) for fn, p in sorted(mods.items())}
    modexp = {}
    for fn, (_, exp, _) in parsed.items():
        for sym, crc in exp.items():
            modexp.setdefault(sym, (crc, fn))

    missing, mismatch = [], []
    for fn, (imp, _, undef) in parsed.items():
        for sym in sorted(set(imp) | undef):
            want = imp.get(sym)
            if sym in kernel:
                have, prov = kernel[sym]
            elif sym in modexp:
                have, prov = modexp[sym]
            else:
                missing.append((fn, sym))
                continue
            if want is not None and want != have:
                mismatch.append((fn, sym, want, have, prov))

    print(f'modules checked: {len(parsed)}; kernel exports: {len(kernel)}; '
          f'module exports: {len(modexp)}')
    print(f'missing: {len(missing)}; crc mismatches: {len(mismatch)}')
    for fn, sym in missing:
        print(f'MISSING  {fn}: {sym}')
    for fn, sym, want, have, prov in mismatch:
        print(f'MISMATCH {fn}: {sym} want 0x{want:08x} have 0x{have:08x} ({prov})')
    return 1 if missing or mismatch else 0


if __name__ == '__main__':
    sys.exit(main())
