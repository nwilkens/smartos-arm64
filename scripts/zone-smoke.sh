#!/bin/ksh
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
# Native zone smoke test for the spark-joyent image: create a zones pool,
# then configure, install and boot a joyent-minimal zone with zonecfg and
# zoneadm only.
#
#	zone-smoke.sh <disk-or-file-for-the-pool> [zonename]
#
# THE DISK IS OVERWRITTEN.  An existing pool named zones is used as it is.
#
# The joyent brands expect things that smartos-live and vmadm provide.  The
# stand-ins made here are marked "stand-in".
#
set -o errexit

DISK=$1
ZONE=${2:-z1}
BRAND=/usr/lib/brand/joyent-minimal
[[ -n "$DISK" ]] || { print -u2 "usage: $0 <disk> [zonename]"; exit 2; }

if ! zpool list zones >/dev/null 2>&1; then
	zpool create zones $DISK
fi
# The brand's attach hook creates <pool>/cores/<zone>.
zfs list zones/cores >/dev/null 2>&1 || zfs create zones/cores

# stand-in: smartos-live's /lib/sdc/config.sh.  The brand's statechange hook
# sources it; its functions are only called for zones with NICs.
if [[ ! -f /lib/sdc/config.sh ]]; then
	mkdir -p /lib/sdc
	print 'function load_sdc_sysinfo { :; }\nfunction load_sdc_config { :; }' \
	    > /lib/sdc/config.sh
fi

# stand-in: svc:/system/smartdc/init.  The brand's query hook reads
# config/zpool from it to tell zoneadmd where the system pool is mounted (%P
# in platform.xml).  smartos-live's fs-joyent method sets the property.
if ! svcprop -p config/zpool svc:/system/smartdc/init >/dev/null 2>&1; then
	svccfg add system/smartdc/init 2>/dev/null || true
	svccfg -s system/smartdc/init addpg config application 2>/dev/null || true
	svccfg -s system/smartdc/init setprop config/zpool = astring: zones
fi

# stand-in: /zones/manifests/joyent, the SMF manifests a zone sees as
# /lib/svc/manifest.  Built from the brand's list, as smartos-live does.
if [[ ! -d /zones/manifests/joyent ]]; then
	mkdir -p /zones/manifests/joyent/site
	grep -v '^#' $BRAND/manifests | while read m e; do
		[[ -n "$m" && -f /lib/svc/manifest/$m ]] || continue
		mkdir -p /zones/manifests/joyent/$(dirname $m)
		cp /lib/svc/manifest/$m /zones/manifests/joyent/$m
	done
fi

# stand-in: the brand's pre-built zone SMF repository.  smartos-live builds
# it from the manifests above; the seed makes the zone import them at boot.
[[ -f $BRAND/repository.db ]] ||
    cp /lib/svc/seed/nonglobal.db $BRAND/repository.db

# stand-in: an image dataset.  joyent-minimal shares /lib, /sbin and /usr
# with the global zone, so the image only carries /etc and /var.
if ! zfs list zones/tmpl >/dev/null 2>&1; then
	zfs create zones/tmpl
	T=/zones/tmpl/root
	mkdir -p $T
	(cd / && find etc -mount -depth -print |
	    egrep -v '^etc/(zones|svc/repository|svc/volatile|ssh/ssh_host|rc3.d/S99sparknet|mnttab|dfs/sharetab)' |
	    cpio -pdum $T 2>/dev/null)
	(cd / && find var -mount -depth -print |
	    egrep -v '^var/(pkg|svc/log/|run/|tmp/|zonecontrol|log/.|adm/.|cores|crash|fm/|sadm|cache|spool/pkg)' |
	    cpio -pdum $T 2>/dev/null)
	mkdir -p $T/var/log $T/var/adm $T/var/run $T/var/tmp $T/var/svc/log \
	    $T/tmp $T/root $T/home $T/opt $T/etc/svc/volatile $T/etc/zones
	touch $T/var/adm/utmpx $T/var/adm/wtmpx $T/var/adm/messages \
	    $T/var/log/syslog
	chmod 1777 $T/tmp $T/var/tmp
	ln -s ./usr/bin $T/bin
	sed '/ramdisk/d' /etc/vfstab > $T/etc/vfstab
fi

set -o xtrace
zonecfg -z $ZONE "create -b; set brand=joyent-minimal; set zonepath=/zones/$ZONE; set ip-type=exclusive; set autoboot=false"
# vmadm passes -x nodataset: the brand clones the image itself.
zoneadm -z $ZONE install -x nodataset -t tmpl
zoneadm -z $ZONE boot
zoneadm list -cv
zlogin $ZONE 'zonename; uname -a; head -1 /system/lxproc/cpuinfo'
