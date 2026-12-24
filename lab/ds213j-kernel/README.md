# Debian 13 armhf for DS213j, kernel 6.12.121-ds213j2

The disk kernel includes the S35390A RTC, MV64XXX I2C, Synology variant of
qnap-poweroff, GPIO fan, disk temperature, fixed regulators and SATA. The
DS213j patch selects the Armada 370 output-only function gpo on MPP37 for
SATA1 power. It also mirrors the RTC alarm to INT1 alongside INT2 on this
board. The actual wake signal still needs a timed hardware test.

## Private build

Run from lab with an absolute private working directory in P. Supply the
Debian armmp config as config, the personalized Debian PBS root tar as
base.tar and its working loader initrd.img. Keep the entire work directory
out of git. It contains host keys and build signing material.

```bash
umask 077
mkdir "$P/out"
unmkinitramfs "$P/initrd.img" "$P/init"
test -x "$P/init/init"
docker build -t ds213j-kernel:6.12.121 ds213j-kernel
builder() {
    docker run --rm --network none \
        -v "$PWD/ds213j-kernel:/recipe:ro" -v "$PWD/ds213j-power:/power:ro" \
        -v "$P/config:/base.config:ro" -v "$P/base.tar:/base.tar:ro" \
        -v "$P/init:/init-base:ro" -v "$P/out:/out" ds213j-kernel:6.12.121 "$@"
}
builder /recipe/build
builder bash -ec '/recipe/assemble && chown "$1" /out/root.tar /out/debian-pbs-ds213j2.tar.zst' _ "$(id -u):$(id -g)"
```

Use the pbs-ds213j-boot:local Docker image from ../ds213j-debian.
Supply the absolute paths PIN and KEY for the matching host pin and operator key.

```bash
docker run --rm --network none -v "$P/out:/out" -v "$PWD/ds213j-debian:/recipe:ro" \
    pbs-ds213j-boot:local /recipe/make-test-disk.sh /out/root.tar /out/test.img
ds213j-debian/test-system.sh "$P/out/test.img" "$P/out/boot" "$PIN" "$KEY"
```

QEMU checks SSH, firewall, PBS, empty datastore verification, reboot and
persistence. It bypasses the flash loader and uses virtio and an emulated RTC.
The tar is a fresh installation image. Keep the working loader files and
private PBS configuration separately. Never extract it over a live host.

## Hardware acceptance

* Ensure exactly one ext4 DS213J-BOOT, with the expected loader UUID.
  The GPT name alone does not determine the loader choice. Use persistent
  disk IDs because SATA discovery order may change.
* Check both SATA links after a cold start, regulator ownership of GPIO37
  and GPIO62, UUID mounts, SSH, PBS and disk temperatures.
* Check binding of f1012100.poweroff and 0-0030. Verify the panel changes
  from blinking to steady when SSH and the datastore are ready. The front
  button is untested. Remove the legacy systemd-shutdown hook on upgrades.
* Check NTP, UTC RTC readback and wakealarm for the next full hour (plus 06:50 Europe/Vienna before the pull).
  Verify full power removal and independent wake with a short alarm before
  relying on the schedule. Test WoL separately to distinguish wake sources.
* The idle timer stays disabled until remote provisioning and explicit timer activation.
  Verify a real restore separately. Keep the old image for USB recovery.

## Two-device Btrfs test

Version ds213j2 builds Btrfs and POSIX ACL support into the kernel. The
root archive still defaults to the ext4 installation layout. Keep the
armhf userspace packages alongside the image for offline installation.
Use the private base tar and a new empty directory for the packages.

```bash
mkdir "$P/debs"
tar -xOf "$P/base.tar" ./var/lib/dpkg/status > "$P/status"
docker run --rm -v "$P/status:/target-status:ro" -v "$P/debs:/debs" \
    -v "$PWD/ds213j-kernel:/recipe:ro" ds213j-kernel:6.12.121 /recipe/btrfs-packages
BTRFS_TEST_DEBS="$P/debs" ds213j-debian/test-system.sh \
    "$P/out/test.img" "$P/out/boot" "$PIN" "$KEY"
```

