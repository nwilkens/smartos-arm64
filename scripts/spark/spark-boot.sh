#!/bin/bash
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

# Write the build host's current image to the Spark's USB stick, add loader
# settings, boot it once, and save the SMMU lines of the boot log.
#
# usage: spark-boot.sh NAME ['loader_var="value"' ...]
#
# The SMMU for the GPU is enabled with stage 1 and ATS unless loader settings
# given here override them.  The illumos image makes a new SSH host key on
# every boot, so host key checking is off for it.

set -o pipefail
. "$(dirname "$0")/spark.conf" || exit 1
N="${1:?usage: spark-boot.sh NAME [loader settings]}"
shift
mkdir -p "$LOG_DIR"

O=(-o BatchMode=yes -o ConnectTimeout=6 -o StrictHostKeyChecking=no
    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -i "$SPARK_KEY")
LINUX="$SPARK_LINUX_USER@$SPARK_HOST"
ILLUMOS="root@$SPARK_HOST"

CONF='spark_wdt="900"\nsmmu_enable="1"\nsmmu_enable_only="0x13000000"\n'
CONF="${CONF}smmu_stage1=\"f/1/0/0\"\nsmmu_ats=\"1\"\n"
for l in "$@"; do
	CONF="$CONF$l\n"
done

# Get back to the installed Linux.
for i in $(seq 1 40); do
	ssh "${O[@]}" "$LINUX" uname -s 2>/dev/null | grep -q Linux && break
	ssh "${O[@]}" "$ILLUMOS" reboot 2>/dev/null
	sleep 10
done
ssh "${O[@]}" "$LINUX" uname -s 2>/dev/null | grep -q Linux ||
    { echo "the Spark's Linux is not reachable"; exit 1; }

ssh "${O[@]}" "$LINUX" "lsblk -dn -o VENDOR $USB_DEV | grep -q $USB_VENDOR" ||
    { echo "$USB_DEV is not the $USB_VENDOR stick; not writing"; exit 1; }
scp -q "${O[@]}" "$(dirname "$0")/sparse-write.py" "$LINUX:/tmp/" || exit 1

ssh -o BatchMode=yes -i "$BUILD_KEY" "$BUILD_HOST" "gzip -1 -c $BUILD_IMAGE" |
    ssh "${O[@]}" "$LINUX" "gunzip -c | sudo -n python3 /tmp/sparse-write.py $USB_DEV &&
    sync && sudo -n partprobe $USB_DEV 2>/dev/null; sleep 2;
    sudo -n mkdir -p $USB_MNT && sudo -n mount ${USB_DEV}1 $USB_MNT &&
    printf '$CONF' | sudo -n tee -a $USB_MNT/boot/conf.d/00-aarch64-defaults.conf >/dev/null &&
    sudo -n umount $USB_MNT && sync &&
    sudo -n efibootmgr -n $USB_BOOT_ENTRY >/dev/null && (sudo -n systemctl reboot &)" ||
    { echo "writing the image failed"; exit 1; }

for i in $(seq 1 60); do
	ssh "${O[@]}" "$ILLUMOS" uname -s 2>/dev/null | grep -q SunOS && break
	sleep 8
done
ssh "${O[@]}" "$ILLUMOS" uname -s 2>/dev/null | grep -q SunOS ||
    { echo "illumos did not come up; a panic shows only on the display"; exit 1; }
sleep 20

# Known and harmless: no CPPC speed table, an NVMe feature the drive lacks,
# and ipsecalgs, which this image cannot run.
ssh "${O[@]}" "$ILLUMOS" 'egrep "smmu|WARNING|panic" /var/adm/messages |
    egrep -v "cppc|host behavior feature|ipsecalgs" |
    sed -e "s/  */ /g" -e "s/^.*\] //"; uptime; dladm show-phys -o link,state,speed' |
    tee "$LOG_DIR/boot-$N.txt"
