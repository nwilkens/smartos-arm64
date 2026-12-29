# SmartOS on arm64

Work in progress on running SmartOS (illumos-joyent) on 64-bit Arm hardware.
The first target is the NVIDIA DGX Spark (GB10 SoC, 20 cores, 128 GB, UEFI and
ACPI firmware).

This repository holds the build scripts, patches for the bootstrap tree, and
notes. The kernel and driver source lives in the repositories listed under
[Repositories](#repositories).

A 50 second clip of the system running is in
[media/smartos-dgx-spark.mp4](media/smartos-dgx-spark.mp4). The command
output in it was captured from the machine.

## Status

Experimental. Single-tenant only. Do not use it for anything that matters.

Working:

- A SmartOS platform image built by smartos-live, with interactive setup, a
  persistent `zones` pool and the Rust versions of `vmadm`, `imgadm` and the
  other tools.
- QEMU on an Apple Silicon Mac. See [docs/mac.md](docs/mac.md).
- LX zones: Alpine and Ubuntu userlands run. Kernel DTrace, and so the lx
  tracing that depends on it, does not.
- bhyve on the DGX Spark: Debian guests through `vmadm`, FreeBSD by hand. It
  needs a CPU with VHE and a kernel that starts at EL2.
- NVMe, virtio, Realtek RTL8127 (`rtge`) and Amazon ENA. `mlxcx`, including
  ConnectX-7, has only been tested in loopback. `i40e` builds and has not been
  tested on hardware.
- Booting on EC2 Graviton, with a zones pool in memory.
- On the DGX Spark, the GB10 GPU initializes under the illumos port of
  NVIDIA's open kernel modules. See [docs/gpu.md](docs/gpu.md) and
  [docs/smmu.md](docs/smmu.md).

Not working or not started:

- Native arm64 zone images and pkgsrc packages.
- GPU compute from user space.
- Stopping an EC2 instance cleanly, and automatic setup on EC2.
- bhyve guests can hang under heavy disk load.
- `/usr` can take several attempts to mount at boot, which costs a few seconds.
- USB on the DGX Spark (the xHCI controllers are ACPI platform devices with no
  driver).

Known shortcuts in the kernel tree are listed in
[docs/known-hacks.md](docs/known-hacks.md). Open security questions are in
[docs/security.md](docs/security.md).

## Building

On an x86 OmniOS machine, `./build.sh` builds everything. See
[docs/building.md](docs/building.md).

## Repositories

This work:

| What | Where |
| --- | --- |
| Kernel and system | [nwilkens/illumos-joyent, branch `arm64-smartos`](https://github.com/nwilkens/illumos-joyent/tree/arm64-smartos) |
| Platform build and SmartOS tools | [nwilkens/smartos-live, branch `arm64`](https://github.com/nwilkens/smartos-live/tree/arm64) |
| Third-party software | [nwilkens/illumos-extra, branch `arm64`](https://github.com/nwilkens/illumos-extra/tree/arm64) |
| NVIDIA open kernel modules, illumos port for arm64 | [nwilkens/open-gpu-kernel-modules, branch `illumos-aarch64`](https://github.com/nwilkens/open-gpu-kernel-modules/tree/illumos-aarch64) |
| Build guide, firmware scripts, notes | this repository |

The published test images carry a few fixes that are not in these branches
yet.

What it is built on:

| What | Where |
| --- | --- |
| arm64 port of illumos | [richlowe/illumos-gate, branch `arm64-gate`](https://github.com/richlowe/illumos-gate/tree/arm64-gate) |
| ACPI platform support for the port | [r1mikey/illumos-gate](https://github.com/r1mikey/illumos-gate) |
| Bootstrap, toolchain and sysroot | [richlowe/arm64-gate](https://github.com/richlowe/arm64-gate) |
| illumos-joyent, the SmartOS kernel | [TritonDataCenter/illumos-joyent](https://github.com/TritonDataCenter/illumos-joyent) |
| SmartOS | [TritonDataCenter/smartos-live](https://github.com/TritonDataCenter/smartos-live) |
| NVIDIA open GPU kernel modules | [NVIDIA/open-gpu-kernel-modules](https://github.com/NVIDIA/open-gpu-kernel-modules) |
| FreeBSD, source of the `rge` and SMMU drivers that were ported | [freebsd/freebsd-src](https://github.com/freebsd/freebsd-src) |

The kernel branch is a work in progress. Its history will be rewritten into
reviewable branches.

## Layout

- `docs/` how to build, how to run on a Mac, hardware notes.
- `mac/` runs an image in QEMU on a Mac and makes an Alpine zone in it.
- `firmware/` builds the U-Boot and edk2 firmware for bhyve guests.
- `scripts/` the older overlay image, described in
  [docs/overlay-image.md](docs/overlay-image.md). `scripts/spark/` boots and
  tests the DGX Spark.
- `patches/` changes to `richlowe/arm64-gate` that are not upstream.
- `tools/nvsmi/` an early copy of the GPU query tool.
- `media/` the clip.

## Licence

CDDL 1.0, the same as smartos-live. See [LICENSE](LICENSE). Patches carry the
licence of the tree they apply to. `tools/nvsmi` is MIT, like the driver tree
it belongs to; each of its files says so.
