#!/bin/bash
set -euo pipefail
path=/mnt/datastore/synology
[[ $(findmnt -rn --mountpoint "$path" -o LABEL) == DS213J-PBS ]]
manager=proxmox-backup-manager
if ! "$manager" datastore show synology >/dev/null 2>&1; then
    "$manager" datastore create synology "$path/store" \
        --tuning 'default-verification-readers=1,default-verification-workers=1,gc-cache-capacity=16384'
fi
if ! "$manager" verify-job show synology-verify >/dev/null 2>&1; then
    "$manager" verify-job create synology-verify --store synology --ignore-verified false
fi
