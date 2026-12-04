#!/usr/bin/bash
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
