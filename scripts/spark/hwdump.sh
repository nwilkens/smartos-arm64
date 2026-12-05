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

# A read-only hardware inventory, for preparing drivers for a machine that
# is not at hand.  Run as root on the machine's own Linux.  The output holds
# the unit's serial numbers and MAC addresses; remove them before sharing if
# that matters.

d=hwdump-$(date +%Y%m%d)
mkdir -p "$d/acpi" && cd "$d" || exit 1
(cd acpi && acpidump -b 2>/dev/null) ||
    cp /sys/firmware/acpi/tables/[A-Z]* acpi/ 2>/dev/null
lspci -vvnn > lspci-vvnn.txt 2>&1
lspci -tv > lspci-tree.txt 2>&1
dmesg > dmesg.txt 2>&1
lsmod > lsmod.txt 2>&1
cat /proc/iomem > iomem.txt
cat /proc/interrupts > interrupts.txt
cat /proc/cmdline > cmdline.txt
cat /proc/cpuinfo > cpuinfo.txt
lscpu > lscpu.txt 2>&1
for g in /sys/kernel/iommu_groups/*; do
	echo "== $g: $(ls $g/devices | tr '\n' ' ')"
	cat "$g/reserved_regions"
done > iommu-groups.txt 2>&1
dmidecode > dmidecode.txt 2>&1
lsusb -t > lsusb.txt 2>&1
for i in /sys/class/net/*; do
	ethtool -i "$(basename $i)"
	echo
done > ethtool.txt 2>&1
efibootmgr -v > efibootmgr.txt 2>&1
mokutil --sb-state > secureboot.txt 2>&1
nvidia-smi -q > nvidia-smi.txt 2>&1
fwupdmgr get-devices > fwupd.txt 2>&1
cd .. && tar czf "$d.tar.gz" "$d" && echo "wrote $d.tar.gz"
