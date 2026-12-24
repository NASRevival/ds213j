**English** · [Deutsch](README.de.md)

# Debian and Proxmox Backup Server on the Synology DS213j

This experimental port turns a **DS213j with a single-core Armada 370 and
512 MiB of RAM** into a second backup server. The NAS pulls backups from
another PBS instance, so the hypervisor does not need credentials for the
NAS.

**Source and build instructions only.** RC1 refers to an internal test
build. There are no prebuilt images available for download.

A small kernel in flash loads Linux from SATA. Debian 13 armhf, the
6.12.121-ds213j2 kernel and Proxmox Backup Server 4.2.15 run from disk.
**Installing the flash loader replaces the DSM kernel.** Prepare a
recovery path before you start. We have only tested the DS213j.

| Goal | Guide |
|---|---|
| Install with root SSH access and a recovery plan | [Installation](AGENTS.md) |
| Build PBS, the kernel and Debian | [Build instructions](BUILD.md) |
| Review test coverage and limitations | [Test report](TESTS.md) |
| Prepare a binary release | [Release checklist](RELEASE.md) |

<a id="messwerte-auf-der-ds213j"></a>

## Performance on the DS213j

These measurements come from successful PBS jobs on physical hardware.
The pull jobs copied backups from another PBS server. Direct backups
from Proxmox VE may have different throughput.

| PBS job | Data | Wall time | Throughput |
|---|---:|---:|---:|
| Pull without concurrent verification | 229.39 GiB | 11 h 34 min | 5.65 MiB/s |
| Pull during verification | 66.47 GiB | 7 h 31 min | 2.52 MiB/s |
| Pull during verification | 46.45 GiB | 6 h 27 min | 2.05 MiB/s |
| Verification, bytes read | 2.52 TiB | 79 h 43 min | 9.22 MiB/s |

**We recommend scheduling sync and verification at different times.**
Both pulls that overlapped verification ran more slowly. The workloads
also differed, so these runs cannot isolate the cost of verification.

The table reports pull rates from the PBS job summaries. PBS uses its
internal transfer timer for these rates. Wall time covers the entire job.

Verification reached all 28 backup groups and finished with `TASK OK`.
PBS skipped one locked snapshot and reported no errors in the data it
checked. We calculated read throughput by summing the MiB read across
862 log entries and dividing by total wall time. The decoded data
amounted to about 3.44 TiB, or 12.57 MiB/s.

### Verification without sync

Across 775 verification entries fully outside all three overlapping sync
jobs (including a failed one), PBS read **9.06 MiB/s** and processed
**14.09 MiB/s decoded** (14.77 MB/s). We divided each byte total by
38 h 20 min of summed verification time. We excluded all 87 entries
touching a sync window, including those spanning a boundary. This subset
has a different data mix from the full job above.

A separate Btrfs RAID1 scrub reported 57.70 and 58.39 MiB/s per drive
(115.23 MiB/s combined in the status report) before interruption.
Scrub checks both replicas at the filesystem level. It does not validate
PBS archives or replace restore tests.

## PBS build profiles

The default build uses unmodified upstream PBS sources.
`CONFIG_ARM32=1` enables the ARM port. `CONFIG_DS213J=1` also enables
board-specific optimizations. See the [PBS build profiles](https://github.com/NASRevival/proxmox-backup/tree/master/lab/arm-build).
The RC1 system image targets the DS213j only.

## RC1 build outputs

* `system.tar.zst` contains Debian, the kernel and PBS. Personalize it before use.
* `pbs-armhf.tar.zst` contains three server binaries, termproxy and web assets for custom builds. It is not a Debian package or an update installer.
* `mtd1-kernel.uImage` is the first-stage loader. Use the accompanying device tree to validate it.
* `btrfs-armhf.tar` contains optional tools for offline installation.
* `packages.tsv` lists the Debian packages. Use `SHA256SUMS` to check file integrity.

Build outputs are separate from the source tree. The 42 GiB test layout
uses ext4. The installer never formats a second drive automatically.
You can set up Btrfs RAID1 separately after the system is working.
Initial web access uses an SSH tunnel. Each installation needs its own
SSH keys. There is no default password.

NASRevival is independent of Synology and Proxmox. This port has no
automatic updates for PBS or the board kernel. Use a trusted management
network, keep a separate verified backup and regularly test an isolated
restore.
