# nvsmi

An early copy. The current version, and `uvmtest`, are in
[`kernel-illumos/tools`](https://github.com/nwilkens/open-gpu-kernel-modules/tree/illumos-aarch64/kernel-illumos/tools)
in the driver tree.

A small tool for illumos that queries an NVIDIA GPU through the control
interface of NVIDIA's open kernel modules. It talks to the driver directly
and needs no NVIDIA library.

Output on a DGX Spark running the illumos port of the driver:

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

`nvsmi -v` prints each driver call and its status.

## Status

First version. Run on one GPU model (GB10, aarch64). The x86-64 build
compiles and passes the tests against a fake driver, and has not been run on
x86 hardware.

## Building

It builds against a checkout of the driver source, because the bindings are
generated from the driver's own headers at build time with bindgen. A
compile-time check fails the build if a structure size or ioctl number does
not match what the C compiler produces from the same headers.

Needs: a Rust toolchain, libclang for bindgen (`LIBCLANG_PATH`), and the
driver source of the version the loaded module was built from.

```
NV_ROOT=/path/to/open-gpu-kernel-modules gmake native    # this machine
NV_ROOT=/path/to/open-gpu-kernel-modules gmake aarch64   # cross build
gmake check                                              # tests
```

`aarch64-unknown-illumos` is a tier 3 Rust target, so the cross build uses
`-Zbuild-std`. `CROSS` and `SYSROOT` in the Makefile name the cross compiler
and the arm64 proto area.

In the driver tree it lives at `kernel-illumos/tools/nvsmi`, which is what
the default `NV_ROOT` assumes.

## How it works

1. Open `/dev/nvidiactl` and do the version handshake. The driver refuses a
   client built for another version.
2. Allocate a root client and list the GPUs.
3. Open the GPU's own node, `/dev/nvidiaN`, and hold it. The driver only lets
   a client create a device object for a GPU whose node that process has
   open. Opening it also starts the GPU.
4. Allocate a device and a subdevice, then issue the controls for name,
   memory, temperature, utilisation and clients.
5. Free everything.

## Security notes

It needs access to the driver's device nodes and nothing else. It is not
setuid.

Some of what it prints comes from controls the driver answers without
privilege, including the list of every process using the GPU and its memory
use. On a multi-tenant host, who may open the device nodes decides who can
see that.

## Licence

MIT, the licence of the driver tree it belongs to.
