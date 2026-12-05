# GPU status

The GB10's GPU is a PCI device with no video memory of its own. All GPU
memory is system memory.

The driver is the illumos port of NVIDIA's open kernel modules (615.71.09),
built for aarch64.

## What works

- The `nvidia`, `nvidia_modeset` and `nvidia_uvm` modules load on arm64.
- Opening the device boots the GPU's firmware and the driver initializes
  (`RmInitAdapter succeeded`).
- A user space client can query it. Output of `nvsmi` on the machine:

  ```
  driver       615.71.09

  GPU 0x100  PCI 0000:01:00
    product      NVIDIA GB10
    memory       n/a (no framebuffer, the GPU uses system memory)
    temperature  41 C
    utilisation  gpu 1%  memory 0%
    processes    1
      pid 101625   0 MiB  (nvsmi)
  ```

## What does not

- No workload has run on the GPU.
- `nvidia_modeset` and `nvidia_uvm` load and their device nodes open, but
  nothing has used them yet.
- NVIDIA ships no user space for illumos on Arm, and lx zones do not exist on
  arm64, so Linux binaries cannot be used.

## Why it needed an SMMU driver

The GB10's security processor does not read its boot image from the address
the driver hands it. It asks the IOMMU to translate that address first, with
a PCIe ATS translation request. With the SMMU off, or on in bypass, nothing
answers, and the firmware rejects the boot command with an error code the
open source does not define.

With the GPU's stream in stage 1 translation and ATS enabled, the firmware
boots. Linux on this machine runs with `iommu.passthrough=0` for the same
reason.

This was found by running the new SMMU driver in bypass: the refused
translation requests show up as `F_BAD_ATS_TREQ` events for the GPU's stream
at the address of the boot image.

## Changes to the driver

None to the resource manager's source. All changes are in the illumos OS
layer (`kernel-illumos/`) and two makefiles:

- Build for aarch64; map and copy device memory correctly for Arm; no I/O
  ports.
- Accept a GPU with one BAR. The Linux driver calls this a Tegra PCI iGPU and
  skips the framebuffer BAR checks for it.
- Read PCI configuration space through the device's root complex, and only on
  buses the host bridge decodes.
- Find NVSwitch devices on the driver's instance list. Walking the device
  tree from attach deadlocks.
- Allocate memory without an address limit when an IOMMU remaps the device.

The driver detects IOMMU remapping by itself at attach, by binding a page and
comparing the address it gets with the physical address.

## nvsmi

A small tool in Rust that talks to the driver's control interface directly.
Source: [tools/nvsmi](../tools/nvsmi).
Bindings are generated from the driver's own headers at build time, with
compile-time checks on every structure passed to the driver. It builds for
x86-64 and aarch64.

A client has to hold the GPU's own device node open before the driver lets it
create a device object. Linux enforces the same rule.

## Firmware

The firmware files are NVIDIA's and are not in any of these repositories.
They come from NVIDIA's driver package of the same version as the modules.
