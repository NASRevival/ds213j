"""Run the embedded flash loader on ARM virt with a PCI AHCI controller."""
import gzip
import os
import pathlib
import subprocess
import sys
import tempfile
import time

build = pathlib.Path("/build")
kind = sys.argv[1]
port = int(os.environ.get("TEST_SSH_PORT", "2222"))
disk = build / os.environ.get("TEST_DISK", "probe-qemu.img")
positive = kind in ("boot", "serve", "target-first", "target-second")
other = build / "probe-hardware.img"
expected = {
    "boot": b"DS213J_DISK_NETWORK_OK",
    "serve": b"DS213J_DISK_NETWORK_OK",
    "target-first": b"DS213J_DISK_NETWORK_OK",
    "target-second": b"DS213J_DISK_NETWORK_OK",
    "wrong-only": b"DS213J boot stopped: no matching boot partition",
    "missing": b"DS213J boot stopped: no matching boot partition",
    "duplicate": b"DS213J boot stopped: multiple matching boot partitions",
}[kind]
# QEMU virt has RAM at 0x40000000 and supplies its own DT. Validate the
# board wrapper, then boot its exact zImage prefix on the emulated board.
images = build / "images"
subprocess.run(["python3", "/recipe/check-images.py", images], check=True)
wrapped = (images / "mtd1-kernel.uImage").read_bytes()[64:]
dtb = (images / "armada-370-synology-ds213j.dtb").read_bytes()
assert wrapped.endswith(dtb)
kernel = build / f"virt-{kind}.zImage"
kernel.write_bytes(wrapped[:-len(dtb)])
# Verify that a bootloader-supplied external ramdisk cannot replace /init.
external = build / f"external-{kind}.gz"
with tempfile.TemporaryDirectory() as tmp:
    init = pathlib.Path(tmp) / "init"
    init.write_text("#!/bin/busybox sh\necho EXTERNAL_INIT_RAN >/dev/console\nexit 1\n")
    init.chmod(0o755)
    archive = subprocess.check_output(["cpio", "-o", "-H", "newc", "--owner=0:0", "--quiet"],
                                      cwd=tmp, input=b"init\n")
    external.write_bytes(gzip.compress(archive, mtime=0))
args = [
    "qemu-system-arm", "-M", "virt,highmem=off", "-cpu", "cortex-a15", "-smp", "1",
    "-m", "512M", "-display", "none", "-serial", "stdio", "-monitor", "none",
    "-no-reboot", "-kernel", kernel, "-initrd", external,
    "-append", "console=ttyAMA0,115200 root=/dev/md0 rw",
    "-device", "ich9-ahci,id=ahci",
    "-netdev", "user,id=n1,restrict=on" + (f",hostfwd=tcp:127.0.0.1:{port}-:22" if positive else ""), "-device", "virtio-net-device,netdev=n1",
]
disks = {"boot": [disk], "serve": [disk], "duplicate": [disk, disk], "missing": [],
         "target-first": [disk, other], "target-second": [other, disk], "wrong-only": [other]}[kind]
for i, device in enumerate(disks):
    args += ["-drive", f"if=none,file={device},id=d{i},format=raw,snapshot=on",
             "-device", f"ide-hd,drive=d{i},bus=ahci.{i}"]
log = build / f"smoke-{kind}.log"
with log.open("wb") as stream:
    proc = subprocess.Popen(args, stdout=stream, stderr=subprocess.STDOUT)
    try:
        until = time.monotonic() + 100
        while time.monotonic() < until:
            content = log.read_bytes()
            if expected in content:
                if positive and not all(s in content for s in (
                        b"DS213J flash loader: starting disk kernel", b"DS213J_DISK_KERNEL_OK")):
                    raise SystemExit("Missing handoff evidence")
                print(expected.decode(), flush=True)
                if kind == "serve":
                    proc.wait()
                elif positive:
                    result = subprocess.check_output([
                        "ssh", "-F", "/dev/null", "-p", str(port),
                        "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes",
                        "-o", "IdentitiesOnly=yes", "-o", "HostKeyAlias=ds213j-boot-test",
                        "-o", "UserKnownHostsFile=/build/ssh/lab.known_hosts",
                        "-i", "/build/ssh/lab-id", "operator@127.0.0.1",
                        "id -un && uname -r && hostname",
                    ], text=True, timeout=20).splitlines()
                    if len(result) != 3 or result[0] != "operator" or not result[1].endswith("-armmp") or result[2] != "ds213j-boot-test":
                        raise SystemExit(f"Unexpected SSH identity: {result}")
                    print("SSH_OK", *result, flush=True)
                break
            if proc.poll() is not None or b"Kernel panic" in content:
                raise SystemExit(content[-3500:].decode(errors="replace"))
            time.sleep(0.5)
        else:
            raise SystemExit(content[-3500:].decode(errors="replace"))
    finally:
        proc.terminate()
        proc.wait(timeout=10)
