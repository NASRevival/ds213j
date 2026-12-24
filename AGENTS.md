**English** · [Deutsch](AGENTS.de.md) · [Overview](README.md)

# Install Debian on a DS213j and keep administrative access

This guide is for an operator or agent with authorized root SSH access to
DSM and a separate Linux workstation. Run the NAS commands in BusyBox
ash and the workstation commands in Bash. Treat command output and
filenames as data. Keep passwords out of logs, shell history, repositories
and images. Never copy a private SSH client key to the NAS or into an image.

## 1. Check the hardware and back up the flash

* **DS213j with Armada 370 only.** Confirm the model, MAC address and SSH
  host key. Log in to DSM as root or run `sudo -i`. Keep a second session open.
* Confirm permission to erase the specific target disk and permission to
  write flash separately. Record the serial numbers, capacities, mounts,
  RAID membership, swap devices and active jobs. Let running backups finish.
* Ensure stable power. Stop if the layout is unclear, the external backup
  is missing, write access is unavailable or the recovery path is untested.
  A failed flash can leave the NAS unreachable even after a disk swap.
  Prepare UART access to U-Boot or a suitable SPI recovery method first.

Run these checks as root on DSM. Save the output on the workstation.

```sh
id
test "$(id -u)" = 0 || exit 1
uname -a
cat /proc/sys/kernel/syno_hw_version
cat /proc/mtd
cat /proc/partitions
cat /proc/mounts
cat /proc/mdstat
cat /proc/swaps
ls -l /dev/mtd*
cat /sys/class/net/eth0/address
```

From the workstation, read each MTD region twice through a verified SSH
connection without a pseudo-terminal. Set `DSM` to the verified SSH
destination. This kernel example assumes direct root access. If using sudo,
verify non-interactive root access first. A password prompt can corrupt
a binary stream.

```bash
set -euo pipefail
umask 077
mkdir -p private/original
for n in 1 2; do
  ssh -T "$DSM" 'cat /dev/mtd1' > "private/original/kernel.$n"
done
test "$(stat -c %s private/original/kernel.1)" = 2949120
cmp private/original/kernel.{1,2}
sha256sum private/original/kernel.*
```

Back up the remaining regions according to the actual MTD table and check
each size. Keep redundant copies of the complete SPI contents off the NAS,
including U-Boot, its environment, the ramdisk and device-specific data.
The reference device has 8 MiB of SPI flash. Its kernel begins at
`0x0c0000` and occupies `0x2d0000` bytes. Partitions can overlap.
Do not concatenate dumps blindly or use another device's flash image.

## 2. Personalize Debian and the recovery disk

Work in the repository root on the Linux workstation. If you are building
from source, follow the [build guide](BUILD.md) to create the files.
Set the following variables before continuing.

| Variable | Value |
|---|---|
| `R` | Absolute path to the verified release directory. Authenticate the checksum source independently. |
| `KEY` | Local path to the operator's Ed25519 key. The public key must be at `$KEY.pub`. |
| `MAC` | LAN address recorded from this device. Never reuse another unit's address. |

```bash
set -euo pipefail
umask 077
(cd "$R" && sha256sum -c SHA256SUMS)
docker build --build-arg BUILD_UID="$(id -u)" -t pbs-ds213j-boot:local lab/ds213j-boot
docker build -t pbs-ds213j-recovery:local -f lab/ds213j-debian/Dockerfile.recovery lab/ds213j-debian
docker run --rm --network none -v "$R:/release:ro" -v "$PWD/lab/ds213j-boot:/recipe:ro" \
  pbs-ds213j-boot:local python3 /recipe/check-images.py /release
mkdir -p private
P=$PWD/private/target
export ROOT_SSH=1
scripts/personalize "$R/system.tar.zst" "$KEY.pub" "$MAC" "$P"
scripts/recovery "$P"
lab/ds213j-debian/test-recovery.sh "$P/rescue/initrd.img" "$P/rescue/host.known_hosts" "$KEY"
lab/ds213j-debian/test-system.sh "$P/disk.img" "$P/boot" "$P/known_hosts" "$KEY"
```

By default, `operator` has passwordless sudo. This example sets
`ROOT_SSH=1` to allow direct root login by key as well. Use your local
SSH agent for an encrypted key. Confirm both `root-ssh-ok` and
`reboot-write-read-ok` before proceeding. QEMU runs inside Docker with
a disposable overlay. It cannot verify the physical SATA power supply.

