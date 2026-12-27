#!/usr/bin/env bash
# Build smw-coop.ips from source.
#
# Needs:
#   ASAR    - asar (v1.91), https://github.com/RPGHacker/asar
#   SQUISH  - snes-squish CLI, https://github.com/SMW-Editor/snes-squish
#   SMWDISX - SMWDisX source tree, https://github.com/IsoFrieze/SMWDisX
# Environment variables override the defaults below.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")" && pwd)
BUILD=${BUILD:-$ROOT/build}
ASAR=${ASAR:-asar}
SQUISH=${SQUISH:-snes-squish}
SMWDISX=${SMWDISX:-$ROOT/vendor/smwdisx}
PALETTE=${PALETTE:-$ROOT/rom/cmc.pal}

WORK="$BUILD/smwdisx"
rm -rf "$WORK"
mkdir -p "$BUILD"
cp -r "$SMWDISX" "$WORK"

asm() { # asm <out> - assemble the unmodified SMWDisX source (US version)
    rm -f "$1"
    (cd "$WORK" && "$ASAR" -wno1009 -wno1018 --fix-checksum=off \
        --symbols=nocash --define _VER=!__VER_U smw.asm "$1")
}

# 1. base ROM: stock Super Mario World (US), assembled from source
asm "$BUILD/base.sfc"
python3 - "$BUILD/base.sfc" <<'EOF'
import sys
rom = open(sys.argv[1], "rb").read()
assert len(rom) == 0x80000, "unexpected base ROM size %#x" % len(rom)
assert rom[0x7FC0:0x7FD5] == b"SUPER MARIOWORLD     ", "base ROM is not SMW (U)"
EOF

# 2. insert graphics (rom/Graphics/AllGFX.bin) and palettes into the base ROM
python3 "$ROOT/tools/extract_gfx.py" "$ROOT/rom/Graphics/AllGFX.bin" \
    "$WORK/gfx/u" "$SQUISH"
asm "$BUILD/patched.sfc"
python3 - "$BUILD/patched.sfc" "$PALETTE" <<'EOF'
import sys
rom = bytearray(open(sys.argv[1], "r+b").read())
pal = open(sys.argv[2], "rb").read()
assert len(pal) == 2016
# the palette data starts at $00:B0A0 in SMW (US); sanity check its first colour
assert rom[0x30a0:0x30a2] == bytes.fromhex("9f 5b"), "unexpected palette base"
rom[0x30a0:0x30a0 + len(pal)] = pal
open(sys.argv[1], "wb").write(rom)
EOF

# 3. apply the co-op patch (this also expands the ROM to 1MB for freespace)
(cd "$ROOT" && "$ASAR" co-op.asm "$BUILD/patched.sfc")

# 4. diff against the clean base ROM -> IPS
python3 "$ROOT/tools/make_ips.py" "$BUILD/base.sfc" "$BUILD/patched.sfc" \
    "$BUILD/smw-coop.ips"
echo "Built $BUILD/smw-coop.ips"
