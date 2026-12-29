#!/bin/bash
#
# Copyright 2026 Edgecast Cloud LLC.
#
# Run the arm64 SmartOS test image on an Apple Silicon Mac.
# Needs QEMU (brew install qemu).
#
# usage: run-mac.sh IMAGE.usb.gz [DIR]
#
# Disks are kept in DIR (default ./smartos-vm) between runs. The console is
# this terminal; Ctrl-a x stops the VM. ssh is forwarded from port 2222.

set -o errexit -o nounset
img=${1:?usage: run-mac.sh IMAGE.usb.gz [DIR]}
dir=${2:-smartos-vm}
fw=$(brew --prefix qemu)/share/qemu

mkdir -p "$dir"
if [[ ! -f $dir/usb.raw ]]; then
	gunzip -c "$img" > "$dir/usb.raw.tmp"
	mv "$dir/usb.raw.tmp" "$dir/usb.raw"
fi
[[ -f $dir/zones.raw ]] || truncate -s "${ZONES_SIZE:-40g}" "$dir/zones.raw"
[[ -f $dir/vars.fd ]] || cp "$fw/edk2-arm-vars.fd" "$dir/vars.fd"

exec qemu-system-aarch64 -nographic -machine virt,gic-version=3,acpi=on \
    -accel hvf -cpu host -smp "${NCPU:-4}" -m "${MEM:-4g}" \
    -drive "if=pflash,format=raw,readonly=on,file=$fw/edk2-aarch64-code.fd" \
    -drive "if=pflash,format=raw,file=$dir/vars.fd" \
    -drive "file=$dir/usb.raw,format=raw,id=usb,if=none" \
    -device nvme,drive=usb,serial=usb0 \
    -drive "file=$dir/zones.raw,format=raw,id=zones,if=none" \
    -device nvme,drive=zones,serial=zones0 \
    -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:${SSH_PORT:-2222}-:22" \
    -device virtio-net-pci,netdev=net0
