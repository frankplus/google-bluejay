#!/usr/bin/env python3
"""Dump Android logical-partition (super) metadata, every metadata slot.

usage: lpdump.py <super image or its first few MiB> [--dmsetup SLOT]
--dmsetup prints the dmsetup tables of one metadata slot (0 = _a, 1 = _b)
in the format parse-android-dynparts uses.
"""
import struct
import sys

LP_GEOMETRY_MAGIC = 0x616c4467
LP_HEADER_MAGIC = 0x414C5030
GEOMETRY_OFF = 4096
GEOMETRY_SIZE = 4096


def cstr(b):
    return b.split(b'\0', 1)[0].decode()


def read_slot(data, geo, slot):
    max_size, slots = geo['metadata_max_size'], geo['metadata_slot_count']
    off = GEOMETRY_OFF + 2 * GEOMETRY_SIZE + slot * max_size
    magic, major, minor, hsize = struct.unpack_from('<IHHI', data, off)
    if magic != LP_HEADER_MAGIC:
        return None
    tables_size, = struct.unpack_from('<I', data, off + 44)
    descs = struct.unpack_from('<12I', data, off + 80)
    flags = struct.unpack_from('<I', data, off + 128)[0] if hsize >= 132 else 0
    t = off + hsize

    def table(i):
        o, n, sz = descs[3 * i:3 * i + 3]
        return [data[t + o + k * sz:t + o + (k + 1) * sz] for k in range(n)]

    parts = []
    for e in table(0):
        name = cstr(e[:36])
        attrs, first, num, group = struct.unpack_from('<IIII', e, 36)
        parts.append(dict(name=name, attrs=attrs, first=first, num=num, group=group))
    extents = [struct.unpack_from('<QIQI', e) for e in table(1)]
    groups = [(cstr(e[:36]),) + struct.unpack_from('<IQ', e, 36) for e in table(2)]
    devs = []
    for e in table(3):
        first_sector, align, align_off, size = struct.unpack_from('<QIIQ', e)
        devs.append(dict(name=cstr(e[24:60]), first=first_sector, size=size))
    return dict(version=(major, minor), flags=flags, parts=parts, extents=extents,
                groups=groups, devs=devs)


def main():
    data = open(sys.argv[1], 'rb').read()
    magic, ssize = struct.unpack_from('<II', data, GEOMETRY_OFF)
    if magic != LP_GEOMETRY_MAGIC:
        sys.exit('no LP geometry')
    max_size, slots, lbs = struct.unpack_from('<III', data, GEOMETRY_OFF + 40)
    geo = dict(metadata_max_size=max_size, metadata_slot_count=slots, logical_block_size=lbs)
    if '--dmsetup' in sys.argv:
        md = read_slot(data, geo, int(sys.argv[sys.argv.index('--dmsetup') + 1]))
        for p in md['parts']:
            if not p['num']:
                continue
            print(f"dmsetup create {p['name']} <<EOF")
            pos = 0
            for n, ttype, tdata, src in md['extents'][p['first']:p['first'] + p['num']]:
                if ttype == 0:
                    print(f"{pos} {n} linear /dev/disk/by-partlabel/super {tdata}")
                else:
                    print(f"{pos} {n} zero")
                pos += n
            print('EOF')
        return
    print(f'geometry: metadata_max_size={max_size} slots={slots} block={lbs}')
    for s in range(slots):
        md = read_slot(data, geo, s)
        if not md:
            print(f'slot {s}: no metadata')
            continue
        print(f"slot {s}: v{md['version'][0]}.{md['version'][1]} flags=0x{md['flags']:x} "
              f"devs={[(d['name'], d['size']) for d in md['devs']]}")
        for g in md['groups']:
            print(f'  group {g[0]} flags={g[1]} max={g[2] / 2**30:.3f} GiB')
        for p in md['parts']:
            sectors = sum(e[0] for e in md['extents'][p['first']:p['first'] + p['num']])
            print(f"  {p['name']:24s} group={md['groups'][p['group']][0]:22s} attrs=0x{p['attrs']:x} "
                  f"extents={p['num']:3d} size={sectors * 512 / 2**20:9.1f} MiB")


if __name__ == '__main__':
    main()
