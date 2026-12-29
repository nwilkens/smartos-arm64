# SmartOS on an Apple Silicon Mac

```
brew install qemu
mac/run-mac.sh platform-<stamp>.usb.gz
```

The terminal becomes the SmartOS console. In setup, use `dhcp` for the admin
address, enter a DNS search domain (`local` will do) and a root password, and
press Enter for the rest. The system installs and reboots; log in
as root. Your install is kept in `smartos-vm/`.

- `Ctrl-a x` exits. `poweroff` shuts down cleanly.
- `ssh -p 2222 root@localhost` works once setup is done.
- `NCPU=8 MEM=16g mac/run-mac.sh ...` gives the VM more than 4 CPUs and 4 GB.

## An LX zone

Copy `mac/alpine-zone.sh` into the VM and run it:

```
scp -P 2222 mac/alpine-zone.sh root@localhost:/var/tmp/
ssh -p 2222 root@localhost bash /var/tmp/alpine-zone.sh
```

It downloads Alpine Linux, checks it, makes an image and creates an LX zone
with networking. It ends by printing the `zlogin` command for the zone.

## Limits

- bhyve does not work inside the VM: it needs EL2, which QEMU does not give
  the guest here.
- Tested on an M2 Max only.
