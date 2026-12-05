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

# On the Spark booted by spark-boot.sh: install the NVIDIA modules and
# firmware, attach the GPU, open and close it, load nvidia_modeset and
# nvidia_uvm, then run nvsmi and the UVM self-tests.
#
# usage: spark-gpu-test.sh NAME
#
# UVM's self-tests are enabled for this boot only.  While they are enabled,
# only a process with sys_config can use UVM at all.

set -o pipefail
. "$(dirname "$0")/spark.conf" || exit 1
N="${1:?usage: spark-gpu-test.sh NAME}"
mkdir -p "$LOG_DIR"

O=(-o BatchMode=yes -o ConnectTimeout=6 -o StrictHostKeyChecking=no
    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -i "$SPARK_KEY")
ILLUMOS="root@$SPARK_HOST"
FWDIR=/kernel/firmware/nvidia/$NV_VERSION

ssh "${O[@]}" "$ILLUMOS" "mkdir -p /tmp/nv $FWDIR" ||
    { echo "illumos is not reachable"; exit 1; }
scp -q "${O[@]}" "$NV_DIR"/nvidia "$NV_DIR"/nvidia_modeset "$NV_DIR"/nvidia_uvm \
    "$NV_DIR"/nvidia_i2c "$NV_DIR"/*.conf "$NV_DIR"/devlink.tab \
    "$NV_TOOLS_DIR"/nvsmi "$NV_TOOLS_DIR"/uvmtest "$ILLUMOS:/tmp/nv/" || exit 1
scp -q "${O[@]}" "$NV_FW_DIR"/*.bin "$ILLUMOS:$FWDIR/" || exit 1

ssh "${O[@]}" "$ILLUMOS" 'cd /tmp/nv &&
cp nvidia nvidia_modeset nvidia_uvm nvidia_i2c /kernel/drv/aarch64/ &&
cp *.conf /kernel/drv/ && chmod 755 /kernel/drv/aarch64/nvidia* nvsmi uvmtest &&
cat devlink.tab >> /etc/devlink.tab || exit 1
add_drv -m "* 0600 root sys" -i "\"pciex10de,2e12\"" nvidia; echo "attach: rc=$?"
grep -h "remapped by an IOMMU" /var/adm/messages | tail -1 | sed -e "s/^.*\] //"
for i in 1 2 3; do
	(sleep 1 < /dev/nvidia0) && echo "open/close $i: ok"
done
echo "uvm_enable_builtin_tests=1;" >> /kernel/drv/nvidia_uvm.conf
add_drv -m "* 0600 root sys" nvidia_modeset
add_drv -m "* 0600 root sys" nvidia_uvm
echo "== nvsmi"; ./nvsmi
echo "== uvmtest"; ./uvmtest --all-safe | grep -v UUID
echo "== kernel warnings"
egrep "WARNING|panic|Xid" /var/adm/messages |
    egrep -v "cppc|host behavior feature|ipsecalgs" |
    sed -e "s/^.*\] //" | tail -10
echo "== SMMU events: $(egrep -c "smmu1: event|queue error" /var/adm/messages)"
kstat -p smmu:1 | egrep "stream_100:(binds|unbinds|maps|invalidation_max)"' |
    tee "$LOG_DIR/gpu-$N.txt"
