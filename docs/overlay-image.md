# The older overlay image

The build is a cross build on an x86 illumos host. It was done on OmniOS
r151060 with 16 cores and 32 GB of memory.

## Layout the scripts expect

| Path | Contents |
| --- | --- |
| `/build/arm64-gate` | `richlowe/arm64-gate`, built once for the toolchain, sysroot and a base root image |
| `/build/joyent-arm64/illumos-joyent` | the kernel tree |
| `/build/joyent-arm64/env/aarch64` | the nightly environment file |
| `/build/joyent-arm64/tools` | `build_overlay_image.sh`, `overlay.py`, `zone-smoke.sh` from `scripts/` |
| `/build/joyent-arm64/out` | image output |

## Steps

1. Build `richlowe/arm64-gate` by its own instructions. It needs illumos
   `make`, not GNU make.
2. Apply `patches/arm64-gate-spark-image.patch` to it. Then build the base
   RAM-disk root:

   ```
   SPARK_RAMDISK=1 SPARK_AUTHORIZED_KEYS=/path/to/key.pub tools/build_image.sh
   ```

   The image starts DHCP on every link and allows root SSH logins with that
   key. That is a bring-up convenience and is not how a release would work.
3. Build the kernel tree: `scripts/build-kernel.sh`. The nightly exits
   non-zero because of packaging warnings even when the build is good; check
   the log.
4. Build the USB image: `ksh scripts/build_overlay_image.sh`. It overlays the
   kernel tree's proto area on the base root and writes
   `out/spark-usb.img`.

The image is a FAT file system holding the loader, the kernel and a gzip
compressed UFS RAM disk that becomes the root file system.

## Testing in QEMU

`scripts/qemu-run.sh` starts QEMU's `virt` machine with UEFI, ACPI, GICv3 with
an ITS, and an NVMe disk. That is close enough to the Spark to catch most boot
problems. Do not run QEMU and a nightly build at the same time on a small
host: both use a lot of `/tmp`.

## Testing on the DGX Spark

`scripts/spark/` has the loop used during bring-up. Copy
`spark.conf.example` to `spark.conf` and fill it in. `spark.conf` is not
committed.

- `spark-boot.sh NAME` writes the build host's image to the USB stick, turns
  on the SMMU for the GPU, boots illumos once and saves the SMMU log.
- `spark-gpu-test.sh NAME` installs the NVIDIA modules and firmware, opens
  and closes the GPU, and runs `nvsmi` and the UVM self-tests.
- `hwdump.sh` is a read-only hardware inventory to run on a machine's Linux,
  for preparing drivers for hardware that is not at hand.

A cycle takes about five minutes. The firmware resets the SMMUs on every
reset, and the boot entry is one-shot, so a bad build returns to the
installed Linux by itself.

## Booting the DGX Spark

1. Disable Secure Boot in the firmware setup.
2. Write the image to a USB stick.
3. Select the stick for one boot with `efibootmgr -n` from the installed OS,
   then reboot. A one-shot boot entry means a failed boot returns to the
   installed OS by itself.

To run the GPU, add the SMMU boot properties from [smmu.md](smmu.md) to
`boot/conf.d/` on the stick, then load the NVIDIA modules after boot.

The Spark has no reachable serial port and no BMC. The kernel arms the SBSA
watchdog from early boot, so a hang resets the machine. The loader variable
`spark_wdt` sets the timeout in seconds per stage; 0 disables it.