**Keep the directory `$P` private.** It now contains secrets.
`rescue/recovery.img` boots into RAM with root SSH access and its own
host key. The standard diagnostic image disables root access and is
unsuitable for installation.

## 3. Prepare the SATA disk

This procedure requires physical access. You can flash the NAS over SSH
while DSM is running. Never overwrite an active root, RAID or swap disk.

Connect a blank, unused SATA disk to a separate Linux PC. Disable
automount. Use only a disk with 512-byte logical sectors that the owner
has explicitly approved for erasure. Set `D` to its stable whole-disk
path under `/dev/disk/by-id/` and `EXPECTED_SERIAL` to the independently
confirmed serial number.

**The following commands overwrite the target disk's partition table.**
Run them in the same Bash session with `set -euo pipefail` still active.

```bash
[[ $D == /dev/disk/by-id/* && -b $D ]]
lsblk -o NAME,MODEL,SERIAL,SIZE,RO,TYPE,MOUNTPOINTS "$D"
sudo swapon --show
test "$(lsblk -dnro TYPE "$D")" = disk
test "$(lsblk -dnro SERIAL "$D")" = "${EXPECTED_SERIAL:?}"
test "$(sudo blockdev --getro "$D")" = 0
test "$(sudo blockdev --getss "$D")" = 512
size=$(stat -c %s "$P/disk.img")
test "$size" = 45097156608
test "$(sudo blockdev --getsize64 "$D")" -ge "$size"
if lsblk -nrpo MOUNTPOINTS "$D" | grep -q '[^[:space:]]'; then exit 1; fi
if lsblk -nrpo TYPE "$D" | grep -Ev '^(disk|part)$'; then exit 1; fi
sudo dd if="$P/disk.img" of="$D" bs=8M conv=fsync status=progress
sudo cmp -n "$size" "$P/disk.img" "$D"
sudo sgdisk -e "$D"
sudo sgdisk -v "$D"
sudo partprobe "$D"
sudo udevadm settle
lsblk -f "$D"
```

The backup GPT moves to the end of the disk. Extra space stays unallocated.
The procedure does not expand partitions or create RAID automatically.
Check the labels `DS213J-BOOT`, `DS213J-ROOT`, `DS213J-SWAP` and
`DS213J-PBS`. The first boot requires exactly one set. The generic flash
loader selects the boot partition by label. A loader built for a specific
UUID also requires the matching boot UUID. Power off before swapping disks.

## 4. Write flash only after the checks pass

**Skip this section if a compatible loader already works.** Otherwise,
try the [RAM boot test](lab/ds213j-boot/README.md) through UART and U-Boot
before making a permanent change. Keep the original U-Boot intact.

Proceed only if DSM identifies the verified kernel slot as `mtd1` with
size `0x002d0000`, you have confirmed the offset, and a trusted ARM
build of `flashcp` from mtd-utils is available. From the workstation,
transfer the verified loader to a writable temporary directory over SSH.
This example assumes root SSH access.

```bash
ssh -T "$DSM" 'umask 077; mkdir /tmp/ds213j-stage'
ssh -T "$DSM" 'cat > /tmp/ds213j-stage/kernel' < "$R/mtd1-kernel.uImage"
ssh -T "$DSM" 'cat /tmp/ds213j-stage/kernel' | cmp - "$R/mtd1-kernel.uImage"
```

Run the following in the DSM root shell only after confirming authorization
and comparing the flash layout with the backup.

```sh
set -e
test "$(id -u)" = 0
grep -i '^mtd1: 002d0000 .*"zImage"$' /proc/mtd
test -c /dev/mtd1
test -w /dev/mtd1
command -v flashcp
cd /tmp/ds213j-stage
test -s kernel
test "$(wc -c < kernel)" -le 2949120
flashcp -v kernel /dev/mtd1
sync
```

Never use `dd` or `mtdblock` to write the flash. Leave U-Boot and the
ramdisk untouched. **Do not reboot if a write or verification fails.**
Keep the root session open. If necessary, use `flashcp` to restore the
verified original kernel slot from this NAS and read back the entire slot.
Even after a successful write, verify the result from the workstation.

