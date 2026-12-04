# SmartOS on arm64

Work in progress on running SmartOS (illumos-joyent) on 64-bit Arm hardware.
The first target is the NVIDIA DGX Spark (GB10 SoC, 20 cores, 128 GB, UEFI and
ACPI firmware).

This repository holds the build scripts, patches for the bootstrap tree, and
notes. The kernel and driver source lives in the repositories listed under
"Source trees".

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

Not working or not started:

- GPU. The NVIDIA open kernel modules load and attach; the GPU firmware boot
  does not complete. See [docs/gpu.md](docs/gpu.md).
- SMMUv3 (the Arm IOMMU). A driver is in progress.
- USB (the xHCI controllers are ACPI platform devices with no driver).
- Persistent storage and a real `zones` pool.
- Kernel DTrace on arm64.
- HVM and lx zones, which do not exist on arm64.
- A SmartOS live image built by smartos-live.

Known shortcuts in the kernel tree are listed in
[docs/known-hacks.md](docs/known-hacks.md). Open security questions are in
[docs/security.md](docs/security.md).

## Source trees

| What | Where |
| --- | --- |
| arm64 port of illumos (upstream of this work) | `richlowe/illumos-gate`, branch `arm64-gate` |
| ACPI platform support for the port | `r1mikey/illumos-gate` |
| Bootstrap, toolchain and sysroot | `richlowe/arm64-gate` |
| Kernel for this work | `nwilkens/illumos-joyent` (branches to be published) |
| NVIDIA open kernel modules, illumos port | not yet published |
| SmartOS tools in Rust | `nwilkens/smartos-live`, branch `rust-node-eradication` |

## Layout

- `scripts/` build and image scripts. They assume the layout described in
  [docs/building.md](docs/building.md).
- `patches/` changes to `richlowe/arm64-gate` that are not upstream.
- `docs/` build steps, hardware notes, status of each area.

## Licence

A licence for the scripts and documents in this repository has not been
chosen yet. Patches carry the licence of the tree they apply to.
