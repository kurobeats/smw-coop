#!/usr/bin/env python3
"""Turn Lunar Magic's joined AllGFX.bin back into compressed per-file SMW GFX.

AllGFX.bin stores each GFX file in Lunar Magic's joined layout: some files
(3bpp in the ROM) have been expanded to 4bpp, others are untouched. We undo
that, compress the result with an LC_LZ2 compressor (snes-squish) and write
the *_comp.bin files the SMW disassembly expects.

usage: extract_gfx.py <AllGFX.bin> <outdir> <snes-squish-bin>
"""
import os
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lz2 import decompress  # noqa: E402

# GFX id -> (offset in AllGFX.bin, 4bpp-expanded?, stored size)
# GFX00-26 are 3bpp files expanded to 0x1000 bytes by Lunar Magic.
LAYOUT = {}
for i in range(0x27):
    LAYOUT[i] = (i * 0x1000, True, 0x1000)
LAYOUT.update({
    0x27: (0x27000, False, 0xC00),
    0x28: (0x27C00, False, 0x800),
    0x29: (0x28400, False, 0x800),
    0x2A: (0x28C00, False, 0x800),
    0x2B: (0x29400, False, 0x800),
    0x2C: (0x29C00, True, 0x1000),
    0x2D: (0x2AC00, True, 0x1000),
    0x2E: (0x2BC00, True, 0x1000),
    0x2F: (0x2CC00, False, 0x400),
    0x30: (0x2D000, True, 0x800),
    0x31: (0x2D800, True, 0x800),
    0x32: (0x2E000, False, 0x5D00),
    0x33: (0x33D00, True, 0x3000),
})


def unexpand(tile_data):
    """Lunar Magic 4bpp tile (32B) -> 3bpp tile (24B)."""
    out = bytearray()
    for t in range(0, len(tile_data), 32):
        tile = tile_data[t:t + 32]
        out += tile[0:16] + bytes(tile[16:32:2])
    return bytes(out)


def main():
    allgfx_path, outdir, squish = sys.argv[1:4]
    allgfx = open(allgfx_path, "rb").read()
    end = max(off + size for off, _, size in LAYOUT.values())
    if len(allgfx) != end:
        sys.exit("AllGFX.bin size %#x != expected %#x" % (len(allgfx), end))

    with tempfile.TemporaryDirectory() as tmp:
        for gfx_id, (off, expanded, size) in sorted(LAYOUT.items()):
            data = allgfx[off:off + size]
            comp = os.path.join(outdir, "GFX%02X_comp.bin" % gfx_id)
            old_size = os.path.getsize(comp)
            if expanded:
                data = unexpand(data)
            if decompress(open(comp, "rb").read()) == data:
                continue  # unmodified graphic, keep the vanilla compressed data
            raw = os.path.join(tmp, "GFX%02X.raw" % gfx_id)
            with open(raw, "wb") as f:
                f.write(data)
            subprocess.run([squish, "-a", "lz2", "compress", raw, comp],
                           check=True, stdout=subprocess.DEVNULL)
            # self-check: SMW stops at the 0xFF terminator, and our own
            # decompressor must reproduce the input
            blob = open(comp, "rb").read()
            if not blob.endswith(b"\xff") or decompress(blob) != data:
                sys.exit("LC_LZ2 roundtrip failed for GFX%02X" % gfx_id)
            # SMW only reads up to the 0xFF terminator, so pad back up to the
            # vanilla compressed size: that keeps every ROM address unchanged
            # and the resulting IPS patch small.
            if len(blob) < old_size:
                blob += b"\x00" * (old_size - len(blob))
            with open(comp, "wb") as f:
                f.write(blob)


if __name__ == "__main__":
    main()
