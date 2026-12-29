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
# Build the arm64 bhyve UEFI firmware: edk2 with the ArmVirtBhyve platform, a
# copy of ArmVirtKvmTool adapted to the bhyve machine.  The result is installed
# in the bhyve proto area as usr/share/bhyve/uefi-rom.bin, the name the amd64
# brand uses for its UEFI firmware, beside the U-Boot uboot-rom.bin.
#
# Sources:
#	edk2	tag $TAG of https://github.com/tianocore/edk2.git.  The tag is
#		lightweight and the commit is not signed, so the check is that
#		the tag names $COMMIT on the remote and in the clone, and that
#		$COMMIT is on the remote's master.  The submodules below are
#		pinned by the gitlinks in $COMMIT; each checkout must match.
#	patches	the files in $PATCHDIR, checked against the SHA256 sums below.
#
# The compiler is the arm64-gate cross gcc, linked with its GNU ld.bfd through
# a specs file, because collect2 defaults to the illumos ld.  That ld.bfd has
# no LTO plugin, hence the GCCNOLTO toolchain.  edk2 builds with -ffreestanding
# -nostdlib and its own libraries, so the Solaris target does not leak into the
# firmware.
#
# Usage: build_edk2.sh [-n]	(-n: build, but do not install into the proto)
#
set -e
set -o pipefail

TOP=${TOP:-$PWD}
AARCH64_CROSS=${AARCH64_CROSS:-/build/arm64-gate/build/cross}
DL=$TOP/edk2-dl
WORK=$TOP/edk2-build
PATCHDIR=$(cd "$(dirname "$0")" && pwd)/edk2
PROTO=${PROTO:-$TOP/proto}
CROSSBIN=$AARCH64_CROSS/bin
TRIPLE=aarch64-unknown-solaris2.11

TAG=edk2-stable202611
COMMIT=556dcfb466e9f05affeaff881d738807f8156d3c
GIT_URL=https://github.com/tianocore/edk2.git
# The commit date, so that timestamps in the build do not depend on the clock.
SOURCE_DATE_EPOCH=1794923653

SUBMODULES="
db24a98aed38a16de78cc05ca15cdd8dc2a0d92d BaseTools/Source/C/BrotliCompress/brotli
0bebf8b8c7f07abe3571ded48a11aa907a1ffb20 CryptoPkg/Library/MbedTlsLib/mbedtls
8cf17aaeb4599f8af87fefd810b5b5fee90fe69e CryptoPkg/Library/OpensslLib/openssl
db24a98aed38a16de78cc05ca15cdd8dc2a0d92d MdeModulePkg/Library/BrotliCustomDecompressLib/brotli
4ef89209a239c1aea328cf13c05a2807e5c146d1 MdeModulePkg/Universal/RegularExpressionDxe/oniguruma
cc54d78fec7de17fac2ec892ca958d386e14b0d2 MdePkg/Library/ArmTransferListLib/libtl
f48b96548e2d8baef79ae2d5a2a2f8de3382260f MdePkg/Library/BaseFdtLib/libfdt
370b5944c046bab043dd8b133727b2135af7747a MdePkg/Library/MipiSysTLib/mipisyst
e9ebfa7e77a6bee77df44e096b100e7131044059 RedfishPkg/Library/JsonLib/jansson
f55cf6d48ec69b4ac60a63903e9c6a2cb0fd155d SecurityPkg/DeviceSecurity/SpdmLib/libspdm
bc29a21d44b01396223c152a4834e52318591770 TcgTpmPkg/Library/TpmLib/TPM
1cc9cde3448cdd2e000886a26acf1caac2db7cf1 UnitTestFrameworkPkg/Library/CmockaLib/cmocka
86add13493e5c881d7e4ba77fb91c1f57752b3a4 UnitTestFrameworkPkg/Library/GoogleTestLib/googletest
83d4e1ebef3588fae48b69a7352cc21801cb70bc UnitTestFrameworkPkg/Library/SubhookLib/subhook
"

PATCHES="
505d1643931c927ce2e7a9c4b1c00b4da52a5ab4ad1f74c845db1655953e60a1 0001-ArmVirtPkg-add-ArmVirtBhyve-platform.patch
0b476a02491b88b4548f01a5f6e11684fc55d13bdc8a60844e6db93c473335d9 0002-ArmVirtPkg-KvmtoolCfgMgrDxe-skip-serial-tables.patch
298ffe772ae23343319159f8fe147bd47f67745be2203ec98d62e115427c714b 0003-OvmfPkg-Virtio10Dxe-drive-transitional-devices.patch
e5ad7cc0cc5116a36976980755fd356c4782455e0cb23db9445529e7fdcb8326 0004-ArmVirtPkg-KvmtoolCfgMgrDxe-bhyve-OEM-IDs.patch
74d40a07e72359014ca0fe2d16c3b0406fdb0a106c2afd2af86dc273dcd515c1 0005-DynamicTablesPkg-SsdtPcieSupportLib-allow-32-devices.patch
"

install=1
case "$*" in
"")	;;
-n)	install= ;;
*)	print -u2 "usage: build_edk2.sh [-n]"; exit 2 ;;
esac

sha256() {
	digest -a sha256 "$@"
}

die() {
	print -u2 "$*"
	exit 1
}

