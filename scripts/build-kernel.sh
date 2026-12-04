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
# Build illumos-joyent for aarch64 with the arm64-gate toolchain and sysroot.
#
#	build.sh [-c]		-c: remove all build output first
#
set -o errexit
top=/build/joyent-arm64
ws=$top/illumos-joyent
cd $ws

if pgrep -f 'scripts/nightly' >/dev/null; then
	echo "another nightly is running" >&2
	exit 1
fi

if [[ "$1" == "-c" ]]; then
	git clean -fdxq -e log
fi

# smartos-live writes the build stamp into the proto area; cmd/Adm needs it.
mkdir -p proto/root_aarch64
[[ -f proto/root_aarch64/buildstamp ]] ||
    date -u +%Y%m%dT%H%M%SZ > proto/root_aarch64/buildstamp

exec usr/src/tools/scripts/nightly -T aarch64 ../env/aarch64
