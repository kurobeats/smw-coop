#!/usr/bin/env python3
"""Pixel-golden and sprite-color checks for BizHawk dual-Yoshi screenshots.

Runs after the junkrat Lua suite and screenshot fetch. Screenshots stay ignored
under build/test-results; only crop hashes live here so the oracle asserts
rendered pixels rather than RAM/OAM state.
"""
import hashlib
import sys
from pathlib import Path

try:
    from PIL import Image
except Exception as exc:  # pragma: no cover
    print(f"FAIL pixel_check_pillow {exc}")
    sys.exit(2)

# Hash source: BizHawk 2.11.1 on junkrat, ROM sha256
# 66a0dd28afbd9bbd94212523c4115a7c5498698cccc189975e5438f2cf5970ba.
# Crops are (left, top, right, bottom) RGB bytes. Hash changes are visual
# regressions or intentional render changes and must be reviewed.
EXPECTED = {
    "dual_setup_mount.png": {
        "p1_yoshi": ((104, 156, 136, 198),
                     "df216fc9cf9f095f6d88b08241d764375d0110387815ffe4cbd4d605c0baf897"),
        "p2_yoshi": ((24, 156, 56, 198),
                     "ab714e59371bac6e6d3fc82693c95d7367ebc6c70dc9463bbe1fb24cf54c85c2"),
    },
    "dual_tongue_both.png": {
        "p1_yoshi_tongue": ((104, 150, 180, 200),
                            "8a30998a6f9302d30c83eb27ec81d525a8a006fe28e00567e8abc459e2412e3e"),
        "p2_yoshi_tongue": ((20, 150, 96, 200),
                            "1089946264e3a2aeb79df7fecca40b7ad053911c8a7d905b4b202da9275b0a0a"),
    },
    "dual_berry_egg_sequential.png": {
        "p1_yoshi_egg": ((100, 150, 190, 205),
                         "dd65902fbcaca1b6f46ccd91f8ea408a07a961305c82c597284afc6a5025cef5"),
        "p2_yoshi_egg": ((20, 150, 100, 205),
                         "828c7d790e28777e0e1932130088dd385a3cdedfab7de6532023c5a077b7ce3c"),
    },
    "dual_shell_simultaneous.png": {
        "p1_yoshi": ((104, 156, 136, 198),
                     "f5dc4c426f709d3a965e3b38bd61948a4be5b54dab8d53c3f3a62d33ba44a50c"),
        "p2_yoshi": ((24, 156, 56, 198),
                     "4a7ea30bd3deb708eade0f50837868398bdbcc5968f63d280542383166ebcc4e"),
    },
}

# Yoshi sprite palette pixels (greens, white eye/highlight, brown saddle/face).
YOSHI_GREEN = {(0, 89, 16), (33, 105, 0), (0, 203, 0), (66, 121, 0), (0, 251, 0)}
YOSHI_WHITE = {(255, 251, 255)}


def main() -> int:
    root = Path(sys.argv[1] if len(sys.argv) > 1 else "build/test-results/issues-fix/final/dual")
    passed = 0
    failed = 0

    def check(name, cond, detail=""):
        nonlocal passed, failed
        if cond:
            passed += 1
            print(f"PASS {name}" + (f" {detail}" if detail else ""))
        else:
            failed += 1
            print(f"FAIL {name}" + (f" {detail}" if detail else ""))

    for fname, regions in EXPECTED.items():
        path = root / fname
        if not path.exists():
            check(f"{fname}_exists", False, f"missing {path}")
            continue
        im = Image.open(path).convert("RGB")
        check(f"{fname}_size", im.size == (256, 224), f"size={im.size}")
        for rname, (box, expected) in regions.items():
            crop = im.crop(box)
            got = hashlib.sha256(crop.tobytes()).hexdigest()
            check(f"{fname}_{rname}_golden", got == expected, f"sha256={got}")
            pixels = list(crop.get_flattened_data() if hasattr(crop, 'get_flattened_data') else crop.getdata())
            green = sum(1 for p in pixels if p in YOSHI_GREEN)
            white = sum(1 for p in pixels if p in YOSHI_WHITE)
            check(f"{fname}_{rname}_colors", green >= 150 and white >= 20,
                  f"green={green} white={white}")

    print(f"SUMMARY pass={passed} fail={failed}")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
