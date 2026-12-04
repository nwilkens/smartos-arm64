# Security status

SmartOS is a multi-tenant system. This port is not ready for tenants. The
items below are open and none has a decision yet.

## Isolation

1. Only the GPU runs behind the SMMU. Every other bus mastering device can
   still reach all of physical memory.
2. The SMMU driver is new and under review. Reviews so far have found ways
   for its isolation to fail: a device selected for translation could fall
   back to bypass when setup fails, a failed revocation could be reported as
   success, and some failure paths could free memory the device can still
   reach. Fixes are in progress. Until they are done and reviewed again, the
   driver must not be trusted to confine a hostile device.
3. The GPU runs with Full ATS, the mode Linux uses on this machine. With Full
   ATS the device marks its own requests as already translated and the SMMU
   does not check the address. A compromised GPU firmware could reach memory
   it was not given. The host trusts the signed GPU firmware. Split-stage
   ATS, which keeps the check, is planned as hardening and is untested.
4. A DMA bind maps whole pages. Data that shares a page with the start or
   end of a buffer is visible to the device.
5. Stage 1 cannot express write-only access. A buffer the device may write
   is also readable by it.
6. The firmware-declared reserved memory ranges and the interrupt doorbell
   stay mapped one to one for the GPU.

## The GPU driver

7. Access to the GPU device nodes from zones has no defined model yet.
8. A zone that is given the GPU reaches a very large kernel driver and the
   GPU firmware.
9. The driver's control interface answers some queries without privilege:
   the list of processes using the GPU and their memory use, across zones;
   the GPU's physical BAR addresses. One driver setting is first writer
   wins. With world-writable device nodes, any user could start and hold the
   GPU.
10. GPU memory is system memory allocated in the kernel. It is not charged to
    a zone's memory cap.

## The platform

11. Speculative execution mitigations on arm64 have not been audited.
12. Kernel hardening on arm64 (PAN, pointer authentication, BTI, W^X) has not
    been audited.
13. The `rtge` receive path has had no adversarial review or fuzzing.

The bring-up image also allows root logins by SSH key and starts DHCP on
every link. See [known-hacks.md](known-hacks.md).
