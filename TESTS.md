**English** · [Deutsch](TESTS.de.md) · [Overview](README.md)

# Test report, 23 December 2026

## Hardware test using the earlier private installation

The DS213j supplied a complete, unencrypted container backup from its local
Btrfs mirror. The workstation read both dynamic indexes, checked the
configuration and indexes against the manifest and verified the digests of
all 593 payload chunks and two metadata chunks. The payload contained
1,393,025,830 bytes.

On Proxmox VE, we extracted the split PXAR archive with `pxar` in an
unprivileged user namespace. We imported it through `pct restore` with
a new identity, no external network interface, no host mounts and no
autostart. Systemd, Docker and Mosquitto started. Over loopback, the
broker answered MQTT CONNECT with `20 02 00 00` and PINGREQ with `D0 00`.
We removed the test guest and temporary files. The original guest kept
running. The hypervisor received no NAS credentials.

This exercise covered one container and its service. It did not cover
every guest, encrypted backups or full disaster recovery. RC1 still
needs its own hardware test. We left production flash unchanged.

## Repeatable tests

* `scripts/check` tests shell syntax, archive filters, simulated fan and
  button events, panel signals, RTC scheduling and maintenance logic.
  The maintenance tests deliberately simulate failures.
* The loader test in `lab/ds213j-boot` checks the header, CRC, DTB and image
  size. In Docker/QEMU a single matching boot partition must allow SSH
  access. The generic loader must stop if zero or two partitions match.
* The recovery test formats only a disposable 256 MiB virtual disk and
  reads the test file after remounting it.
* The system test boots the disk kernel directly in QEMU. It checks SSH
  key authentication, UID 0, three writable mounts, PBS, a verification
  job on an empty test store and file persistence across a reboot.
  The optional RAID test uses disposable virtual disks.

For the optional RAID test, run the following just before
`test-system.sh` in the [installation guide](AGENTS.md).

```bash
mkdir "$P/debs"
tar -xf "$R/btrfs-armhf.tar" -C "$P/debs"
export BTRFS_TEST_DEBS="$P/debs"
```

QEMU does not emulate Synology U-Boot, the physical SATA power supply
or the MSP430 controller.

## RC1 results

| Test | Result |
|---|---|
| PBS patch on the pinned upstream revision | All 28 files matched the working tree. The API, proxy and manager passed `cargo check` on armhf. See [compiler warnings](BUILD.md#validate-the-arm-toolchain). |
| Loader | 2,918,608 bytes with 30,512 bytes to spare. SSH worked with a single match. The loader stopped with zero or two matches. |
| Recovery disk | Root SSH, `sfdisk`, `mkfs.ext4` and `recovery-write-ok`. |
| Personalized system | `operator` with sudo, root SSH by key, writable ext4 mounts, active swap, SMART tools and PBS verification with `TASK OK`. |
| Reboot | `reboot-write-read-ok` for root, loader and datastore. |
| Two additional test disks | RAID1 for data, metadata and system blocks. Scrub completed without errors. The test reported `btrfs-reboot-ok` and all five error counters were zero on each disk. |
| Archive audit | Both the system and PBS archives passed. The audit includes compressed boot initramfs images. |

The virtual scrub covered just 288 KiB. It tested functionality and
cannot predict throughput on a production mirror.
