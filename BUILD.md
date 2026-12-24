**English** · [Deutsch](BUILD.de.md) · [Overview](README.md)

# Build from source

Use a Linux x86-64 workstation with Docker, Bash, Git, zstd, OpenSSH,
Python 3 and initramfs-tools-core. Run QEMU only in Docker. Build artifacts
can contain keys, so use `umask 077` and fresh directories. Debian and
Proxmox package repositories change over time. Archive the package mirrors,
compiler versions, container digests and source revisions if you need to
repeat a build. RC1 has not been shown to be bit-for-bit reproducible.

## 1. Build PBS and collect web assets

Clone [proxmox-backup](https://github.com/NASRevival/proxmox-backup),
[backup-builder](https://github.com/NASRevival/backup-builder) and
[ds213j](https://github.com/NASRevival/ds213j) into sibling directories.
The PBS fork selects the DS213j profile and CPU flags. The builder provides
the Docker toolchain. Start in `ds213j` and set `KEY` to the path of your
local Ed25519 key. This step uses only the public file at `$KEY.pub`.

```bash
set -euo pipefail
umask 077
CONFIG_DS213J=1 ../proxmox-backup/lab/arm-build/configure build/pbs
../backup-builder/build build/pbs
../backup-builder/build build/pbs test --release -p pbs-datastore --lib fixed_index::tests::test_grow_to_multiples_of_chunk_size
git clone https://git.proxmox.com/git/pve-xtermjs.git build/pbs/target/pve-xtermjs
git -C build/pbs/target/pve-xtermjs checkout --detach 57c1ad7c6937b7a6e42733c4938330866c36ba5c
../backup-builder/build build/pbs termproxy build --release
install -m 755 build/pbs/target/arm-lab/arm-unknown-linux-gnueabihf/release/proxmox-termproxy build/pbs/target/arm-lab/termproxy
scripts/inputs "$KEY.pub"
```

Debian build inputs are now in `build/input`. The selected PBS commit
is recorded in `build/pbs/lab/profile`.

## 2. Prepare Debian and the board kernel

1. Set up the [ARM VM](https://github.com/NASRevival/backup-builder/tree/main/lab/armv7).
   Enlarge its virtual system disk first if needed. Copy `build/input` to
   `/var/tmp/ds213j-input` and `lab/ds213j-debian` to `/var/tmp/recipe`
   in the guest over SSH.
2. Run the [bootstrap steps](lab/ds213j-debian/README.md) from
   `/var/tmp/recipe`. The VM needs network access to Debian trixie.
   Do not boot the new installation before exporting it. Transfer
   `ds213j-root.tar.zst` securely back to the workstation.
3. In the repository root, prepare the files below. The archive must
   contain exactly one armmp kernel.

```bash
P=$PWD/build/kernel
mkdir -p "$P"
zstd -dc ds213j-root.tar.zst > "$P/base.tar"
tar -xOf "$P/base.tar" ./boot/loader/initrd.img > "$P/initrd.img"
tar --wildcards -xOf "$P/base.tar" './boot/config-*-armmp' > "$P/config"
test -s "$P/config"
cd lab
```

Follow [Private build](lab/ds213j-kernel/README.md) through
`builder /recipe/assemble` and the ownership change. The builder uses
`linux-source-6.12` version `6.12.121-1`. If unavailable, use a matching
archived Debian mirror. Always replace the kernel, DTB and initramfs
together. Stay in `lab` for the first command below. Test the personalized
system after packaging.

## 3. Build the loader, package the image and test it

```bash
cd ..
docker build --build-arg BUILD_UID="$(id -u)" -t pbs-ds213j-boot:local lab/ds213j-boot
mkdir build/loader
docker run --rm --network none --user "$(id -u):$(id -g)" \
  -v "$PWD/lab/ds213j-boot:/recipe:ro" -v "$PWD/build/loader:/build" \
  pbs-ds213j-boot:local bash -ec '/recipe/build.sh && /recipe/test.sh'
scripts/package "$P/out/root.tar" dist
cp build/loader/images/{mtd1-kernel.uImage,armada-370-synology-ds213j.dtb} dist/
for f in dist/*.tar.zst; do zstd -dc "$f" | python3 scripts/audit.py; done
```

To include optional [offline packages](lab/ds213j-kernel/README.md),
follow the **Two-device Btrfs test** instructions from the `lab` directory.
Return to the repository root. Skip the first line below if you did not
build those packages. Always generate the checksums.

```bash
tar -C "$P/debs" -cf dist/btrfs-armhf.tar .
(cd dist && sha256sum -- *.tar* *.dtb *.uImage packages.tsv > SHA256SUMS)
```

Follow [section 2 of the installation guide](AGENTS.md#2-personalize-debian-and-the-recovery-disk)
with `R=$PWD/dist` and a fresh test identity. Repeat the tests and secret
checks before every release. Never generate distribution images from a
system that has already booted. The archive filter is only one part of
the review.

## Validate the ARM toolchain

An offline `cargo check` for `arm-unknown-linux-gnueabihf` provides early
feedback. You still need to link the binaries and boot the system.
The Rust compiler warns about several ARM feature flags, including
`vfp3d16` and `hwdiv`, and reports a future incompatibility in
`num-bigint-dig 0.8.4`. After changing toolchains, inspect the generated
ARM instructions and repeat the boot test with NEON and VFP-D32 disabled.
Run QEMU inside Docker.
