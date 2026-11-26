#!/usr/bin/env python3
"""Add libraries to the provideLibs list of a linker.config.pb.

usage: linker-config-provide.py <in.pb> <out.pb> <lib.so>...

linker.config.pb is a protobuf LinkerConfig; field 3 is provideLibs and field 4
requireLibs. linkerconfig links an APEX's requireNativeLibs to the system
namespace only if /system/etc/linker.config.pb provides them. Appending a
field-3 entry is a valid protobuf edit, so no protobuf tooling is needed.
"""
import sys


def field3(name):
    b = name.encode()
    assert len(b) < 128
    return bytes([0x1a, len(b)]) + b


src, dst, libs = sys.argv[1], sys.argv[2], sys.argv[3:]
data = open(src, 'rb').read()
for lib in libs:
    if field3(lib) not in data:
        data += field3(lib)
open(dst, 'wb').write(data)
