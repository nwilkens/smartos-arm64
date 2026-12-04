#!/bin/sh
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

# Spark-like: UEFI + ACPI, GICv3 + ITS, kernel entered at EL2, NVMe on PCIe.
cd /build/qemu-acpi
exec /opt/ooce/bin/qemu-system-aarch64 -nographic   -machine virt,gic-version=3,its=on,virtualization=on,acpi=on   -accel tcg,thread=multi -cpu ${CPU:-max} -smp ${NCPU:-4} -m ${MEM:-8g}   -drive if=pflash,format=raw,readonly=on,file=code.fd   -drive if=pflash,format=raw,file=vars.fd   -drive file=/build/arm64-gate/qemu-setup/illumos-disk.img,format=raw,id=hd0,if=none   -device nvme,drive=hd0,serial=spark0   -netdev user,id=net0 -device virtio-net-pci,netdev=net0   -serial mon:stdio "$@"
