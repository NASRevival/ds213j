#!/bin/bash
# Stream the completed one-machine installation without build inputs or pseudo filesystems.
set -euo pipefail
root=$(realpath "${1:?target root}")
test -s "$root/boot/loader/initrd.img"
test -x "$root/usr/bin/proxmox-backup-manager"
test -x "$root/usr/bin/termproxy"
test -x "$root/usr/bin/htop"
test -x "$root/usr/bin/nano"
test -x "$root/usr/sbin/smartctl"
test -s "$root/etc/ssh/ssh_host_ed25519_key"
test -s "$root/etc/ssh/sshd_config.d/10-ds213j.conf"
tar --one-file-system --numeric-owner --xattrs --acls \
    --exclude='./dev/*' --exclude='./proc/*' --exclude='./sys/*' --exclude='./tmp/*' \
    --exclude='./run/*' --exclude='./var/cache/apt/archives/*.deb' \
    --exclude='./var/lib/apt/lists/*' --exclude='./var/lib/systemd/random-seed' \
    --exclude='./var/log/journal/*' -C "$root" -cpf - .
