"""Reject deployment secrets in an uncompressed release tar on stdin."""
import gzip
import re
import sys
import tarfile

blocked = re.compile(r'(^|/)(\.ssh|authorized_keys|ssh_host_.*|\.git-credentials|remote\.cfg|token\.shadow|authkey\.key|proxy\.key|random-seed|10-ds213j\.link|\.bash_history)$')
pem = re.compile(rb'-----BEGIN [^\r\n]{0,20}PRIVATE KEY-----\r?\n[A-Za-z0-9+/]{40}')
seen = set()
with tarfile.open(fileobj=sys.stdin.buffer, mode='r|') as archive:
    for m in archive:
        if blocked.search(m.name) or '..' in m.name.split('/') or m.name.startswith('/'):
            sys.exit('Unsafe member ' + m.name)
        if not m.isfile():
            continue
        name = m.name.removeprefix('./')
        seen.add(name)
        data = archive.extractfile(m).read()
        if name.startswith("boot/") and "initrd.img" in name:
            data = gzip.decompress(data)
            if any(key in data for key in (b"10-ds213j.link", b"authorized_keys", b"ssh_host_ed25519_key")):
                sys.exit("Embedded machine configuration in " + name)
        if pem.search(data) or (name == 'etc/machine-id' and data.strip()):
            sys.exit('Machine identity in ' + name)
        if name == 'etc/shadow' and any(line.split(b':')[1].strip(b'!*') for line in data.splitlines()):
            sys.exit('Unexpected password')
if 'usr/bin/proxmox-backup-manager' not in seen:
    sys.exit('Missing PBS manager')
print('Archive identity checks passed')
