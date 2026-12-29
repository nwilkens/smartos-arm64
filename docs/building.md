# Building a SmartOS arm64 image

The result is a USB image, `platform-<stamp>.usb.gz`, that boots on arm64
machines with UEFI and ACPI and in QEMU. Everything is cross-built on an x86
illumos machine.

## What you need

- OmniOS r151060 on x86. Other illumos distributions may work but have not
  been tried.
- About 16 cores, 32 GB of memory and 60 GB of free disk. A full build then
  takes about 75 minutes, after the toolchain is built.
- A build user that is not root and can use `sudo` without a password.

## 1. Toolchain

Follow the README of [richlowe/arm64-gate](https://github.com/richlowe/arm64-gate)
for the packages to install, then:

```
cd /build
git clone https://github.com/richlowe/arm64-gate
cd arm64-gate
make download
make setup
```

SmartOS needs a few more packages. `developer/acpi` is for the edk2 firmware,
the others for illumos-extra:

```
sudo pkg install archiver/gnu-tar developer/build/autoconf \
    developer/build/automake developer/build/libtool developer/acpi
```

`make setup` gives the cross compiler (`build/cross`), a sysroot (`build/sysroot`) and
`mkimage`. Use illumos `make` here, not GNU make.

## 2. Rust

Install Rust 1.94.1 for `x86_64-unknown-illumos` from
<https://static.rust-lang.org/dist/>, with the `rust-src` component of the
same version, into one directory, for example `/build/rust/1.94.1`:

```
./install.sh --prefix=/build/rust/1.94.1 --disable-ldconfig
```

Run that from each unpacked archive.

## 3. Firmware for bhyve guests

```
git clone https://github.com/nwilkens/smartos-arm64
export AARCH64_CROSS=/build/arm64-gate/build/cross
export TOP=/build/firmware
mkdir -p $TOP
smartos-arm64/firmware/build_uboot.sh
smartos-arm64/firmware/build_edk2.sh
```

The files are installed in `$TOP/proto/usr/share/bhyve`. Both scripts check
what they download against pinned commits and checksums.

## 4. SmartOS

```
cd /build
git clone -b arm64 https://github.com/nwilkens/smartos-live.git
cd smartos-live
```

Create `configure-projects`:

```
illumos: arm64-smartos: https://github.com/nwilkens/illumos-joyent.git
illumos-extra: arm64: https://github.com/nwilkens/illumos-extra.git
local/mdata-client: master: https://github.com/TritonDataCenter/mdata-client.git
```

Create `configure-build`, with your own paths:

```
AARCH64_CROSS=/build/arm64-gate/build/cross
AARCH64_BOOTSTRAP=/build/arm64-gate/build/sysroot
AARCH64_MKIMAGE=/build/arm64-gate/build/u-boot/tools/mkimage
RUST_ROOT=/build/rust/1.94.1
AARCH64_BHYVE_ROM=/build/firmware/proto/usr/share/bhyve/uboot-rom.bin
AARCH64_BHYVE_UEFI_ROM=/build/firmware/proto/usr/share/bhyve/uefi-rom.bin
```

Then build:

```
./configure -a aarch64
gmake world live usb
```

Add `-d` to `configure` for a DEBUG kernel. The image is in `output-usb/`.

One checkout builds one architecture. Without `-a aarch64`, `configure` sets
up an x86 build; use a second checkout for that.

## 5. Try it

On an Apple Silicon Mac, with `brew install qemu`:

```
mac/run-mac.sh platform-<stamp>.usb.gz
```

See [mac.md](mac.md). On real hardware, write the unpacked image to a USB
stick and boot from it with Secure Boot off.

## If the build fails

- The illumos log is `projects/illumos/log/latest/nightly.log`.
- After changing files in `projects/illumos`, remove `0-illumos-stamp` and run
  `gmake world live usb` again. That takes about 10 minutes.
- The kernel build needs swap. With 32 GB of memory, do not run virtual
  machines on the build host at the same time.
