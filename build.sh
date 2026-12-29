#!/usr/bin/bash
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
# Build a SmartOS arm64 image on an x86 OmniOS machine.
#
# usage: build.sh [STAGE ...]
#
# Stages, in order: packages toolchain rust firmware source smartos.  With no
# arguments, all of them.  Finished toolchain, rust and firmware stages are
# skipped, so running it again only rebuilds SmartOS.
#
# The sources are checked out at the commits below.  Set LATEST=1 to take the
# newest commit of each branch instead.  Sources that are already there are left
# as they are.
#
# Everything goes under $WORK (default /build/smartos-arm64).  The toolchain
# has its own path built in, so the directory cannot be moved afterwards.

set -o errexit -o nounset -o pipefail

WORK=${WORK:-/build/smartos-arm64}
HERE=$(cd "$(dirname "$0")" && pwd)

GATE_URL=https://github.com/richlowe/arm64-gate
GATE_COMMIT=43502da923433662c6e0df580c301b0da699f3a5

RUST=1.94.1
RUST_SHA256=10ef11f40c970a8cbadaf75cad4ba178a247263b52787176433b34f33ece8623
RUST_SRC_SHA256=cb3756156fe6d2d6cedad327c94ad3721b612c4cd20dfb226d7543250788b66c

# directory under smartos-live, URL, branch, commit
SOURCES="
. https://github.com/nwilkens/smartos-live.git arm64 58ead9b8c6c725e9a089154f34255740aec29066
projects/illumos https://github.com/nwilkens/illumos-joyent.git arm64-smartos a6c4e0e1f157a51995ef2ca0d43df5c35297a20d
projects/illumos-extra https://github.com/nwilkens/illumos-extra.git arm64 f408c8ee180985e300b6a8a222ce374dfe0f1416
projects/local/mdata-client https://github.com/TritonDataCenter/mdata-client.git master b5f9dc8437c2be3824bd7f86cb2ca0edc70aea4e
"

PACKAGES="
	archiver/gnu-tar developer/acpi developer/astdev
	developer/build/autoconf developer/build/automake
	developer/build/gnu-make developer/build/libtool developer/build/onbld
	developer/gcc10 developer/gcc14 developer/illumos-closed
	developer/java/openjdk8 developer/parser/bison developer/pkg-config
	developer/swig developer/versioning/git file/gnu-coreutils library/mpc
	library/perl-5/xml-parser media/cdrtools network/rsync
	ooce/library/gnutls ooce/text/texinfo security/sudo shell/pipe-viewer
	system/zones/internal
"

GATE=$WORK/arm64-gate
CROSS=$GATE/build/cross
RUST_ROOT=$WORK/rust-$RUST
FIRMWARE=$WORK/firmware
LIVE=$WORK/smartos-live

say() { printf '\n==> %s\n' "$*"; }
die() { echo "build.sh: $*" >&2; exit 1; }

stage_packages() {
	local rc=0
	# shellcheck disable=SC2086
	sudo pkg install --accept $PACKAGES || rc=$?
	# pkg exits 4 when there is nothing to do.
	(( rc == 0 || rc == 4 )) || die "pkg install failed ($rc)"
}

stage_toolchain() {
	[[ -f $GATE/.smartos-done ]] && { echo "already built"; return; }
	[[ -d $GATE ]] || git clone "$GATE_URL" "$GATE"
	git -C "$GATE" checkout -q "$GATE_COMMIT"
	cd "$GATE"
	mkdir -p build stamps
	# arm64-gate's own "setup" also builds firmware for other boards.
	/usr/bin/make download-illumos-gate download-omnios download-binutils-gdb \
	    download-gcc download-perl download-dtc download-u-boot
	/usr/bin/make "$GATE/stamps/perl-stamp" "$GATE/stamps/dtc-stamp" \
	    "$GATE/stamps/u-boot-stamp"
	touch .smartos-done
}

fetch() { # URL SHA256 FILE
	[[ -f $3 ]] || { curl -fSL -o "$3.part" "$1" && mv "$3.part" "$3"; }
	[[ $(digest -a sha256 "$3") == "$2" ]] || die "$3: checksum mismatch"
}

