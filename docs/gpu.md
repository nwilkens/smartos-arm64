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

## GPU work

`nvidia_uvm` contains self-tests that create GPU channels, submit command
buffers, run the copy engine and build GPU page tables. `uvmtest` runs them
through the driver. All 17 that were chosen as safe pass on the GB10, behind
the SMMU with translation and ATS:

```
PASS  gpu_ref_count, pmm_query, pma_stats, gpu_time
PASS  rng_sanity, rb_tree_directed, range_tree_directed,
      range_allocator_sanity, perf_utils_sanity, kvmalloc, page_tree
PASS  rm_mem_sanity, host_sanity, tracker_sanity, push_sanity,
      ce_sanity, mem_sanity
```

`ce_sanity` has the GPU copy and fill memory and checks the result.
`push_sanity` and `host_sanity` submit commands through a channel and wait on
semaphores the GPU writes. A run makes about 34,000 DMA mappings through the
SMMU; all are released, with no SMMU faults.

The tests are off by default. They are enabled with
`uvm_enable_builtin_tests=1;` in `/kernel/drv/nvidia_uvm.conf`, and then only
a process with `sys_config` (root in the global zone) can run them.

## What does not

- NVIDIA ships no GPU user space for illumos on Arm, and lx zones do not
  exist on arm64, so Linux binaries cannot be used. Nothing beyond the
  driver's self-tests runs on the GPU.
- Multi-GPU and peer paths in UVM are not supported by the illumos layer.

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
- Keep the alignment of the physical address in the device address, up to
  2 MB; the driver checks huge-page alignment of device addresses.
- Ask the SMMU driver whether DMA is translated. On arm64 the `nvidia` and
  `nvidia_uvm` modules depend on `drv/smmu`, so an image that carries the
  NVIDIA driver must carry the SMMU driver too, even on hardware without an
  SMMU.
- In UVM: coherent DMA allocations, and `virt_to_page` for UVM's own pages.

Kernel changes were also needed for UVM: the root nexus now honours the
firmware's `dma-coherent` marking, so mappings of cached memory need no cache
maintenance, and `ddi_dma_sync` still issues a barrier on arm64 when it has
no maintenance to do, because illumos drivers rely on it for ordering. NVMe
reads went from 1.9 to 2.5 GiB/s as a side effect, with identical data.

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
