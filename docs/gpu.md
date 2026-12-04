# GPU status

The GB10's GPU is a PCI device with no video memory of its own. All GPU
memory is system memory.

The driver is the illumos port of NVIDIA's open kernel modules, built for
aarch64. Changes needed so far:

- Accept a GPU with one BAR. The Linux driver calls this a Tegra PCI iGPU and
  skips the framebuffer BAR checks for it.
- Give the firmware heap physically contiguous memory when no IOMMU
  translates for the device. The driver passes the heap to the firmware as a
  base and a size and expects the IOMMU to make it contiguous.
- Read PCI configuration space through the device's root complex, and only on
  buses the host bridge decodes.
- Find NVSwitch devices on the driver's instance list. Walking the device
  tree from attach deadlocks.

## Where it stops

`/dev/nvidia0` attaches. Opening it starts the firmware boot, and the GPU's
security processor rejects the boot command with an error code the open
source does not define.

The same driver version initializes the GPU under Linux on the same machine,
so the cause is on the illumos side. Ruled out by test: memory above 4 GB,
the SMMU blocking the device, the choice of firmware image, CPU cache
contents, and ACPI methods.

The remaining difference is that Linux runs the GPU behind the SMMU with
translation, and illumos has no SMMU driver. An SMMUv3 driver is in progress.

## Firmware

The firmware files are NVIDIA's and are not in any of these repositories.
They come from NVIDIA's driver package of the same version as the modules.
