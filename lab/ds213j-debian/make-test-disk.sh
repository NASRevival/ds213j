#!/bin/bash
# Assemble a new sparse regular file in the Docker builder from a personalized tar.
set -euo pipefail
umask 077
bundle=$(realpath "${1:?root tar}")
out=${2:?new disk image path}
[[ ! -e $out && ! -L $out ]]
tmp=$(mktemp -d --tmpdir="$(dirname "$out")" .ds213j-disk.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/root" "$tmp/boot"
tar --numeric-owner --xattrs --acls -xpf "$bundle" -C "$tmp/root"
mv "$tmp/root/boot/loader/"{zImage,initrd.img,board.dtb,cmdline} "$tmp/boot/"
test -s "$tmp/boot/initrd.img"
image=$tmp/disk
truncate -s 42G "$image"
sfdisk --quiet "$image" <<'GPT'
label: gpt
size=512MiB,type=L,name=boot
size=32GiB,type=L,name=debian
size=2GiB,type=S,name=swap
type=L,name=pbs
GPT
# Read exact starts and lengths from the GPT. Filesystem sizes below use 4 KiB blocks.
mapfile -t parts < <(sfdisk -J "$image" | python3 -c 'import json,sys
for p in json.load(sys.stdin)["partitiontable"]["partitions"]: print(p["start"], p["size"])')
[[ ${#parts[@]} == 4 ]]
for i in 0 1 2 3; do
    read -r start sectors <<< "${parts[$i]}"
    if [[ $i == 2 ]]; then
        truncate -s "$((sectors * 512))" "$tmp/swap"
        mkswap -L DS213J-SWAP "$tmp/swap" >/dev/null
        dd if="$tmp/swap" of="$image" bs=512 count=8 seek="$start" conv=notrunc status=none
        continue
    fi
    case $i in
        0) opts=(-L DS213J-BOOT -d "$tmp/boot");;
        1) opts=(-L DS213J-ROOT -d "$tmp/root");;
        3) opts=(-L DS213J-PBS -m 0 -i 65536);;
    esac
    mke2fs -q -F -t ext4 -O metadata_csum -b 4096 -E "offset=$((start * 512)),nodiscard" "${opts[@]}" "$image" "$((sectors / 8))"
done
ln "$image" "$out"
