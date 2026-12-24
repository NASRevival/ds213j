#!/bin/bash
# Run inside the freshly bootstrapped armhf target, with proc, sys and dev mounted.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
[[ $(dpkg --print-architecture) == armhf ]]
cd /tmp/ds213j-install
ssh-keygen -lf operator.pub >/dev/null
install -d /etc/initramfs-tools/conf.d /etc/systemd/network /boot/loader /mnt/datastore/synology
echo 'MODULES=list' > /etc/initramfs-tools/conf.d/ds213j
# SATA/PHY power and disk drivers for Armada 370, virtio for the Docker/QEMU test.
printf '%s\n' sata_mv sd_mod crc32c_generic ext4 virtio_mmio virtio_blk mvmdio marvell mvneta > /etc/initramfs-tools/modules
install -d /etc/modprobe.d
printf '%s\n' 'softdep mvneta pre: mvmdio marvell' > /etc/modprobe.d/ds213j-mvneta.conf
echo 'RESUME=none' > /etc/initramfs-tools/conf.d/resume
cat > /etc/apt/sources.list <<'SOURCES'
deb http://deb.debian.org/debian trixie main
deb http://deb.debian.org/debian trixie-updates main
deb http://deb.debian.org/debian-security trixie-security main
SOURCES
if [[ -f ethernet-mac ]]; then
    read -r mac < ethernet-mac
    [[ $mac =~ ^([[:xdigit:]]{2}:){5}[[:xdigit:]]{2}$ ]]
    printf '[Match]\nDriver=mvneta\n[Link]\nMACAddress=%s\n' "$mac" > /etc/systemd/network/10-ds213j.link
fi
apt-get update -q
apt-get install -y --no-install-recommends linux-image-armmp busybox systemd-resolved systemd-timesyncd nftables lvm2 htop nano smartmontools
kernels=(/boot/vmlinuz-*-armmp)
[[ ${#kernels[@]} == 1 ]]
version=${kernels[0]#/boot/vmlinuz-}
test -s "/boot/vmlinuz-$version"
dtb=$(find "/usr/lib/linux-image-$version" -name armada-370-synology-ds213j.dtb -print -quit)
test -s "$dtb"
for driver in sata_mv sd_mod crc32c_generic ext4 virtio_blk mvmdio marvell mvneta; do modinfo -k "$version" "$driver" >/dev/null; done
cp "/boot/vmlinuz-$version" /boot/loader/zImage
cp "/boot/initrd.img-$version" /boot/loader/initrd.img
cp "$dtb" /boot/loader/board.dtb
printf '%s\n' 'console=ttyS0,115200 root=LABEL=DS213J-ROOT rootwait rw' > /boot/loader/cmdline
cat > /etc/fstab <<'FSTAB'
LABEL=DS213J-ROOT / ext4 defaults 0 1
LABEL=DS213J-BOOT /boot/loader ext4 defaults 0 2
LABEL=DS213J-SWAP none swap sw 0 0
LABEL=DS213J-PBS /mnt/datastore/synology ext4 defaults 0 2
FSTAB
echo ds213j-pbs > /etc/hostname
printf '127.0.0.1 localhost\n127.0.1.1 ds213j-pbs\n::1 localhost ip6-localhost\n' > /etc/hosts
cat > /etc/systemd/network/20-wired.network <<'NETWORK'
[Match]
Type=ether
[Network]
DHCP=ipv4
[DHCPv4]
ClientIdentifier=mac
NETWORK
ln -sf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
ln -sf /usr/share/zoneinfo/Europe/Vienna /etc/localtime
useradd -m -G sudo -s /bin/bash operator
install -d -o operator -g operator -m 700 /home/operator/.ssh
install -o operator -g operator -m 600 operator.pub /home/operator/.ssh/authorized_keys
echo 'operator ALL=(ALL:ALL) NOPASSWD: ALL' > /etc/sudoers.d/90-operator
chmod 0440 /etc/sudoers.d/90-operator
visudo -c
cat > /etc/ssh/sshd_config.d/10-ds213j.conf <<'SSH'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
AuthenticationMethods publickey
AllowUsers operator
HostKey /etc/ssh/ssh_host_ed25519_key
SSH
# Permit SSH maintenance and outbound pulls. PBS management is reachable via SSH forwarding.
cat > /etc/nftables.conf <<'NFT'
table inet ds213j {
    chain input {
        type filter hook input priority filter; policy accept;
        iifname != "lo" tcp dport { 8007, 82 } drop
    }
}
NFT
install -d -o backup -g backup -m 0750 /var/lib/proxmox-backup /var/log/proxmox-backup /var/cache/proxmox-backup
install -d -o backup -g backup -m 0700 /var/log/proxmox-backup/api
install -m 0755 termproxy proxmox-backup-manager /usr/bin/
libexec=/usr/lib/arm-linux-gnueabihf/proxmox-backup
install -d "$libexec"
install -m 0755 proxmox-backup-api proxmox-backup-proxy "$libexec/"
tar -xf pbs-web-assets.tar -C /
for unit in proxmox-backup.service proxmox-backup-proxy.service; do
    sed -e 's!%LIBEXECDIR%!/usr/lib/arm-linux-gnueabihf!g' -e 's!%PROXY_USER%!backup!g' "$unit.in" > "/etc/systemd/system/$unit"
    install -d "/etc/systemd/system/$unit.d"
    printf '[Unit]\nRequiresMountsFor=/mnt/datastore/synology\nRequires=nftables.service\nAfter=nftables.service\n' > "/etc/systemd/system/$unit.d/disk.conf"
done
cat > /etc/systemd/system/proxmox-backup-proxy.service.d/30-ds213j-tls.conf <<'TLS'
[Service]
Environment=PBS_REMOTE_TLS13_CIPHERSUITES=TLS_CHACHA20_POLY1305_SHA256:TLS_AES_128_GCM_SHA256:TLS_AES_256_GCM_SHA384
TLS
runtime='run-proxmox\x2dbackup.mount'
sed 's/,inode64//' "$runtime" > "/etc/systemd/system/$runtime"
install -m 0755 setup-store.sh /usr/local/sbin/ds213j-setup-store
install -m 0644 ds213j-store.service /etc/systemd/system/
systemctl enable systemd-networkd systemd-resolved systemd-timesyncd ssh nftables "$runtime" proxmox-backup.service proxmox-backup-proxy.service ds213j-store.service
apt-get clean
