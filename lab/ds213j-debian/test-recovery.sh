#!/bin/bash
# Test only the disposable disk attached by this script.
set -euo pipefail
initrd=$(realpath "${1:?recovery initramfs}")
hosts=$(realpath "${2:?pinned host key file}")
identity=${3:?operator SSH identity}
port=${TEST_SSH_PORT:-12328}
container=$(docker run --rm -d -p "127.0.0.1:$port:2222" \
    -v "$initrd:/test/initrd.img:ro" pbs-ds213j-recovery:local bash -ec '
    truncate -s 256M /tmp/scratch.img
    exec qemu-system-arm -machine virt,highmem=off -cpu cortex-a15 -accel tcg \
        -m 512 -smp 1 -nographic -kernel /opt/disk-kernel/boot/vmlinuz-*-armmp \
        -initrd /test/initrd.img -append "console=ttyAMA0 rdinit=/init" \
        -drive file=/tmp/scratch.img,if=none,id=testdisk,format=raw -device virtio-blk-device,drive=testdisk \
        -netdev user,id=n,hostfwd=tcp::2222-:22 -device virtio-net-device,netdev=n')
trap 'docker stop "$container" >/dev/null' EXIT
for attempt in $(seq 1 60); do
    if docker logs "$container" 2>&1 | grep -q DS213J_DISK_NETWORK_OK; then break; fi
    sleep 1
done
ssh -F /dev/null -p "$port" -o BatchMode=yes -o ConnectTimeout=10 -o IdentitiesOnly=yes \
    -o HostKeyAlias=ds213j-boot-test -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$hosts" \
    -i "$identity" root@127.0.0.1 'set -eu
    test "$(hostname)" = ds213j-recovery
    test "$(id -u)" = 0
    test "$(cat /sys/block/vda/size)" = 524288
    /sbin/sfdisk --version
    /sbin/mkfs.ext4 -F -q -L RECOVERY-TEST /dev/vda
    mkdir /tmp/testdisk
    mount -t ext4 /dev/vda /tmp/testdisk
    echo recovery-write-ok > /tmp/testdisk/result
    sync
    umount /tmp/testdisk
    mount -t ext4 -o ro /dev/vda /tmp/testdisk
    cat /tmp/testdisk/result'
