#!/bin/bash
# Boot a temporary QEMU overlay of the prepared disk and verify NAS services via SSH.
set -euo pipefail
disk=$(realpath "${1:?new disk image}")
boot=$(realpath "${2:?directory holding zImage and initrd.img}")
pin=$(realpath "${3:?known_hosts with ds213j-pbs alias}")
identity=${4:?operator SSH key}
port=${TEST_SSH_PORT:-12329}
extra=()
scratch=$(mktemp -d)
if [[ -n ${BTRFS_TEST_DEBS:-} ]]; then
    truncate -s 2G "$scratch/left" "$scratch/right"
    extra+=(-drive file=/input/scratch/left,format=raw,if=none,snapshot=on,id=left -device virtio-blk-device,drive=left,serial=scratch-left)
    extra+=(-drive file=/input/scratch/right,format=raw,if=none,snapshot=on,id=right -device virtio-blk-device,drive=right,serial=scratch-right)
fi
container=$(docker run --rm -d -p "127.0.0.1:$port:2222" \
    -v "$scratch:/input/scratch:ro" -v "$disk:/input/disk.img:ro" -v "$boot:/input/boot:ro" \
    pbs-ds213j-boot:local qemu-system-arm -machine virt,highmem=off -cpu cortex-a15,neon=off,vfp-d32=off \
    -accel tcg -m 512 -smp 1 -nographic -kernel /input/boot/zImage \
    -initrd /input/boot/initrd.img -append 'console=ttyAMA0,115200 root=LABEL=DS213J-ROOT rootwait rw' \
    -drive file=/input/disk.img,format=raw,if=none,snapshot=on,id=disk -device virtio-blk-device,drive=disk \
    "${extra[@]}" -netdev user,id=n,hostfwd=tcp::2222-:22 -device virtio-net-device,netdev=n)
cleanup() {
    code=$?
    if [[ $code != 0 ]]; then docker logs --tail 70 "$container" >&2 || true; fi
    docker stop "$container" >/dev/null || true
    rm -f "$scratch/left" "$scratch/right"
    rmdir "$scratch"
}
trap cleanup EXIT
args=(-F /dev/null -p "$port" -o BatchMode=yes -o ConnectTimeout=3 -o StrictHostKeyChecking=yes
    -o HostKeyAlias=ds213j-pbs -o UserKnownHostsFile="$pin" -o IdentitiesOnly=yes -i "$identity")
for attempt in $(seq 1 120); do
    if ssh "${args[@]}" operator@127.0.0.1 true 2>/dev/null; then break; fi
    sleep 2
done
ssh "${args[@]}" operator@127.0.0.1 'set -eu
    test "$(hostname)" = ds213j-pbs
    for dir in / /boot/loader; do
        findmnt -rn -M "$dir" -O rw
        echo persisted | sudo -n tee "$dir/.ds213j-proof" >/dev/null
    done
    htop --version
    nano --version
    sudo -n smartctl --version
    test "$(sudo -n id -u)" = 0
    findmnt /; findmnt /boot/loader; findmnt /mnt/datastore/synology; /usr/sbin/swapon --show
    sudo -n systemctl start ds213j-store.service || { sudo -n journalctl -u ds213j-store -n 35 --no-pager; exit 1; }
    systemctl is-active ssh nftables proxmox-backup proxmox-backup-proxy ds213j-store
    sudo -n proxmox-backup-manager datastore show synology
    sudo -n proxmox-backup-manager verify-job show synology-verify
    sudo -n proxmox-backup-manager verify-job run synology-verify
    sudo -n nft list chain inet ds213j input
    free -m'
if [[ -n ${BTRFS_TEST_DEBS:-} ]]; then
    tar -C "$BTRFS_TEST_DEBS" -cf - . | ssh "${args[@]}" operator@127.0.0.1 'sudo -n mkdir /run/test-debs && sudo -n tar -xf - -C /run/test-debs'
    ssh "${args[@]}" operator@127.0.0.1 'sudo -n bash -se' <<'TEST'
cd /run/test-debs
sha256sum -c SHA256SUMS
dpkg -i ./*.deb
left=/dev/disk/by-id/virtio-scratch-left
right=/dev/disk/by-id/virtio-scratch-right
test -b "$left" && test -b "$right"
mkfs.btrfs -d raid1 -m raid1 -L TEST-RAID "$left" "$right"
mkdir /mnt/test-raid
echo "UUID=$(blkid -s UUID -o value "$left") /mnt/test-raid btrfs relatime,nofail 0 0" >> /etc/fstab
mount /mnt/test-raid
echo btrfs-write-ok > /mnt/test-raid/test
sync
btrfs filesystem df /mnt/test-raid
btrfs scrub start -B /mnt/test-raid
TEST
fi
if [[ ${ROOT_SSH:-0} == 1 ]]; then
    ssh "${args[@]}" root@127.0.0.1 'test "$(id -u)" = 0 && echo root-ssh-ok'
fi
boot_id=$(ssh "${args[@]}" operator@127.0.0.1 cat /proc/sys/kernel/random/boot_id)
ssh "${args[@]}" operator@127.0.0.1 '
    set -eu
    test "$(findmnt -rn --mountpoint /mnt/datastore/synology -o LABEL)" = DS213J-PBS
    echo disk-write-ok | sudo -n tee /mnt/datastore/synology/qemu-test >/dev/null
    sync
    sudo -n systemctl --no-block reboot'
for attempt in $(seq 1 120); do
    current=$(ssh "${args[@]}" operator@127.0.0.1 cat /proc/sys/kernel/random/boot_id 2>/dev/null || true)
    if [[ -n $current && $current != "$boot_id" ]]; then
        ssh "${args[@]}" operator@127.0.0.1 '
            set -eu
            sudo -n systemctl start ds213j-store.service || { sudo -n journalctl -u ds213j-store -n 35 --no-pager; exit 1; }
            systemctl is-active proxmox-backup proxmox-backup-proxy
            test "$(cat /mnt/datastore/synology/qemu-test)" = disk-write-ok
            for dir in / /boot/loader; do
                test "$(sudo -n cat "$dir/.ds213j-proof")" = persisted
                sudo -n rm "$dir/.ds213j-proof"
            done
            echo reboot-write-read-ok'
        if [[ -n ${BTRFS_TEST_DEBS:-} ]]; then
            ssh "${args[@]}" operator@127.0.0.1 'test "$(cat /mnt/test-raid/test)" = btrfs-write-ok && sudo -n btrfs device stats -c /mnt/test-raid && echo btrfs-reboot-ok'
        fi
        exit 0
    fi
    sleep 2
done
echo 'Timed out waiting for reboot' >&2
exit 1
