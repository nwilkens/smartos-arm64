#!/bin/ksh93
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
# Build the arm64 bhyve bootrom: U-Boot 2024.07 with the board files and
# defconfig of FreeBSD's sysutils/u-boot-bhyve-arm64 port, the firmware that
# FreeBSD ships for arm64 bhyve.  The result is installed in the bhyve proto
# area as usr/share/bhyve/uboot-rom.bin, beside where SmartOS keeps the x86
# uefi-rom.bin, and build_bhyve_image.sh copies it into the image.
#
# Sources:
#	U-Boot	tag v2024.07 of https://source.denx.de/u-boot/u-boot.git,
#		signed by Tom Rini (1A3C7F70E08FAB1707809BBF147C39FF9634B72C).
#		ftp.denx.de no longer serves the release tarball, so the
#		checkout is checked by rebuilding that tarball with git archive
#		and comparing it with the SHA256 in FreeBSD's
#		sysutils/u-boot-master/distinfo.
#	patches	sysutils/u-boot-bhyve-arm64/files of freebsd-ports at
#		$PORTS_COMMIT, checked against the SHA256 sums below.
#
# The compiler is the arm64-gate cross gcc.  U-Boot builds with -ffreestanding
# -nostdinc and its own linker script, and pulls nothing from that gcc's
# libgcc, so the Solaris target does not leak into the binary.
#
# Usage: build_uboot.sh [-n]	(-n: build, but do not install into the proto)
#
set -e

TOP=${TOP:-$PWD}
AARCH64_CROSS=${AARCH64_CROSS:-/build/arm64-gate/build/cross}
DL=$TOP/uboot-dl
WORK=$TOP/uboot-build
PROTO=${PROTO:-$TOP/proto}
CROSS=$AARCH64_CROSS/bin/aarch64-unknown-solaris2.11-

VERSION=2024.07
TAG=v$VERSION
COMMIT=3f772959501c99fbe5aa0b22a36efe3478d1ae1c
TARBALL_SHA256=f591da9ab90ef3d6b3d173766d0ddff90c4ed7330680897486117df390d83c8f
GIT_URL=https://source.denx.de/u-boot/u-boot.git
# The tag date, so that the version banner does not depend on the build time.
SOURCE_DATE_EPOCH=1719857280

PORTS_COMMIT=ba4619f8e5259e2b44640a16ad316e5bd9b1c3a5
PORT_URL=https://raw.githubusercontent.com/freebsd/freebsd-ports/$PORTS_COMMIT/sysutils/u-boot-bhyve-arm64/files
PATCHES="
cddbe393fb71ef2a6b05232bbc30acb322ab9404d840d84162488be53383d4fe patch-arch_arm_dts_bhyve-arm64.dts
69d6a9f3c1dbc6dd194e333c80d25b5b9b9b07eae285c6f11ba62f0bf34a595a patch-arch_arm_dts_Makefile
89bf149af93ff93bda620d5383fd5797520eb7304ca10ceda9e88d1c92801383 patch-arch_arm_Kconfig
bb53ab2133ba4e089239f36b0582f050026af086fca05527efc5f58a36fd3bd6 patch-arch_arm_mach-bhyve_Kconfig
e66b912086a3557a5b7b7b9c21797b20d8417c2293537e27636f6324f8864e61 patch-board_emulation_bhyve-arm_bhyve-arm.c
a917a68779d3ac47cedf713a42819a049220b2762611fe63f404747ed77da190 patch-board_emulation_bhyve-arm_Kconfig
ce6d616f2e8ab7d1898dc9f3b958a89efcaa25210e888ac737b2a2a752ab0aa5 patch-board_emulation_bhyve-arm_MAINTAINERS
7f9067aa16d88c10cb3633ca222a1208d214ceb76b3355cb45263ef7d04f71e1 patch-board_emulation_bhyve-arm_Makefile
cef65cc03eb7a5fa7d3acf34c910d051a28c7ca9f15298f172c5cb74eeaf0b8a patch-configs_bhyve__arm64__defconfig
1611fad4ed6be0eab7cd3e3d8ccf8812b6b3090c98cd0676638abef89ec6cc02 patch-include_configs_bhyve-arm64.h
"

install=1
[[ $1 == -n ]] && install=

sha256() {
	digest -a sha256 "$@"
}

mkdir -p $DL/freebsd-port/files

src=$DL/u-boot-$VERSION
if [[ ! -d $src/.git ]]; then
	git clone -q --depth 1 --branch $TAG $GIT_URL $src
fi
[[ $(git -C $src rev-parse "$TAG^{commit}") == $COMMIT ]] ||
    { print -u2 "$src: $TAG is not $COMMIT"; exit 1; }
sum=$(git -C $src archive --format=tar --prefix=u-boot-$VERSION/ $TAG |
    bzip2 -9 | sha256)
[[ $sum == $TARBALL_SHA256 ]] ||
    { print -u2 "$src: $TAG does not match the release tarball"; exit 1; }

print -- "$PATCHES" | while read want p; do
	[[ -n $p ]] || continue
	f=$DL/freebsd-port/files/$p
	[[ -f $f ]] || curl -fsSL -o $f $PORT_URL/$p
	[[ $(sha256 $f) == $want ]] ||
	    { print -u2 "$f: SHA256 mismatch"; exit 1; }
done

mkdir -p $WORK
rm -rf $WORK/u-boot-$VERSION
# The tree, not the tag, so that there is no pax header for tar(1) to trip on.
git -C $src archive --format=tar --prefix=u-boot-$VERSION/ "$TAG^{tree}" |
    (cd $WORK && tar xf -)
cd $WORK/u-boot-$VERSION
print -- "$PATCHES" | while read want p; do
	[[ -n $p ]] || continue
	gpatch -p0 -s --no-backup-if-mismatch < $DL/freebsd-port/files/$p
done

# The SOURCE_DATE_EPOCH support in the Makefile needs GNU date.
mkdir -p $WORK/bin
ln -sf /usr/gnu/bin/date $WORK/bin/gdate
export PATH=$WORK/bin:$PATH SOURCE_DATE_EPOCH
make_args="HOSTCC=gcc CROSS_COMPILE=$CROSS ARCH=arm"
gmake $make_args bhyve_arm64_defconfig
gmake -j8 $make_args > $WORK/build.log 2>&1 ||
    { tail -30 $WORK/build.log; exit 1; }

ls -l u-boot.bin
sha256 u-boot.bin

if [[ -n $install ]]; then
	mkdir -p $PROTO/usr/share/bhyve
	rm -f $PROTO/usr/share/bhyve/uboot-rom.bin
	cp u-boot.bin $PROTO/usr/share/bhyve/uboot-rom.bin
	chmod 444 $PROTO/usr/share/bhyve/uboot-rom.bin
	print "installed $PROTO/usr/share/bhyve/uboot-rom.bin"
fi