src=$DL/edk2
if [[ ! -d $src/.git ]]; then
	mkdir -p $DL
	git clone -q --branch $TAG $GIT_URL $src
fi
[[ $(git -C $src rev-parse "$TAG^{commit}") == $COMMIT ]] ||
    die "$src: $TAG is not $COMMIT"
remote=$(git ls-remote $GIT_URL refs/tags/$TAG)
[[ ${remote%%[[:space:]]*} == $COMMIT ]] ||
    die "$GIT_URL: $TAG is not $COMMIT"
git -C $src fetch -q $GIT_URL refs/heads/master
git -C $src merge-base --is-ancestor $COMMIT FETCH_HEAD ||
    die "$COMMIT is not on $GIT_URL master"

# Only the top-level submodules; nested ones are test and fuzz trees.
git -C $src -c advice.detachedHead=false checkout -q $COMMIT
git -C $src submodule -q update --init
want=$(print -- "$SUBMODULES" | awk 'NF == 2 { print $2 }' | sort)
have=$(git -C $src ls-tree -r $COMMIT | awk '$2 == "commit" { print $4 }' |
    sort)
[[ $want == "$have" ]] || die "$COMMIT has other submodules than listed"
print -- "$SUBMODULES" | while read -r c p; do
	[[ -n $p ]] || continue
	[[ $(git -C "$src" ls-tree $COMMIT "$p" | awk '{ print $3 }') == $c ]] ||
	    die "$p: gitlink is not $c"
	[[ $(git -C "$src/$p" rev-parse HEAD) == $c ]] ||
	    die "$p: checkout is not $c"
done

# The patches are checked and applied from a private copy.
rm -rf $WORK/src $WORK/patches
mkdir -p $WORK/src $WORK/patches
print -- "$PATCHES" | while read -r want p; do
	[[ -n $p ]] || continue
	cp "$PATCHDIR/$p" "$WORK/patches/$p"
	[[ $(sha256 "$WORK/patches/$p") == $want ]] ||
	    die "$PATCHDIR/$p: SHA256 mismatch"
done

# A tree built from git archive holds nothing that the checkout's state, such
# as untracked files, could add.
git -C $src archive --format=tar "$COMMIT^{tree}" | (cd $WORK/src && tar xf -)
print -- "$SUBMODULES" | while read -r c p; do
	[[ -n $p ]] || continue
	git -C "$src/$p" archive --format=tar --prefix="$p/" "$c^{tree}" |
	    (cd $WORK/src && tar xf -)
done
cd $WORK/src
print -- "$PATCHES" | while read -r want p; do
	[[ -n $p ]] || continue
	gpatch -p1 -s --binary --no-backup-if-mismatch < "$WORK/patches/$p"
done

# collect2 runs the linker it was configured with, the illumos ld; a specs
# file points it at GNU ld.
xt=$WORK/xtools
rm -rf $xt
mkdir -p $xt
for t in $CROSSBIN/$TRIPLE-*; do
	ln -s $t $xt/${t##*/}
done
printf '*linker:\n%s\n\n' $CROSSBIN/$TRIPLE-ld.bfd > $xt/gnuld.specs
rm $xt/$TRIPLE-gcc
cat > $xt/$TRIPLE-gcc <<EOF
#!/bin/sh
exec $CROSSBIN/$TRIPLE-gcc -specs=$xt/gnuld.specs "\$@"
EOF
chmod 755 $xt/$TRIPLE-gcc

export PATH=/usr/gnu/bin:/usr/bin:/usr/sbin:/opt/ooce/bin
gmake -C BaseTools -j8 HOST_ARCH=X64 CC=gcc CXX=g++ \
    > $WORK/basetools.log 2>&1 || { tail -30 $WORK/basetools.log; exit 1; }

export PATH=$xt:$PATH PYTHON_COMMAND=python3 WORKSPACE=$WORK/src
export GCCNOLTO_AARCH64_PREFIX=$xt/$TRIPLE- SOURCE_DATE_EPOCH
# edksetup.sh is written for bash.
bash -c '. ./edksetup.sh BaseTools > /dev/null &&
    build -a AARCH64 -t GCCNOLTO -b RELEASE -n 8 \
    -p ArmVirtPkg/ArmVirtBhyve.dsc' > $WORK/build.log 2>&1 ||
    { tail -30 $WORK/build.log; exit 1; }

# The FD size from ArmVirtBhyve.fdf, and the arm64 Image magic at 0x38.
fd=Build/ArmVirtBhyve-AARCH64/RELEASE_GCCNOLTO/FV/BHYVE_EFI.fd
[[ -f $fd && ! -L $fd ]] || die "$fd: not built"
(( $(wc -c < $fd) == 2097152 )) || die "$fd: not 2 MiB"
[[ $(dd if=$fd bs=1 skip=56 count=4 2>/dev/null) == ARM$'\x64' ]] ||
    die "$fd: no arm64 image header"
ls -l $fd
sha256 $fd

if [[ -n $install ]]; then
	dir=$PROTO/usr/share/bhyve
	mkdir -p $dir
	tmp=$dir/.uefi-rom.bin.$$
	cp $fd $tmp
	chmod 444 $tmp
	mv -f $tmp $dir/uefi-rom.bin
	print "installed $dir/uefi-rom.bin"
fi
