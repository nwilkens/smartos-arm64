# Known hacks

Shortcuts taken to get the system up. Each needs a real fix.

| Hack | Why it is there | Real fix |
| --- | --- | --- |
| UFS `fs_ronly` assertion replaced with a no-op | The arm64 HAT marks any accessed writable mapping as modified, which trips the assertion on a read-only RAM-disk root | Track modification properly in the arm64 HAT |
| AMU frequency read skipped (`spark_skip_amu`) | Reading the AMU counters faults under the Spark firmware | Probe for usable counters and fall back |
| Framebuffer debug markers in early boot | There is no serial console to debug with | Remove |
| I/O port access stubs | Some shared code expects x86 port I/O | Remove the callers on arm64 |
| RAM-disk root from a UFS image | No persistent storage is used yet | SmartOS live image |
| Device tables come from the base image | The tree's arm64 `device_policy`, `minor_perm`, `name_to_major` and `driver_aliases` are stubs; the base image's build fills them with `add_drv`. An image built from the tree's files alone would lack privilege checks on `/dev/ip`, `/dev/kmem` and others | Ship complete arm64 tables in the tree before a live image |
| Root SSH key and DHCP script in the image | Bring-up access | Normal SmartOS configuration |
| `zones` pool on a memory-backed device | The internal NVMe holds the installed OS and is left alone | Real pool once storage is settled |
| NVIDIA modules and firmware copied in and loaded by hand after boot | They are not part of the image | Package them |