The optional test adds two empty virtio disks to the guest, installs the
packages, creates RAID1 for data and metadata, scrubs it and checks a
persisted file and device error counters after reboot.

## Fresh PBS data volume

Use two dedicated Linux filesystem partitions on different disks, identified
by serial and partition number. Preserve boot, Debian and swap on the system
disk. Remove obsolete storage layers only after checking backups, stopping
PBS and unmounting the old datastore. Formatting discards both partitions.
Use mkfs.btrfs with data and metadata profiles raid1 and label DS213J-PBS.
Confirm data, metadata and system allocation with btrfs filesystem df.
Keep copy-on-write and data checksums enabled. Use the filesystem UUID in
fstab with relatime for PBS garbage collection. Use nofail and a mountpoint
condition on both PBS services so SSH remains available if a drive is lost.
Check both device IDs, a full scrub and a remount before enabling pulls.
An empty datastore needs initialization, including the chunk directory tree.
Keep the remote and sync job configuration on the separate root filesystem.

The native DS213j image uses ds213j-hourly.timer to refresh the single
RTC alarm after each full hour and the extra 06:50 wake. The idle guard
defers automatic shutdown in the final two minutes before a wake.
Earlier one-off alarms take priority. For a diagnostic alarm that expires
while the system stays up, run ds213j-hourly.service again afterwards.
A wake does not force another shutdown. The successful-pull requirement
still applies. Suspend-to-RAM wake depends on board IRQ wiring.

On native DS213j shutdown the existing panel service requests Magic Packet
wake through the Marvell PHY and sends ASCII lowercase L (0x6c) at 9600 8N1
to the MSP430 before the stopping indicator. The kernel sends the final
power-off byte. The independent RTC alarm stays armed. Run `./test-panel`
to check the byte sequence with a mock UART. QEMU cannot emulate the MSP430.

## Cooling, controller and recovery

The native image enables ds213j-thermal and ds213j-button. Both are gated
by the board power controller. Fan control uses the CPU and both drive
temperatures every 20 seconds. The target values are GPIO speed labels.
The fan alarm line pulses while rotating. Counting edges detects loss of
feedback without assuming a fixed number of pulses per revolution.

| Input | Response |
| --- | --- |
| Drive temperatures | Raise fan at 33, 41, 45, 47 and 53 °C |
| CPU temperature | Raise fan at 50, 55, 65, 70 and 75 °C |
| Falling temperatures | Drop each level 3 °C below its threshold |
| Missing temperature or fan signal | Maximum fan speed |
| Three consecutive missing pulse samples | Request orderly poweroff |
| Drive ≥61 °C or CPU ≥95 °C | Request immediate orderly poweroff |

The thermal service has a 90-second systemd watchdog. On service exit it
requests maximum cooling. PID 1 uses the Orion hardware watchdog (180 s).
Kernel panic recovery is set to 60 s. Forced resets can lose pending writes.
Verify actual watchdog countdown and refresh under /sys/class/watchdog/watchdog0.
Do not force a panic or power loss on a live datastore to test recovery.

The button service sets AC recovery with ASCII q on start and stop. A
power-key event (ASCII 0) waits for PBS and the managed scrub to finish
before requesting poweroff. Reset and other bytes are ignored. The normal
panel shutdown path retains WoL. The hourly RTC schedule still applies.

Check systemctl status ds213j-thermal ds213j-button smartmontools and
run sudo /usr/local/lib/ds213j/thermal check for a read-only sample.
Inspect disks with sudo smartctl -x /dev/sda and /dev/sdb. The recipe
does not change drive firmware settings. Rebuild the base image after
adding smartmontools. Run ./test-thermal, ./test-button, ./test-panel and
./test-rtc from this directory. Physical button response and power-loss
recovery require a separate supervised hardware test.
