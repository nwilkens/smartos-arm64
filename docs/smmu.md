# SMMUv3 driver

`smmu` is a new driver for the Arm System Memory Management Unit version 3
(Arm IHI 0070). It is derived from FreeBSD's `sys/arm64/iommu`. The Linux
driver was used as a reference for behaviour only.

It is under review and has known defects. Do not rely on it to confine a
device. See [security.md](security.md).

## What it does

- Attaches one instance to each SMMUv3 node of the ACPI IORT.
- Off by default. With `smmu_enable` set, it takes the SMMU over from the
  firmware. Stream IDs the IORT routes to the SMMU bypass translation; every
  other stream ID aborts and is logged.
- A device named in `smmu_stage1` gets stage 1 translation: its own page
  table, address space ID and I/O address allocator. The firmware-declared
  reserved memory ranges and the interrupt doorbell are mapped one to one.
- With `smmu_ats` set, translated streams answer PCIe ATS translation
  requests (Full ATS), ATS is enabled in the device, and unmap invalidates
  the device's translation cache as well as the SMMU's.
- Hooks in the arm64 root nexus give a translated device I/O addresses for
  its ordinary DDI DMA binds. A bind is mapped at one contiguous I/O address
  range. Other devices take the old path.
- An SMMU found already enabled is taken over with abort set first. On an
  orderly reset the SMMU is disabled and left at abort.

## Boot properties

Set in the loader configuration or at the loader prompt.

| Property | Default | Meaning |
| --- | --- | --- |
| `smmu_enable` | 0 | Take over and enable the SMMUs |
| `smmu_enable_only` | absent | Comma separated register base addresses; limits `smmu_enable` to those instances |
| `smmu_stage1` | absent | Devices to translate, as `segment/bus/device/function` in hex |
| `smmu_ats` | 0 | Enable ATS for translated streams |

For the GPU on the DGX Spark:

```
smmu_enable="1"
smmu_enable_only="0x13000000"
smmu_stage1="f/1/0/0"
smmu_ats="1"
```

## Tested

On the DGX Spark, with only the GPU's SMMU enabled:

- Bypass, then stage 1 with the console framebuffer still working.
- Full ATS; the GPU's firmware boots and the NVIDIA driver initializes.
- Open and close cycles of the GPU with no events or command errors, which
  covers map, unmap and invalidation of the device's translation cache.
- NVIDIA's UVM self-tests on the GPU: about 34,000 mappings per run, all
  released, no faults. The slowest invalidation of the SMMU's and the GPU's
  caches took about 1 ms.

Under QEMU's emulated SMMUv3: fault reporting, rate limiting, and real DMA
through translation for an NVMe device and an e1000e. QEMU does not emulate
ATS, and its virtio devices are not behind the SMMU unless created with
`iommu_platform=on`.

Pure logic (page tables, the I/O address rules, parsers, command encodings)
is also tested as ordinary programs built from the driver sources.

## Reviews

Every change was reviewed against the SMMUv3 and IORT specifications by an
independent reviewer, in eight rounds. Each round's findings were fixed or
written down here before the next hardware run. The fixes included the
failure paths of the takeover, coherency and cache attributes, the stream
table update sequence, the event queue, revocation that fails, handle
lifetime in the root nexus, and the order of enabling and disabling ATS.

## Not done

- Any device other than the GPU on real hardware.
- Split-stage ATS. The hardware supports it; whether the GPU's firmware works
  with it is unknown.
- Shrinking the set of stream IDs in bypass to the devices that exist. That
  needs a hook where the PCI framework initializes a function.
- After a revocation fails, the root nexus keeps the mapping's record but does
  not hold the backing pages itself.
- PCI bridge windows are matched to a domain by PCI segment only, not by bus
  range, so a segment with several bridges is not handled.
- Resources are capped per device, not charged system-wide or per zone.
- A one-page mapping has no guard page after it.
- `ddi_dma_mem_alloc` still applies a driver's address limits to the physical
  pages of a translated device.
- Stage 2, PRI, shared virtual addressing.
- Manual pages for `smmu` and `rtge`.