stage_rust() {
	[[ -f $RUST_ROOT/.smartos-done ]] && { echo "already installed"; return; }
	local dl=$WORK/dl name
	mkdir -p "$dl"
	for name in "rust-$RUST-x86_64-unknown-illumos" "rust-src-$RUST"; do
		local sum=$RUST_SHA256
		[[ $name == rust-src-* ]] && sum=$RUST_SRC_SHA256
		fetch "https://static.rust-lang.org/dist/$name.tar.xz" "$sum" \
		    "$dl/$name.tar.xz"
		gtar -xJf "$dl/$name.tar.xz" -C "$dl"
		bash "$dl/$name/install.sh" --prefix="$RUST_ROOT" \
		    --disable-ldconfig
	done
	touch "$RUST_ROOT/.smartos-done"
}

stage_firmware() {
	local out=$FIRMWARE/proto/usr/share/bhyve
	[[ -f $out/uboot-rom.bin && -f $out/uefi-rom.bin ]] &&
	    { echo "already built"; return; }
	mkdir -p "$FIRMWARE"
	TOP=$FIRMWARE AARCH64_CROSS=$CROSS "$HERE/firmware/build_uboot.sh"
	TOP=$FIRMWARE AARCH64_CROSS=$CROSS "$HERE/firmware/build_edk2.sh"
}

stage_source() {
	local dir url branch commit dest projects=
	while read -r dir url branch commit; do
		[[ -n $dir ]] || continue
		dest=$LIVE
		if [[ $dir != . ]]; then
			dest=$LIVE/$dir
			projects+="${dir#projects/}: $branch: $url"$'\n'
		fi
		# The marker comes last, so an interrupted run is not taken for a
		# finished checkout.
		if [[ ! -f $dest/.git/build-sh-ready ]]; then
			[[ -d $dest/.git ]] || git clone -b "$branch" "$url" "$dest"
			[[ -n ${LATEST:-} ]] ||
			    git -C "$dest" checkout -q -B "$branch" "$commit"
			touch "$dest/.git/build-sh-ready"
		fi
		[[ $(git -C "$dest" rev-parse HEAD) == "$commit" ]] ||
		    echo "note: $dest is not at the pinned commit $commit"
	done <<< "$SOURCES"
	cd "$LIVE"
	[[ -f configure-projects ]] || printf '%s' "$projects" > configure-projects
	cat > configure-build <<-P
	AARCH64_CROSS=$CROSS
	AARCH64_BOOTSTRAP=$GATE/build/sysroot
	AARCH64_MKIMAGE=$GATE/build/u-boot/tools/mkimage
	RUST_ROOT=$RUST_ROOT
	AARCH64_BHYVE_ROM=$FIRMWARE/proto/usr/share/bhyve/uboot-rom.bin
	AARCH64_BHYVE_UEFI_ROM=$FIRMWARE/proto/usr/share/bhyve/uefi-rom.bin
	P
	./configure -a aarch64
}

stage_smartos() {
	cd "$LIVE"
	gmake world live usb
	say "Done"
	ls -l "$LIVE"/output-usb/*.usb.gz
}

[[ $(uname -s) == SunOS && $(uname -p) == i386 ]] ||
    die "run this on an x86 illumos machine"
(( $(id -u) != 0 )) || die "run this as a normal user with sudo, not as root"
sudo -n true 2>/dev/null || die "this user needs sudo without a password"
[[ $WORK == /* && $WORK != *[[:space:]]* ]] ||
    die "WORK must be an absolute path without spaces"
[[ -d $WORK ]] || { sudo mkdir -p "$WORK"; sudo chown "$(id -un)" "$WORK"; }

(( $# > 0 )) || set -- packages toolchain rust firmware source smartos
for s in "$@"; do
	[[ $(type -t "stage_$s") == function ]] || die "no stage named $s"
done

# nightly(1ONBLD) keeps its temporary files in /tmp, which is limited by swap.
if [[ " $* " == *" smartos "* ]]; then
	tmp=$(df -k /tmp | awk 'NR == 2 { print int($4 / 1048576) }')
	(( tmp >= 12 )) || die "/tmp has ${tmp} GB free and the build needs 12.
Add swap, for example:
	sudo zfs create -V 16g rpool/swap2
	sudo swap -a /dev/zvol/dsk/rpool/swap2"
fi

for s in "$@"; do
	say "$s"
	( "stage_$s" )
done
