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

Working on the DGX Spark:

- The illumos-joyent kernel boots from a USB stick into a RAM-disk root.
- 20 CPUs online, 128 GB of memory, console on the firmware framebuffer.
- Internal NVMe is visible and readable. Nothing writes to it yet.
- Ethernet through `rtge`, a new driver for the Realtek RTL8127, ported from
  FreeBSD's `rge`.
- A `joyent-minimal` zone installs and boots on a memory-backed pool.
- The Rust rewrites of the SmartOS tools (`vmadm`, `imgadm` and others)
  cross-compile and run.
- `smmu`, a new Arm SMMUv3 driver, with stage 1 translation and PCIe ATS for
  a selected device. See [docs/smmu.md](docs/smmu.md).
- The GB10 GPU initializes under the illumos port of NVIDIA's open kernel
  modules, behind the SMMU. It answers queries from user space and runs
  command and copy-engine work: the 17 UVM self-tests that were run all
  pass. See [docs/gpu.md](docs/gpu.md).
- `nvsmi` and `uvmtest`, small tools in Rust that talk to the NVIDIA driver
  directly. See [tools](tools).

Not working or not started:

- GPU compute from user space. There is no CUDA or other GPU user space for
  illumos on Arm, so nothing beyond the driver's own self-tests runs on the
  GPU yet.
- The SMMU for any device other than the GPU. NVMe and Ethernet still run
  with their SMMU left as the firmware set it.
- The four ConnectX-7 ports. `mlxcx` is not built for arm64 and does not list
  the ConnectX-7.
- USB (the xHCI controllers are ACPI platform devices with no driver).
- Persistent storage and a real `zones` pool.
- Kernel DTrace on arm64.
- HVM and lx zones, which do not exist on arm64.
- A SmartOS live image built by smartos-live.

Known shortcuts in the kernel tree are listed in
[docs/known-hacks.md](docs/known-hacks.md). Open security questions are in
[docs/security.md](docs/security.md).

## Repositories

This work:

| What | Where |
| --- | --- |
| Kernel: boot fixes, `rtge`, PCI fixes, zone enablement, the `smmu` driver | [nwilkens/illumos-joyent, branch `arm64/spark-wip`](https://github.com/nwilkens/illumos-joyent/tree/arm64/spark-wip) |
| NVIDIA open kernel modules, illumos port for arm64 | [nwilkens/open-gpu-kernel-modules, branch `illumos-aarch64`](https://github.com/nwilkens/open-gpu-kernel-modules/tree/illumos-aarch64) |
| `nvsmi`, `uvmtest` | [`kernel-illumos/tools`](https://github.com/nwilkens/open-gpu-kernel-modules/tree/illumos-aarch64/kernel-illumos/tools) in the driver tree; an early copy of `nvsmi` is in [tools/nvsmi](tools/nvsmi) |
| SmartOS tools in Rust | [nwilkens/smartos-live, branch `rust-node-eradication`](https://github.com/nwilkens/smartos-live/tree/rust-node-eradication) |
| Build scripts, patches, notes | this repository |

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

The kernel branch is a work in progress snapshot. It includes the shortcuts
in [docs/known-hacks.md](docs/known-hacks.md), its history will be rewritten
into reviewable branches, and the SMMU driver in it is still under review.

## Layout

- `scripts/` build and image scripts. They assume the layout described in
  [docs/building.md](docs/building.md). `scripts/spark/` boots and tests
  the DGX Spark.
- `patches/` changes to `richlowe/arm64-gate` that are not upstream.
- `docs/` build steps, hardware notes, status of each area.
- `tools/nvsmi/` an early copy of the GPU query tool.
- `media/` the clip.

## Licence

CDDL 1.0, the same as smartos-live. See [LICENSE](LICENSE). Patches carry the
licence of the tree they apply to. `tools/nvsmi` is MIT, like the driver tree
it belongs to; each of its files says so.
