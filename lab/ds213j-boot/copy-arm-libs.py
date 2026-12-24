"""Copy an ARM program's ELF interpreter and transitive shared libraries."""
import pathlib
import re
import shutil
import subprocess
import sys

root = pathlib.Path(sys.argv[1])
pending = [root / name for name in sys.argv[2:]]
libdir = pathlib.Path("/usr/lib/arm-linux-gnueabihf")
while pending:
    elf = pending.pop()
    info = subprocess.check_output(["arm-linux-gnueabihf-readelf", "-dl", elf], text=True)
    names = re.findall(r"Shared library: \[([^\]]+)\]", info)
    names += [pathlib.Path(p).name for p in re.findall(r"Requesting program interpreter: ([^\]]+)", info)]
    for name in names:
        dest = root / "lib" / name
        if not dest.exists():
            shutil.copyfile(libdir / name, dest)
            dest.chmod(0o755)
            pending.append(dest)
