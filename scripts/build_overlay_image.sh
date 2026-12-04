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
# Build a bootable image for the spark-joyent tree without IPS packages:
# take the RAM-disk root that boots from the arm64-gate build, overlay this
# tree's proto area onto it, register the joyent drivers, and wrap the result
# in a FAT-only USB image (loader, kernel, gzip'd RAM disk).
#
# Output: out/ramdisk.ufs, out/ramdisk.ufs.gz, out/spark-usb.img
#
set -e

TOP=/build/joyent-arm64
PROTO=$TOP/illumos-joyent/proto/root_aarch64
BASE=/build/arm64-gate/out/ramdisk.ufs
OUT=$TOP/out
RD=$OUT/ramdisk.ufs
DISK=$OUT/spark-usb.img
MNT=/tmp/joyent-rd.$$
POOL=joyentusb

# Directories of built code that are overlaid.
OVERLAY="kernel platform lib usr sbin boot"

# /etc files copied from the proto area.  Everything else in /etc and /var
# stays as the base root has it.
#	etc/zones/Joyent.xml	zonecfg template for the joyent brands
#	etc/security/priv_names	lists the joyent privileges
#	etc/versions/build	identifies the tree the image came from
ETC_FILES="etc/zones/Joyent.xml etc/security/priv_names etc/versions/build"

# Drivers that illumos-joyent registers in uts/intel/os/name_to_major and
# that the base root does not know.  hyprlofs and lxprocfs (file systems),
# gsqueue (misc) and datafilt (socket filter) need no registration.
# smmu is this tree's SMMUv3 driver (uts/armv8/io/smmu).
DRIVERS="zfd vnd inotify smmu"
MINOR_PERM="inotify:* 0666 root sys"

[[ -f $BASE ]] || { print -u2 "no $BASE"; exit 2; }
[[ -f "$PROTO/platform/ARMH,sbbr/kernel/aarch64/unix" ]] ||
    { print -u2 "no kernel in $PROTO; build the tree first"; exit 2; }

mkdir -p $OUT $MNT
rm -f $RD $RD.gz $DISK
cp $BASE $RD
chmod 600 $RD

LOFI=$(sudo lofiadm -a $RD)
sudo mount -F ufs -o nologging $LOFI $MNT

# Grow the image if the overlay might not fit.  Most of the overlay
# replaces files of similar size, so this is conservative.
need_kb=$(cd $PROTO && du -sk $OVERLAY | awk '{ s += $1 } END { print s }')
free_kb=$(df -k $MNT | awk 'NR == 2 { print $4 }')
if (( free_kb < need_kb + 65536 )); then
	used_kb=$(df -k $MNT | awk 'NR == 2 { print $3 }')
	new_kb=$(( (used_kb + need_kb) * 13 / 10 + 131072 ))
	print "growing the RAM disk to ${new_kb}k"
	mkfile ${new_kb}k $RD.new
	NLOFI=$(sudo lofiadm -a $RD.new)
	sudo newfs -m 0 ${NLOFI/lofi/rlofi} < /dev/null
	mkdir -p $MNT.new
	sudo mount -F ufs -o nologging $NLOFI $MNT.new
	(cd $MNT && sudo find . -mount -depth -print |
	    sudo cpio -pdum $MNT.new 2>&1 | tail -1)
	sudo umount $MNT
	sudo lofiadm -d $RD
	mv $RD.new $RD
	sudo umount $MNT.new
	rmdir $MNT.new
	sudo mount -F ufs -o nologging $NLOFI $MNT
fi

# Kernel modules in the base root that this tree does not build would be
# left behind with nothing to match them.
(cd $MNT && sudo find kernel platform usr/kernel -type f) | sort > $OUT/base.mods
(cd $PROTO && find kernel platform usr/kernel -type f) | sort > $OUT/proto.mods
stale=$(comm -23 $OUT/base.mods $OUT/proto.mods |
    grep -v '^platform/armv8/aarch64/archive_cache$' || true)
if [[ -n "$stale" ]]; then
	print "removing kernel files this tree does not build:"
	print -- "$stale"
	for f in $stale; do sudo rm -f "$MNT/$f"; done
fi
rm -f $OUT/base.mods $OUT/proto.mods

sudo python3 $TOP/tools/overlay.py $PROTO $MNT $OVERLAY