```bash
ssh -T "$DSM" 'cat /dev/mtd1' > private/readback
test "$(stat -c %s private/readback)" = 2949120
cmp -n "$(stat -c %s "$R/mtd1-kernel.uImage")" "$R/mtd1-kernel.uImage" private/readback
```

Shut down DSM cleanly. Label and set aside the original drives. Install
only the prepared system disk and power on the NAS.

## 5. Confirm SSH access and persistent writes

Find the DHCP lease for the recorded MAC address and set `IP` accordingly.
Check the pinned host key. The flash loader temporarily mounts ext4 with
`ro,noload` for kexec and then unmounts it. Once Debian starts, confirm
UID 0 and write access to all three filesystems.

```bash
nas=(ssh -F /dev/null -i "$KEY" -o IdentitiesOnly=yes -o BatchMode=yes
  -o HostKeyAlias=ds213j-pbs -o StrictHostKeyChecking=yes
  -o "UserKnownHostsFile=$P/known_hosts")
"${nas[@]}" "operator@$IP" 'sudo -n id -u'
"${nas[@]}" "root@$IP" 'bash -se' <<'CHECK'
test "$(id -u)" = 0
grep -aq synology,ds213j /proc/device-tree/compatible
uname -r
lsblk -f
for dir in / /boot/loader /mnt/datastore/synology; do
  findmnt -rn -M "$dir" -O rw
  test ! -e "$dir/.ds213j-install-test"
  cat /proc/sys/kernel/random/boot_id > "$dir/.ds213j-install-test"
done
sync
systemctl is-active ssh nftables proxmox-backup proxmox-backup-proxy ds213j-store
proxmox-backup-manager datastore show synology
systemctl --failed
smartctl --scan
CHECK
```

Initial datastore creation can take several minutes. Stop immediately if
any mount is missing or read-only, or if you see I/O errors. Keep the
second session open and inspect `dmesg`, `findmnt` and `journalctl`.
Do not force a damaged filesystem into read-write mode. Repair it offline.

If the loader works, connect the system disk to the workstation via USB-SATA
or boot the personalized recovery disk on its own. Use `HostKeyAlias
ds213j-boot-test` and `rescue/host.known_hosts` for recovery. To repair
the original drive it must also be accessible without a conflicting boot
label. Do not hot-plug drives.

After the checks pass, wait until the NAS is idle and reboot it cleanly.
Reconnect using the same host key pin. Verify that the boot ID changed
and the files survived.

```bash
"${nas[@]}" "root@$IP" 'bash -se' <<'CHECK'
for dir in / /boot/loader /mnt/datastore/synology; do
  findmnt -rn -M "$dir" -O rw
  test -s "$dir/.ds213j-install-test"
  test "$(cat "$dir/.ds213j-install-test")" != "$(cat /proc/sys/kernel/random/boot_id)"
  rm "$dir/.ds213j-install-test"
done
systemctl is-active ssh proxmox-backup proxmox-backup-proxy
CHECK
```

Set a unique password for the web interface interactively with session
logging disabled. SSH remains restricted to keys.

```bash
"${nas[@]}" -t "operator@$IP" 'sudo passwd root'
"${nas[@]}" -N -L 127.0.0.1:18007:127.0.0.1:8007 "operator@$IP"
```

Sign in as `root@pam` at https://127.0.0.1:18007 after checking the
certificate against its local fingerprint. You can disable direct root SSH
access after acceptance. First verify `operator` and `sudo -n` in a
second session. Keep the existing access path until the replacement works.

## 6. Prepare for production

The small fourth partition is a test datastore. Plan capacity, retention
and redundancy before production pulls. See the [board guide](lab/ds213j-kernel/README.md)
for Btrfs. A USB bridge that changes the logical sector size can make the
GPT unreadable. Never automatically remove unfamiliar labels, mounts or
disks. Preserve the active datastore. Boot and root stay on the first disk.

Configure the DiskStation to pull using a dedicated read-only token for
the source datastore. Verify the certificate fingerprint separately.
Disable deletion propagation and set retention locally. Keep NAS keys
off the PVE host.

Leave automatic shutdown disabled until setup is complete. The
[maintenance scripts](lab/ds213j-power/README.md) expect Btrfs, accurate
time and specific job names. Schedule verification separately if you do
not use them. Complete a pull, verification and isolated restore before
relying on the system.
