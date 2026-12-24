#!/bin/bash
set -euo pipefail
umask 077
mkdir -p /build/ssh
if [ ! -e /build/ssh/lab-id ]; then
    ssh-keygen -q -t ed25519 -N '' -f /build/ssh/lab-id
fi
/recipe/identity.sh /build/ssh/lab
env -u BOOTDISK_FS_UUID /recipe/probe-disk.sh /build/probe-hardware.img /build/ssh/lab-id.pub /build/ssh/lab
BOOTDISK_FS_UUID="${BOOT_FS_UUID:-}" /recipe/virt-copy.sh /build/probe-hardware.img /build/probe-qemu.img
cases=(boot duplicate missing)
if [[ -n ${BOOT_FS_UUID:-} ]]; then cases+=(target-first target-second wrong-only); fi
for case in "${cases[@]}"; do
    python3 /recipe/smoke-test.py "$case"
done
