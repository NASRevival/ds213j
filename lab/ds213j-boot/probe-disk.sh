#!/bin/bash
set -euo pipefail
umask 022
if [[ $# != 3 && ! ( $# == 4 && $4 == --recovery ) ]]; then
    echo "Usage: $0 OUT.img user-ed25519.pub dropbear-hostkey [--recovery]" >&2
    exit 2
fi
ssh-keygen -lf "$2" >/dev/null
out=$1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
root=$tmp/root
mkdir -p "$root"/{bin,sbin,dev,etc/dropbear,lib/modules,proc,sys,run,var/log,tmp,root,home/operator/.ssh}
install /opt/armhf/usr/bin/busybox "$root/bin"
chmod 1777 "$root/tmp"
chmod 0700 "$root/home/operator/.ssh"
install -m 0600 "$2" "$root/home/operator/.ssh/authorized_keys"
install -m 0600 "$3" "$root/etc/dropbear/hostkey"
install /opt/armhf/usr/sbin/dropbear "$root/sbin/dropbear"
python3 /recipe/copy-arm-libs.py "$root" sbin/dropbear
printf '%s\n' 'root:x:0:0:root:/root:/bin/sh' 'operator:x:1000:1000:Operator:/home/operator:/bin/sh' > "$root/etc/passwd"
printf '%s\n' 'root:x:0:' 'operator:x:1000:' > "$root/etc/group"
printf '%s\n' '/bin/sh' > "$root/etc/shells"
install /recipe/probe-init "$root/init"
install /recipe/probe-dhcp "$root/dhcp"
kernel=$(echo /opt/disk-kernel/boot/vmlinuz-*)
version=${kernel##*/vmlinuz-}
modules=/opt/disk-kernel/usr/lib/modules/$version
# Build the dependency index in scratch space, keeping the packaged tree immutable.
mkdir -p "$tmp/index/lib/modules/$version"
cp -rs "$modules"/. "$tmp/index/lib/modules/$version/"
depmod -b "$tmp/index" "$version"
dest=$root/lib/modules/$version
mkdir -p "$dest"
drivers=(mvmdio marvell mvneta virtio_mmio virtio_net)
if [[ ${4:-} == --recovery ]]; then
    drivers+=(sata_mv sd_mod crc32c_generic ext4 virtio_blk)
    install -d -m 0700 "$root/root/.ssh"
    install -m 0600 "$2" "$root/root/.ssh/authorized_keys"
    for tool in mke2fs sfdisk; do
        install "/opt/armhf/usr/sbin/$tool" "$root/sbin/$tool"
    done
    python3 /recipe/copy-arm-libs.py "$root" sbin/mke2fs sbin/sfdisk
    ln -s mke2fs "$root/sbin/mkfs.ext4"
    cp /etc/mke2fs.conf "$root/etc/"
    touch "$root/etc/ds213j-recovery"
fi
for driver in "${drivers[@]}"; do
    modprobe -d "$tmp/index" -S "$version" --show-depends "$driver" |
        awk '$1 == "insmod" {print $2}' | while read -r path; do
            case "$path" in
                *.xz) xz -dc "$path" > "$dest/$(basename "${path%.xz}")" ;;
                *.ko) cp "$path" "$dest/" ;;
                *) echo "Unsupported module $path" >&2; exit 1 ;;
            esac
        done
done
cp "$modules"/modules.{builtin,builtin.modinfo,order} "$dest/"
depmod -b "$root" "$version"
(
    cd "$root"
    find . -path ./home/operator -prune -o -print0 | LC_ALL=C sort -z |
        cpio --null -o -H newc --owner=0:0 --quiet
    find ./home/operator -print0 | LC_ALL=C sort -z |
        cpio --null -o -H newc --owner=1000:1000 --quiet
) | gzip -n > "$tmp/probe.gz"
dtb=/opt/disk-kernel/usr/lib/linux-image-$version/armada-370-synology-ds213j.dtb
/recipe/make-bootdisk.sh "$out" "$kernel" "$tmp/probe.gz" "$dtb" 'console=ttyS0,115200 rdinit=/init'
