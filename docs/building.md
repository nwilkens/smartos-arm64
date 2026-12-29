# Building a SmartOS arm64 image

The result is a USB image, `platform-<stamp>.usb.gz`, that boots on arm64
machines with UEFI and ACPI and in QEMU. Everything is cross-built on an x86
illumos machine.

## What you need

- OmniOS r151060 on x86. Other illumos distributions have not been tried.
- 32 GB of memory and 40 GB of free disk. With 16 cores, the first build takes
  a little over two hours.
- 16 GB of swap. The build needs room in `/tmp`, and stops at the start if there
  is too little.
- A user that is not root and can use `sudo` without a password.

## Build

```
git clone https://github.com/nwilkens/smartos-arm64
cd smartos-arm64
./build.sh
```

The image ends up in `/build/smartos-arm64/smartos-live/output-usb/`. Set
`WORK` to build somewhere else.

The script builds fixed commits. `LATEST=1 ./build.sh` takes the newest commit of
each branch the first time it fetches the sources.

The first run also builds the cross compiler. The package list has not been tried
on a fresh OmniOS install yet, so please report anything that is missing. Run `./build.sh` again after a
failure or a change; it skips the parts that are finished. To run one part, name
it:

| Stage | What it does |
| --- | --- |
| `packages` | installs OmniOS packages |
| `toolchain` | builds the cross compiler from [richlowe/arm64-gate](https://github.com/richlowe/arm64-gate) |
| `rust` | installs a pinned Rust toolchain |
| `firmware` | builds U-Boot and edk2 for bhyve guests |
| `source` | clones and configures smartos-live |
| `smartos` | builds the image |

## Working on it

The sources are in `smartos-live/projects/` under the work directory. After
changing something in `projects/illumos`:

```
cd /build/smartos-arm64/smartos-live
mv 0-illumos-stamp /tmp/
gmake world live usb
```

That takes about 10 minutes. The log is
`projects/illumos/log/latest/nightly.log`.

For a DEBUG kernel, run `./configure -d -a aarch64` in `smartos-live` before
building. Without `-a aarch64`, `configure` sets up an x86 build; use a
separate checkout for that.

## Try it

On an Apple Silicon Mac, see [mac.md](mac.md). On real hardware, write the
unpacked image to a USB stick and boot from it with Secure Boot off.
