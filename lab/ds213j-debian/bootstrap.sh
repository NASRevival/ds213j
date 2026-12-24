#!/bin/bash
# In the armhf Docker/QEMU build guest.
set -euo pipefail
[[ $(id -u) == 0 && $(dpkg --print-architecture) == armhf ]]
target=${1:?new root directory}
[[ ! -e $target ]]
apt-get -q install -y --no-install-recommends debootstrap
deps=systemd-sysv,udev,iproute2,openssh-server,sudo,initramfs-tools,kmod,ca-certificates,e2fsprogs,fdisk,libacl1,libapt-pkg7.0,libcrypt1,libfuse3-4,libhogweed6t64,liblzma5,libnettle8t64,libpam0g,libsgutils2-1.48,libssl3t64,libsystemd0,libudev1,libzstd1,libbz2-1.0,libuuid1
debootstrap --variant=minbase --include="$deps" trixie "$target" http://deb.debian.org/debian
