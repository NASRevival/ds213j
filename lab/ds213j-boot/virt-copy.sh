#!/bin/bash
# Keep the disk kernel and initramfs byte-for-byte, substitute ARM virt board data.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# make-bootdisk.sh starts the ext4 partition at sector 2048.
dd if="$1" of="$tmp/partition" bs=1M skip=1 status=none
for name in zImage initrd.img; do
    debugfs -R "dump /$name $tmp/$name" "$tmp/partition"
done
qemu-system-arm -machine virt,highmem=off,dtb-randomness=off,dumpdtb="$tmp/virt.dtb" \
    -cpu cortex-a15 -m 512M -smp 1 -nographic -nic none
/recipe/make-bootdisk.sh "$2" "$tmp/zImage" "$tmp/initrd.img" "$tmp/virt.dtb" 'console=ttyAMA0,115200 rdinit=/init'
