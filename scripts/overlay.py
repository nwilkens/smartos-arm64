#!/usr/bin/python3
#
# This file and its contents are supplied under the terms of the
# Common Development and Distribution License ("CDDL"), version 1.0.
# You may only use this file in accordance with the terms of version
# 1.0 of the CDDL.
#
# A full copy of the text of the CDDL should have accompanied this
# source.  A copy of the CDDL is also available via the Internet at
# http://www.illumos.org/license/CDDL.
#

#
# Copyright 2026 Edgecast Cloud LLC.
#

#
# Copy parts of a proto area over a mounted root image.  Run as root.
#
#	overlay.py <proto> <root> <dir>...
#
# A file that already exists in the image keeps the image's owner, group and
# mode, which the packaging system set.  A new file is owned by root, with
# group sys under kernel/ and platform/ and bin elsewhere, and the proto
# area's mode.  Paths matching SKIP are left as the image has them.
#
import grp, os, shutil, stat, sys

SKIP = (
    # These assume smartos-live's image layout (/usr.lgz, the zones pool
    # holding /var and /opt, /usbkey/config) or pull in services that
    # smartos-live delivers.  The image keeps the manifests and methods its
    # SMF repository was seeded from.
    'lib/svc/manifest',
    'lib/svc/method',
    'lib/svc/share',
)

def skipped(rel):
    return any(rel == s or rel.startswith(s + '/') for s in SKIP)

def main():
    proto, root = sys.argv[1], sys.argv[2]
    gsys, gbin = grp.getgrnam('sys').gr_gid, grp.getgrnam('bin').gr_gid
    links = {}
    n = new = 0
    for top in sys.argv[3:]:
        for dirpath, dirnames, filenames in os.walk(os.path.join(proto, top)):
            rel = os.path.relpath(dirpath, proto)
            if skipped(rel):
                dirnames[:] = []
                continue
            newgid = gsys if top in ('kernel', 'platform') else gbin
            dst = os.path.join(root, rel)
            if not os.path.lexists(dst):
                st = os.lstat(dirpath)
                os.mkdir(dst)
                os.chown(dst, 0, newgid)
                os.chmod(dst, stat.S_IMODE(st.st_mode))
            for name in filenames + [d for d in dirnames
              if os.path.islink(os.path.join(dirpath, d))]:
                src = os.path.join(dirpath, name)
                if skipped(os.path.join(rel, name)):
                    continue
                out = os.path.join(dst, name)
                st = os.lstat(src)
                old = os.lstat(out) if os.path.lexists(out) else None
                if old is not None:
                    if stat.S_ISDIR(old.st_mode):
                        sys.exit('%s: directory in the image' % out)
                    os.unlink(out)
                else:
                    new += 1
                key = (st.st_dev, st.st_ino)
                if stat.S_ISLNK(st.st_mode):
                    os.symlink(os.readlink(src), out)
                    os.lchown(out, 0, 0)
                elif st.st_nlink > 1 and key in links:
                    os.link(links[key], out)
                else:
                    shutil.copyfile(src, out)
                    os.utime(out, (st.st_atime, st.st_mtime))
                    if old is not None and stat.S_ISREG(old.st_mode):
                        os.chown(out, old.st_uid, old.st_gid)
                        os.chmod(out, stat.S_IMODE(old.st_mode))
                    else:
                        os.chown(out, 0, newgid)
                        os.chmod(out, stat.S_IMODE(st.st_mode))
                    links[key] = out
                n += 1
            dirnames[:] = [d for d in dirnames
              if not os.path.islink(os.path.join(dirpath, d))]
    print('overlay: %d files, %d new to the image' % (n, new))

main()
