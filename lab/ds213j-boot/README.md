# Synology DS213j SATA boot image

The stock DS213j U-Boot loads a legacy ARM kernel image from the 2,880 KiB `zImage` partition. This recipe builds that single image with a Linux 6.12 ARMv7 kernel, an appended DS213j device tree and an embedded initramfs. U-Boot can keep loading the original DSM ramdisk. The first-stage kernel uses its built-in initramfs even when U-Boot supplies an external one.

The loader searches SATA/SCSI partitions for the ext4 label `DS213J-BOOT`, mounts the selected partition with `ro,noload`, and loads four files from its top-level directory. The files are `zImage` (ARM Linux), `initrd.img`, `board.dtb` and `cmdline`. After unmounting the partition it executes the disk kernel with kexec. It reserves at least 64 MiB from the kernel load address for decompression and relocation before placing the initrd and DTB. On a scan that finds multiple matching filesystems, missing files, or a load failure, it stops and prints the reason to the serial console. The search for a missing boot partition lasts about a minute.

## Build and test

Run these commands from this directory. Use a fresh build directory. The container runs QEMU in software with one CPU and 512 MiB of RAM. Only the image build needs network access.

```bash
docker build --build-arg BUILD_UID="$(id -u)" -t pbs-ds213j-boot:local .
mkdir -m 700 ds213j-build
run_boot() {
    docker run --rm --network none --user "$(id -u):$(id -g)" \
        -v "$PWD:/recipe:ro" -v "$PWD/ds213j-build:/build" pbs-ds213j-boot:local "$@"
}
run_boot /recipe/build.sh
run_boot /recipe/test.sh
```

For an installation with multiple disks carrying the same label, set `BOOT_FS_UUID` to the ext4 UUID of the intended boot partition. Pass `-e BOOT_FS_UUID` to the Docker command for both the build and the tests. The resulting loader requires both that UUID and the label. A second disk with just the label can be installed in either bay. A replacement system disk must retain the selected UUID or use a newly built loader. Set Debian's `root=UUID=…` kernel argument and its fstab entries to the installed filesystems' UUIDs as well.

The flash artifact is `ds213j-build/images/mtd1-kernel.uImage`. The build validates the legacy header, payload size, both CRCs and the appended DS213j device tree. Build outputs belong outside version control. The Dockerfile uses the Debian trixie package repository, whose kernel and package revisions advance over time.

The test builds a SATA probe disk with the ordinary Debian non-LPAE `armmp` kernel, an initramfs with SSH, and a fresh test identity. For QEMU, it copies the exact disk kernel and initramfs and supplies the virt board's DTB and console. QEMU boots the zImage bytes extracted from the checked flash artifact with its own device tree and a conflicting external initramfs. The positive test checks a DHCP lease and a host-key-pinned SSH login. Negative cases cover an absent boot disk and two matching boot filesystems. In UUID mode the tests also boot with a same-label disk in either position and reject the other disk when presented alone. This exercises the ARM handoff on emulated AHCI. The Synology U-Boot, physical Marvell SATA, Ethernet PHY and board power sequencing require a DS213j hardware test.

## Personal diagnostic disk and SSH

Provide the public key for the person who will log in. Generate a separate host identity for each diagnostic disk and keep the personalized disk private.

```bash
mkdir -p -m 700 ds213j-build/ssh
cp ~/.ssh/id_ed25519.pub ds213j-build/ssh/operator.pub
run_boot /recipe/identity.sh /build/ssh/diskstation
run_boot /recipe/probe-disk.sh /build/DS213j-SATA-Diagnose.img /build/ssh/operator.pub /build/ssh/diskstation
```

The disk image contains an MBR and one ext4 boot partition. Its Debian diagnostic initramfs starts Dropbear on port 22, sets the hostname to `ds213j-boot-test` and requests IPv4 by DHCP. Use the lease address from the router. The `operator` account has UID 1000 and a BusyBox shell. Authentication uses the supplied Ed25519 public key. SSH is available after the disk kernel initializes networking. The diagnostic shell runs in RAM. The image contains its private server host key, so distribute the generic recipe separately.

```bash
ssh -o HostKeyAlias=ds213j-boot-test -o StrictHostKeyChecking=yes \
    -o UserKnownHostsFile=ds213j-build/ssh/diskstation.known_hosts \
    operator@DISKSTATION_TEST_IP
```

## Hardware RAM test

Use an expendable SATA disk containing the diagnostic disk image. Remove the production disk while the NAS is powered off. From the existing U-Boot serial prompt, use TFTP to load `mtd1-kernel.uImage` into RAM (for example at `0x02000000`), then boot that RAM address with `bootm`. Configure temporary IP and server addresses for the test LAN. The diagnostic image runs entirely from RAM after the kernel handoff. The first hardware acceptance check is a pinned SSH login followed by `id`, `uname -r` and `cat /proc/device-tree/model`.

The persistent target for the loader is exclusively the factory `mtd1` kernel slot at flash offset `0x0c0000`. Preserve the stock U-Boot, its original boot command, the DSM ramdisk, and the per-device vendor data. The factory boot command can still require a valid external ramdisk header. A persistent install replaces the DSM kernel, so reinserting the DSM disk alone does not restore DSM after a flash change. The original verified flash backup contains the factory kernel. The project supplies no automated flash writer.

[OpenWrt DS213j port and flash layout](https://github.com/openwrt/openwrt/commit/3f7637b)

## Booting a full Debian/PBS installation

Use a separate prepared SATA disk with an ext4 boot partition labeled `DS213J-BOOT` and a Debian armhf root filesystem. Copy its non-LPAE armmp zImage, matching initramfs and DS213j DTB to the boot partition. Put the real root filesystem UUID in `cmdline`, for example `console=ttyS0,115200 root=UUID=<root-fs-uuid> rootwait rw`. The installed initramfs needs the Marvell SATA, SCSI disk and root filesystem drivers. Configure networking, enable the SSH server and install the operator's key in the persistent root filesystem before the first boot. The diagnostic account and host key belong to the separate probe system. Kernel updates should refresh all three boot files together while the disk is offline or otherwise quiescent.
