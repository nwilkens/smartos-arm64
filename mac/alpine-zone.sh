#!/usr/bin/bash
#
# Copyright 2026 Edgecast Cloud LLC.
#
# Make an Alpine Linux (arm64) lx zone.  Run in the SmartOS global zone.
#
# usage: alpine-zone.sh [NAME] [IP/PREFIX] [GATEWAY]
#
# The defaults suit run-mac.sh, whose QEMU network is 10.0.2.0/24.

set -o errexit -o pipefail
name=${1:-alpine0}
ip=${2:-10.0.2.50/24}
gw=${3:-10.0.2.2}
dns=${DNS:-10.0.2.3}
base=https://dl-cdn.alpinelinux.org/alpine/latest-stable/releases/aarch64
get() { curl -fsS --cacert /etc/openssl/cert.pem "$@"; }

work=$(mktemp -d /var/tmp/alpine.XXXXXX)
ds=
trap 'rm -rf "$work"; [[ -z $ds ]] || zfs destroy -r "$ds"' EXIT

echo "Finding the current Alpine release"
get -o "$work/releases" "$base/latest-releases.yaml"
read -r file sum <<< "$(awk '
    $1 == "file:" { f = $2 }
    $1 == "sha256:" && f ~ /^alpine-minirootfs-[0-9.]+-aarch64\.tar\.gz$/ {
	print f, $2; exit }' "$work/releases")"
[[ -n $file && $sum =~ ^[0-9a-f]{64}$ ]] ||
    { echo "no Alpine release found" >&2; exit 1; }
version=${file#alpine-minirootfs-}
version=${version%-aarch64.tar.gz}

image=$(imgadm list -H -o uuid,name,version |
    awk -v v="$version" '$2 == "alpine-arm64" && $3 == v { print $1; exit }')
if [[ -z $image ]]; then
	echo "Downloading $file"
	get -o "$work/root.tar.gz" "$base/$file"
	[[ $(digest -a sha256 "$work/root.tar.gz") == "$sum" ]] ||
	    { echo "checksum mismatch for $file" >&2; exit 1; }

	echo "Building the image"
	image=$(uuidgen | tr 'A-Z' 'a-z')
	ds=zones/alpine-build-$$
	zfs create "$ds"
	mkdir -p "/$ds/root"
	gtar -xzf "$work/root.tar.gz" -C "/$ds/root" --numeric-owner
	mkdir -p "/$ds/root/native" "/$ds/root/system/object" \
	    "/$ds/root/system/contract"
	# vmadm waits for the zone to say that it has been set up.
	sed '1i\
::sysinit:/bin/mv /var/svc/provisioning /var/svc/provision_success
' "/$ds/root/etc/inittab" > "$work/inittab"
	cp "$work/inittab" "/$ds/root/etc/inittab"
	zfs snapshot "$ds@final"
	zfs send "$ds@final" > "$work/image.zfs"
	cat > "$work/image.json" <<J
{
  "v": 2,
  "uuid": "$image",
  "owner": "00000000-0000-0000-0000-000000000000",
  "name": "alpine-arm64",
  "version": "$version",
  "state": "active",
  "disabled": false,
  "public": false,
  "published_at": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "type": "lx-dataset",
  "os": "linux",
  "files": [ { "sha1": "$(digest -a sha1 "$work/image.zfs")",
    "size": $(wc -c < "$work/image.zfs"), "compression": "none" } ],
  "description": "Alpine Linux $version minirootfs",
  "requirements": { "brand": "lx" }
}
J
	imgadm install -m "$work/image.json" -f "$work/image.zfs"
fi

echo "Creating the zone"
vmadm create <<J
{
  "alias": "$name",
  "hostname": "$name",
  "brand": "lx",
  "kernel_version": "5.15.0",
  "image_uuid": "$image",
  "max_physical_memory": 512,
  "quota": 5,
  "resolvers": [ "$dns" ],
  "nics": [ { "nic_tag": "admin", "ips": [ "$ip" ],
    "gateways": [ "$gw" ], "primary": true } ]
}
J
uuid=$(vmadm list -H -o uuid,alias | awk -v n="$name" '$2 == n { print $1 }')
echo "nameserver $dns" > "/zones/$uuid/root/etc/resolv.conf"
echo "Done. For a shell: zlogin $uuid"
