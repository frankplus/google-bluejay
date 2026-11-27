#!/usr/bin/env python3
"""Install .deb packages into an unpacked arm64 rootfs without running dpkg in it.

usage: install-debs.py <rootfs-dir> <pkg.deb>...

For packages with no maintainer scripts that matter (shared libraries and
plugins, like packages/radio16): drop the files of the installed version,
unpack the new one, and update /var/lib/dpkg/{status,info}. Run it under the
same fakeroot session as the image build so the files are owned by root.
"""
import os
import subprocess
import sys
import tarfile
import tempfile

root, debs = sys.argv[1], sys.argv[2:]
dpkg = os.path.join(root, 'var/lib/dpkg')


def control(deb):
    out = subprocess.run(['dpkg-deb', '-f', deb], check=True, capture_output=True, text=True).stdout
    return out.rstrip('\n')


def field(stanza, name):
    for line in stanza.splitlines():
        if line.startswith(name + ':'):
            return line.split(':', 1)[1].strip()
    return None


def paths(deb):
    p = subprocess.run(['dpkg-deb', '--fsys-tarfile', deb], check=True, capture_output=True)
    with tempfile.TemporaryFile() as f:
        f.write(p.stdout)
        f.seek(0)
        with tarfile.open(fileobj=f) as t:
            names = ['/' + m.name.lstrip('./') for m in t.getmembers()]
    return [n.rstrip('/') or '/.' for n in names]


status_path = os.path.join(dpkg, 'status')
stanzas = open(status_path).read().strip('\n').split('\n\n')

for deb in debs:
    ctl = control(deb)
    pkg, arch = field(ctl, 'Package'), field(ctl, 'Architecture')
    infoname = f'{pkg}:{arch}' if field(ctl, 'Multi-Arch') == 'same' else pkg
    listf = os.path.join(dpkg, 'info', infoname + '.list')
    new = paths(deb)
    if os.path.exists(listf):
        for old in open(listf).read().split('\n'):
            p = os.path.join(root, old.lstrip('/'))
            if old and old not in new and (os.path.islink(p) or os.path.isfile(p)):
                os.unlink(p)
    subprocess.run(['dpkg-deb', '-x', deb, root], check=True)
    with tempfile.TemporaryDirectory() as c:
        subprocess.run(['dpkg-deb', '-e', deb, c], check=True)
        md5 = os.path.join(c, 'md5sums')
        if os.path.exists(md5):
            with open(os.path.join(dpkg, 'info', infoname + '.md5sums'), 'w') as f:
                f.write(open(md5).read())
    with open(listf, 'w') as f:
        f.write('\n'.join(new) + '\n')
    lines = ctl.splitlines()
    entry = '\n'.join([lines[0], 'Status: install ok installed'] + lines[1:])
    stanzas = [s for s in stanzas
               if not (field(s, 'Package') == pkg and field(s, 'Architecture') in (arch, 'all'))]
    stanzas.append(entry)
    print(f'installed {pkg} {field(ctl, "Version")}')

# dpkg keeps the database sorted by package name
stanzas.sort(key=lambda s: (field(s, 'Package'), field(s, 'Architecture') or ''))
with open(status_path, 'w') as f:
    f.write('\n\n'.join(stanzas) + '\n')
