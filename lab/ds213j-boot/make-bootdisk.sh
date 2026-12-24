#!/bin/bash
# New regular image file containing a DOS partition table and ext4 boot partition.
set -euo pipefail
if [ "$#" != 5 ]; then
    echo "Usage: $0 OUT.img zImage initrd.img board.dtb 'kernel command line'" >&2
    exit 2
fi
out=$1
for source in "$2" "$3" "$4"; do test -s "$source"; done
test -n "$5"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/boot"
cp -L "$2" "$tmp/boot/zImage"
cp -L "$3" "$tmp/boot/initrd.img"
# Compact the FDT. QEMU dumps a large padded blob that ARM zImage may reject.
dtc -q -I dtb -O dtb -o "$tmp/boot/board.dtb" "$4"
printf '%s\n' "$5" > "$tmp/boot/cmdline"
# Reserve space for ext4 metadata and small kernel updates.
size_mib=$(( $(du -sm "$tmp/boot" | cut -f1) + 32 ))
truncate -s "${size_mib}M" "$tmp/partition"
uuid=()
if [[ -n ${BOOTDISK_FS_UUID:-} ]]; then uuid=(-U "$BOOTDISK_FS_UUID"); fi
mke2fs "${uuid[@]}" -q -F -t ext4 -L DS213J-BOOT -d "$tmp/boot" "$tmp/partition"
# Work in the destination directory; publish only a completed new file.
image=$(mktemp --tmpdir="$(dirname "$out")" .ds213j-disk.XXXXXXXX)
trap 'rm -rf "$tmp"; rm -f "$image"' EXIT
truncate -s "$((size_mib + 1))M" "$image"
printf 'label: dos\nstart=2048, type=83\n' | sfdisk --quiet "$image"
dd if="$tmp/partition" of="$image" bs=1M seek=1 conv=notrunc,sparse status=none
ln -T "$image" "$out"