for f in $ETC_FILES; do
	sudo cp $PROTO/$f $MNT/$f
	sudo chown root:sys $MNT/$f
	sudo chmod 644 $MNT/$f
done

# add_drv -b on the x86 build host looks for the driver under the host's own
# ISA directory, so the registration files are edited directly.
major=$(awk '{ if ($2 > m) m = $2 } END { print m }' $MNT/etc/name_to_major)
for d in $DRIVERS; do
	if grep -q "^$d " $MNT/etc/name_to_major; then
		print "$d already has a major number"
		continue
	fi
	(( major += 1 ))
	if awk -v m=$major '$2 == m { f = 1 } END { exit !f }' \
	    $MNT/etc/name_to_major; then
		print -u2 "major $major already in use"
		exit 1
	fi
	print "$d $major" | sudo tee -a $MNT/etc/name_to_major
done
grep -q '^inotify:' $MNT/etc/minor_perm ||
    print "$MINOR_PERM" | sudo tee -a $MNT/etc/minor_perm
# zoneadmd creates zfd nodes under /pseudo/zfdnex@2 (kernel/drv/pseudo.conf),
# which is the pseudo driver under another name, like zconsnex.
grep -q '"zfdnex"' $MNT/etc/driver_aliases ||
    print 'pseudo "zfdnex"' | sudo tee -a $MNT/etc/driver_aliases
grep -q '"arm,smmu-v3"' $MNT/etc/driver_aliases ||
    print 'smmu "arm,smmu-v3"' | sudo tee -a $MNT/etc/driver_aliases

# Pieces of the SmartOS root that smartos-live's manifest supplies rather
# than this tree: the mount point for a zone's /usr/local, and the brands'
# query hook, which is jcommon's.
sudo mkdir -p $MNT/usr/local
for b in joyent joyent-minimal; do
	sudo ln -sf ../jcommon/query $MNT/usr/lib/brand/$b/query
done

# The zone smoke test.
sudo cp $TOP/tools/zone-smoke.sh $MNT/root/zone-smoke.sh
sudo chmod 755 $MNT/root/zone-smoke.sh

df -k $MNT | tail -1
sudo umount $MNT
sudo lofiadm -d $RD
rmdir $MNT
gzip -1 -c $RD > $RD.gz
ls -l $RD $RD.gz

# The FAT-only USB image, as arm64-gate's build_spark_usb.sh makes it.
rd_mb=$(( $(ls -l $RD.gz | awk '{print $5}') / 1048576 ))
esp_mb=$(( rd_mb + 300 ))
disk_mb=$(( esp_mb + 300 ))

mkfile ${disk_mb}m $DISK
BLK=$(sudo lofiadm -la $DISK)
RAW=${BLK/dsk/rdsk}

sudo zpool create -f -B -o bootsize=${esp_mb}M -t $POOL -m none $POOL ${BLK%p0}
sudo zpool export $POOL

mkdir -p $MNT
yes | sudo mkfs -F pcfs -o fat=32,b=SPARK ${RAW/p0/s0}
sudo mount -F pcfs ${BLK/p0/s0} $MNT

sudo mkdir -p $MNT/EFI/BOOT
sudo cp $PROTO/boot/loader64.efi $MNT/EFI/BOOT/bootaa64.efi
sudo cp -r $PROTO/boot $MNT/
sudo rm -f $MNT/boot/loader64.efi
sudo mkdir -p "$MNT/platform/ARMH,sbbr/kernel/aarch64" $MNT/platform/armv8/aarch64
sudo cp "$PROTO/platform/ARMH,sbbr/kernel/aarch64/unix" \
    "$MNT/platform/ARMH,sbbr/kernel/aarch64/unix"
sudo cp $RD.gz $MNT/platform/armv8/aarch64/boot_archive

sudo mkdir -p $MNT/boot/conf.d
sudo tee $MNT/boot/conf.d/00-aarch64-defaults.conf > /dev/null <<'EOC'
bootfile="/platform/${IMPLARCH}/kernel/${ISADIR}/unix;/platform/${BASEARCH}/kernel/${ISADIR}/unix"
console="${default-uart-name},text"
boot-args="-m verbose"
fstype="ufs"
bootpath="/ramdisk:a"
EOC

df -k $MNT | tail -1
sudo umount $MNT
sudo lofiadm -d $DISK
rmdir $MNT
ls -l $DISK
