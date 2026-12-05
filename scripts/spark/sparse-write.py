#!/usr/bin/env python3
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

# Write a raw image from stdin to a device, skipping chunks that are all zero.
# usage: sparse-write.py DEVICE < image
import os
import sys

CHUNK = 4 << 20
dev = sys.argv[1]
zero = bytes(CHUNK)
fd = os.open(dev, os.O_WRONLY)
off = wrote = 0
src = sys.stdin.buffer
while True:
    buf = src.read(CHUNK)
    if not buf:
        break
    if buf != zero[:len(buf)]:
        os.pwrite(fd, buf, off)
        wrote += len(buf)
    off += len(buf)
os.fsync(fd)
os.close(fd)
print("image bytes", off, "written", wrote)
