# DS213j recovery initramfs

The recovery variant boots into RAM and accepts the supplied Ed25519 public key for root over SSH. It loads sata_mv, sd_mod, ext4 and crc32c_generic and includes e2fsprogs mke2fs and util-linux sfdisk. It does not change or mount the SATA disk at startup. The ordinary diagnostic build continues to prohibit root logins.

Build pbs-ds213j-boot:local as described in ../ds213j-boot/README.md. From the repository root build the additional tool image:

```sh
docker build -t pbs-ds213j-recovery:local -f lab/ds213j-debian/Dockerfile.recovery lab/ds213j-debian
```

Mount lab/ds213j-boot at /recipe, a private output directory at /build, and operator public key and unique Dropbear host key read-only at /keys in that container. Run:

```sh
/recipe/probe-disk.sh /build/recovery.img /keys/operator.pub /keys/diskstation --recovery
dd if=/build/recovery.img of=/build/boot.ext4 bs=1M skip=1 status=none
debugfs -R 'dump /initrd.img /build/initrd.img' /build/boot.ext4
```

Use the whole recovery disk with its matching kernel and cmdline. Keep all other drives disconnected. The recovery image contains a unique private host key.

For a local test with the matching operator identity and pin (alias ds213j-boot-test):

```sh
lab/ds213j-debian/test-recovery.sh /private/build/initrd.img /private/build/ds213j.known_hosts /path/to/identity
```

The test boots the non-LPAE Debian kernel with a blank 256 MiB virtio disk, logs in using the supplied key, creates ext4, writes a file, unmounts and reads the file again after a read-only mount. A real SATA check requires booting the recovery kernel on the NAS. The recovery hostname is ds213j-recovery. The disk stays untouched until the administrator explicitly writes to it.
