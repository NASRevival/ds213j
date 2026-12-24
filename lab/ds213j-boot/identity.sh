#!/bin/bash
# Make a per-disk Dropbear host key and a public pin suitable for OpenSSH.
set -euo pipefail
umask 077
file=$1
if [ ! -e "$file" ]; then
    dropbearkey -t ed25519 -f "$file" >/dev/null
fi
dropbearkey -y -f "$file" | awk '/^ssh-ed25519 / { print "ds213j-boot-test", $1, $2; found=1 } END { exit !found }' > "$file.known_hosts"
