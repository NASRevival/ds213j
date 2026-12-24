#!/bin/bash
# Execute via unshare --mount --propagation private in the ARM build guest.
set -euo pipefail
root=$(realpath "${1:?bootstrapped target directory}")
input=$(realpath "${2:?deployment input directory}")
[[ $root != / && -d $root/var/lib/dpkg && -e $input/operator.pub ]]
[[ $(readlink /proc/self/ns/mnt) != "$(readlink /proc/1/ns/mnt)" ]]
install -d "$root/tmp/ds213j-install"
mount --bind "$input" "$root/tmp/ds213j-install"
mount -t proc proc "$root/proc"
mount --rbind /dev "$root/dev"
mount --rbind /sys "$root/sys"
printf '#!/bin/sh\nexit 101\n' > "$root/usr/sbin/policy-rc.d"
chmod 0755 "$root/usr/sbin/policy-rc.d"
chroot "$root" /bin/bash /tmp/ds213j-install/configure-root.sh
rm "$root/usr/sbin/policy-rc.d"
: > "$root/etc/machine-id"
