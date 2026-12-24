"""Validate the legacy kernel header and appended DS213j hardware description."""
import pathlib
import struct
import subprocess
import sys
import zlib

directory = pathlib.Path(sys.argv[1])
image = (directory / "mtd1-kernel.uImage").read_bytes()
limit = 0x2D0000
header = bytearray(image[:64])
payload = image[64:]
magic, hcrc, _, size, load, entry, dcrc, os, arch, typ, comp, _ = struct.unpack(">7I4B32s", header)
header[4:8] = bytes(4)
if (magic, load, entry, os, arch, typ, comp) != (0x27051956, 0x8000, 0x8000, 5, 2, 2, 0):
    raise SystemExit("Unexpected U-Boot kernel header")
if len(payload) != size or len(image) > limit:
    raise SystemExit(f"Kernel length {len(image)}, slot {limit}")
if hcrc != zlib.crc32(header) or dcrc != zlib.crc32(payload):
    raise SystemExit("U-Boot CRC mismatch")
dtb = directory / "armada-370-synology-ds213j.dtb"
compatible = subprocess.check_output(["fdtget", dtb, "/", "compatible"], text=True).split()
if "synology,ds213j" not in compatible or not payload.endswith(dtb.read_bytes()):
    raise SystemExit("DS213j device tree mismatch")
print(f"mtd1-kernel.uImage: {len(image)} bytes, {limit - len(image)} bytes free")
