# Debian armhf and PBS on the DS213j SATA disk

Use the Docker/QEMU guest from backup-builder/lab/armv7 as the ARM build machine. Follow BUILD.md first to produce the three armhf PBS executables. Use scripts/inputs in the distribution root for web assets and unit templates.

## Create the root filesystem

The base image includes Debian armhf packages smartmontools, htop and nano for local and web console use. The installation can run offline after provisioning. Fetch package indexes with apt update before installing more software on a network that permits access to the Debian repositories.

In the ARM build guest, prepare a private input directory containing:

- termproxy, proxmox-backup-api, proxmox-backup-proxy and proxmox-backup-manager from the ARM build
- pbs-web-assets.tar and the three systemd templates used by the pull test
- configure-root.sh, finish-root.sh, setup-store.sh and ds213j-store.service from this directory
- operator.pub, the operator's OpenSSH public key
- optionally ethernet-mac, one line containing this board's original LAN MAC address

Run with a fresh target and the paths for this guest:

```sh
sudo ./bootstrap.sh /var/tmp/ds213j-debian
sudo unshare --mount --propagation private ./finish-root.sh /var/tmp/ds213j-debian /var/tmp/ds213j-input
sudo ./export-root.sh /var/tmp/ds213j-debian | zstd -T0 -o ds213j-root.tar.zst
```

The root tar contains this installation's SSH host key. Keep it private. Read /etc/ssh/ssh_host_ed25519_key.pub from the target and prefix the key type and public key with the alias ds213j-pbs to create known_hosts on the admin machine. The system uses DHCP and key-only SSH for operator, with sudo enabled. Administrators can forward the PBS web port over SSH. The NAS firewall drops incoming connections to the PBS API and proxy on non-loopback interfaces. Deploy any independent VLAN or switch isolation separately.
