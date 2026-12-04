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

#
# Cross-build the NVIDIA illumos kernel modules for aarch64 from the checkout
# in $SRC (branch aarch64), check them against the aarch64 kernel in the
# illumos proto area, and collect the result in $TOP/out/aarch64.
#
# Nothing is built inside or written to the illumos tree or the cross
# toolchain.  Usage: build-aarch64.sh [-k]   (-k keeps existing objects)
#
set -euo pipefail
export PATH=/usr/gnu/bin:/usr/bin:/usr/sbin:/sbin

TOP=${TOP:-/build/nvidia-illumos}
SRC=${SRC:-$TOP/src}
GATE=${GATE:-/build/joyent-arm64/illumos-joyent}
CROSS=${CROSS:-/build/arm64-gate/build/cross/bin/aarch64-unknown-solaris2.11-}
KMOD_LD=${KMOD_LD:-$GATE/usr/src/tools/proto/root_i386-nd/opt/onbld/bin/amd64/ld}
PROTO=${PROTO:-$GATE/proto/root_aarch64}
JOBS=${JOBS:-8}
OUT=$TOP/out/aarch64
FW=$TOP/out/firmware/nvidia
KOUT=$SRC/kernel-illumos/_out/SunOS_aarch64

export TMPDIR=$TOP/tmp
mkdir -p "$TMPDIR" "$TOP/logs"

VERSION=$(awk '$1 == "NVIDIA_VERSION" { print $3 }' "$SRC/version.mk")

if [ "${1:-}" != -k ]; then
	rm -rf "$SRC/src/nvidia/_out/SunOS_aarch64" \
	    "$SRC/src/nvidia-modeset/_out/SunOS_aarch64" "$KOUT"
fi

# The RM objects embed a build date; the commit date keeps them reproducible.
STAMP=$(git -C "$SRC" log -1 --format=%ct)

gmake -C "$SRC" -j"$JOBS" modules \
    TARGET_OS=SunOS TARGET_ARCH=aarch64 \
    CC="${CROSS}gcc" CXX="${CROSS}g++" LD="${CROSS}ld" \
    OBJCOPY="${CROSS}objcopy" AR="${CROSS}ar" STRIP="${CROSS}strip" \
    KMOD_LD="$KMOD_LD" ILLUMOS_SRC="$GATE" ILLUMOS_PROTO="$PROTO" \
    CTFCONVERT= NV_BUILD_USER=build NV_BUILD_HOST=arm64-build \
    DATE="date -u -d @$STAMP" > "$TOP/logs/build-aarch64.log" 2>&1 || {
	echo "build failed; see $TOP/logs/build-aarch64.log" >&2
	grep -E "error|Error" "$TOP/logs/build-aarch64.log" | cut -c1-240 |
	    head -20 >&2
	exit 1
}

rm -rf "$OUT"
mkdir -p "$OUT"
for m in nvidia nvidia_modeset nvidia_i2c nvidia_uvm; do
	cp "$KOUT/$m.kmod" "$OUT/$m"
done
cp "$SRC/kernel-illumos/nvidia/nvidia.conf" \
    "$SRC/kernel-illumos/nvidia-modeset/nvidia_modeset.conf" \
    "$SRC/kernel-illumos/nvidia-i2c/nvidia_i2c.conf" \
    "$SRC/kernel-illumos/nvidia-uvm/nvidia_uvm.conf" \
    "$SRC/kernel-illumos/devlink.tab" "$KOUT/nvidia.aliases" "$OUT/"

bash "$TOP/verify.sh" "$OUT" > "$OUT/VERIFY.txt" 2>&1 || {
	echo "module verification failed; see $OUT/VERIFY.txt" >&2
	exit 1
}

sum() { digest -a sha256 "$1"; }

{
	cat <<-EOT
	NVIDIA open GPU kernel modules $VERSION for illumos aarch64
	source: $(git -C "$SRC" rev-parse --abbrev-ref HEAD) $(git -C "$SRC" rev-parse HEAD)
	kernel: $GATE (unix: platform/ARMH,sbbr/kernel/aarch64/unix)

	Built, linked and symbol-checked only.  Nothing here has been loaded.

	FILE                 INSTALL AS                                 MODE  SHA256
	EOT
	for m in nvidia nvidia_modeset nvidia_i2c nvidia_uvm; do
		printf '%-20s %-42s %s  %s\n' $m /kernel/drv/aarch64/$m 0755 \
		    "$(sum "$OUT/$m")"
	done
	for m in nvidia nvidia_modeset nvidia_i2c nvidia_uvm; do
		printf '%-20s %-42s %s  %s\n' $m.conf /kernel/drv/$m.conf 0644 \
		    "$(sum "$OUT/$m.conf")"
	done
	printf '%-20s %-42s %s  %s\n' nvidia.aliases \
	    "(input to add_drv -i, not installed)" - \
	    "$(sum "$OUT/nvidia.aliases")"
	printf '%-20s %-42s %s  %s\n' devlink.tab \
	    "(append to /etc/devlink.tab)" - "$(sum "$OUT/devlink.tab")"
	echo
	echo "Firmware, from ../firmware/nvidia/$VERSION/ (owner root:sys, mode 0644):"
	if [ -d "$FW/$VERSION" ]; then
		for f in "$FW/$VERSION"/*.bin; do
			printf '%-20s %-42s %s  %s\n' "$(basename "$f")" \
			    "/kernel/firmware/nvidia/$VERSION/$(basename "$f")" \
			    0644 "$(sum "$f")"
		done
	else
		echo "  not present; see the firmware step"
	fi
	cat <<-EOT

	The driver opens firmware/nvidia/$VERSION/gsp_ga10x.bin on the kernel
	module path, so /kernel/firmware/nvidia/$VERSION/ is where it must be.
	The GB10 (10de:2e12) needs gsp_ga10x.bin.  RM also asks for
	ucodes_ga10x.bin unless the chip reports implementation GB10B.

	Module dependencies (all are in the aarch64 proto area):
	  nvidia          misc/gfx_private misc/acpica misc/pcie misc/sha2 misc/kcf
	  nvidia_modeset  drv/nvidia
	  nvidia_i2c      drv/nvidia drv/i2cnex
	  nvidia_uvm      drv/nvidia

	Registering the drivers with add_drv (run on the target, modules and
	.conf files in place first):

	  add_drv -n -m '* 0666 root sys' -i "\$(tr '\n' ' ' < nvidia.aliases)" nvidia
	  add_drv -n -m '* 0666 root sys' nvidia_modeset
	  add_drv -n nvidia_i2c
	  add_drv -n -m '* 0666 root sys' nvidia_uvm
	  cat devlink.tab >> /etc/devlink.tab

	-n registers without loading; drop it to attach at once.  The same
	result written by hand:

	  /etc/name_to_major   nvidia <N>, nvidia_modeset <N+1>, nvidia_i2c <N+2>,
	                       nvidia_uvm <N+3>, with unused major numbers
	  /etc/driver_aliases  one line per entry of nvidia.aliases, for example
	                       nvidia "pciex10de,2e12"
	  /etc/minor_perm      nvidia:* 0666 root sys
	                       nvidia_modeset:* 0666 root sys
	                       nvidia_uvm:* 0666 root sys
	  /etc/devlink.tab     the lines of devlink.tab

	The sha256 values are from digest -a sha256.  VERIFY.txt holds the ELF
	header, dependency and undefined-symbol check of each module.
	EOT
} > "$OUT/MANIFEST.txt"

echo "built $OUT"
