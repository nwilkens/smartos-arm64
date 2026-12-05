# Tools

`nvsmi` and `uvmtest` live in the NVIDIA driver tree, in
[`kernel-illumos/tools`](https://github.com/nwilkens/open-gpu-kernel-modules/tree/illumos-aarch64/kernel-illumos/tools),
because they are built from the driver's own headers and must match the
driver version.

- `nvsmi` prints the GPU's name, driver version, memory, temperature,
  utilisation and clients.
- `uvmtest` registers the GPU with UVM and runs a chosen list of UVM's
  built-in self-tests.

`nvsmi/` here is an early copy of `nvsmi`, kept so the link from the first
announcement still works.
