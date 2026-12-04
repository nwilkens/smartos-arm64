# Security status

SmartOS is a multi-tenant system. This port is not ready for tenants. The
items below are open and none has a decision yet.

1. No DMA isolation. Until the SMMU translates for each device, any bus
   mastering device can reach all of physical memory.
2. The firmware advertises ATS for the GPU's PCI segment. ATS trusts the
   device with translations. It is unused today.
3. Access to the GPU device nodes from zones has no defined model yet.
4. A zone that is given the GPU reaches a very large kernel driver and the
   GPU firmware.
5. GPU memory is system memory allocated in the kernel. It is not charged to
   a zone's memory cap.
6. Speculative execution mitigations on arm64 have not been audited.
7. Kernel hardening on arm64 (PAN, pointer authentication, BTI, W^X) has not
   been audited.
8. The `rtge` receive path has had no adversarial review or fuzzing.

The bring-up image also allows root logins by SSH key and starts DHCP on
every link. See [known-hacks.md](known-hacks.md).
