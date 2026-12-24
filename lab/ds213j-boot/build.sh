#!/bin/bash
set -euo pipefail
export SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-0}
export KBUILD_BUILD_TIMESTAMP="@${SOURCE_DATE_EPOCH}" KBUILD_BUILD_VERSION=1 KBUILD_BUILD_USER=builder KBUILD_BUILD_HOST=ds213j
out=/build/images
mkdir -p "$out"
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
mkdir -p "$root"/{bin,sbin,dev,etc,sys,proc,boot,lib}
install /recipe/init "$root/init"
identity=()
if [[ -n ${BOOT_FS_UUID:-} ]]; then
    uuid_bytes=$(python3 -c 'import sys, uuid; print(",".join(map(str, uuid.UUID(sys.argv[1]).bytes)))' "$BOOT_FS_UUID")
    identity+=("-DBOOT_UUID_BYTES={$uuid_bytes}")
fi
arm-linux-gnueabihf-gcc "${identity[@]}" -Os -s -Wall -Wextra -Werror /recipe/boot-label.c -o "$root/bin/boot-label"
install /opt/armhf/usr/bin/busybox "$root/bin/busybox"
install /opt/armhf/usr/sbin/kexec "$root/sbin/kexec"
# Copy the ELF interpreter and transitive dependencies from Debian's armhf packages.
python3 /recipe/copy-arm-libs.py "$root" sbin/kexec bin/boot-label
# gen_init_cpio emits /dev/console without privileged device creation.
list=/build/initramfs.list
(
    cd "$root"
    find . -mindepth 1 -type d | LC_ALL=C sort | while read -r dir; do
        echo "dir /${dir#./} 0755 0 0"
    done
    find . -type f | LC_ALL=C sort | while read -r file; do
        echo "file /${file#./} $root/${file#./} 0755 0 0"
    done
    echo 'nod /dev/console 0600 0 0 c 5 1'
) > "$list"
# Kbuild consumes the list while the staging directory exists.
export INITRAMFS_LIST="$list"
/recipe/configure-kernel.sh
arm=/build/kernel/arch/arm/boot
cp "$arm/dts/marvell/armada-370-synology-ds213j.dtb" "$out/"
cat "$arm/zImage" "$out/armada-370-synology-ds213j.dtb" > "$out/zImage.dtb"
mkimage -A arm -O linux -T kernel -C none -a 0x8000 -e 0x8000 \
    -n 'DS213j SATA loader' -d "$out/zImage.dtb" "$out/mtd1-kernel.uImage"
python3 /recipe/check-images.py "$out"
