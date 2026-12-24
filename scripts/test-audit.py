"""Regression test for hidden network profiles and host credentials."""
import gzip
import io
from pathlib import Path
import subprocess
import sys
import tarfile

def check(name, data, ok):
    stream = io.BytesIO()
    with tarfile.open(fileobj=stream, mode='w') as archive:
        for path, content in [('usr/bin/proxmox-backup-manager', b'test'), (name, data)]:
            entry = tarfile.TarInfo(path)
            entry.size = len(content)
            archive.addfile(entry, io.BytesIO(content))
    result = subprocess.run([sys.executable, Path(__file__).with_name('audit.py')],
                            input=stream.getvalue(), capture_output=True)
    if (result.returncode == 0) != ok:
        raise RuntimeError((name, result.stderr))

check('boot/loader/initrd.img', gzip.compress(b'init'), True)
check('boot/loader/initrd.img', gzip.compress(b'usr/lib/systemd/network/10-ds213j.link'), False)
check('boot/initrd.img-test', gzip.compress(b'/root/.ssh/authorized_keys'), False)
check('etc/ssh/ssh_host_ed25519_key', b'key', False)
check('etc/shadow', b'root:!:0', True)
check('etc/shadow', b'root:$6$example:0', False)
print('Identity regression tests passed')
