# DGX Spark hardware notes

Facts found while bringing the system up. They come from the ACPI tables and
from running Linux and illumos on one unit.

## Platform

- GB10 SoC: 10 Cortex-X925 and 10 Cortex-A725 cores (ARMv9.2).
- UEFI 2.9 and ACPI only. No device tree.
- PSCI through SMC. The kernel is entered at EL2 with VHE.
- GICv3 with an ITS. The ITS uses 24-bit device IDs, which needs a two-level
  device table.
- No BMC. The UART is a MediaTek 16550 type that is not brought out.
- SBSA generic watchdog. The firmware arms it before handing off.

## PCI

Each PCI segment is its own root complex with its own ECAM region.

| Segment | Device |
| --- | --- |
| 0, 2 | ConnectX-7, two ports each (no driver yet) |
| 4 | NVMe |
| 7 | Realtek RTL8127 10GbE |
| 9 | MediaTek MT7925 WiFi |
| 0xf | GPU (10de:2e12), buses 0 and 1 only |

The GPU has a single 64 MB BAR and no framebuffer BAR. Its host bridge
offers one small memory range and no prefetchable range.

The six xHCI controllers are ACPI platform devices, not PCI.

## SMMU

Three SMMUv3 instances. The firmware leaves all three disabled.

| Base | Serves |
| --- | --- |
| 0x13000000 | PCI segment 0xf (the GPU). Stream ID equals the PCI requester ID. |
| 0x13800000 | PCI segments 0 to 0xe and the USB controllers. Stream ID is 0x10000 * (segment + 1) + requester ID. |
| 0x14900000 | 19 named platform components, no PCI |

All three report SMMUv3.2 with stage 1 and stage 2, ATS, PRI, 32 stream ID
bits, 40-bit output addresses and coherent access. Split-stage ATS is
available.

The IORT declares two reserved memory ranges that must stay identity mapped
for the GPU: 0xa1600000-0xb97fffff and 0x280000000-0x302ffffff. The second
holds the firmware framebuffer the console uses.

The GPU's root complex is marked ATS capable, and the GPU needs it: its
security processor issues ATS translation requests for its boot image. See
[gpu.md](gpu.md).

The firmware resets the SMMUs on every reset, warm or by watchdog, so an
operating system always receives them disabled.

On this machine the SMMU nodes attach before the PCI root complexes, so a
translated stream is in place before any PCI driver can start DMA.

## Problems the hardware exposed in the arm64 port

- The loader flushed the data cache across the whole gap between the kernel
  and its boot data. With this much memory the gap is gigabytes.
- The cache set/way routines read the cache size register in the old layout.
  These cores use the FEAT_CCIDX layout.
- Early boot mapped the firmware framebuffer twice.
- The ITS driver assumed a flat device table.
- PCI bridge windows were sized and aligned larger than the host bridge
  could supply, and only the first memory range of a host bridge was used.
- Reading the AMU frequency counters faults under this firmware.
- `psrinfo` reports every core as a Cortex-A725. Ten are Cortex-X925.
