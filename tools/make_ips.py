#!/usr/bin/env python3
"""Create an IPS patch between two ROM images.

usage: make_ips.py <original> <modified> <out.ips>
"""
import sys

MAX_HUNK = 0xFFFF
GAP = 8
EOF_OFFSET = 0x454F46  # a hunk must not start here or patchers see "EOF"


def hunks(a, b):
    """Yield (start, end) byte ranges where a and b differ (small gaps merged).

    Missing bytes in the shorter image count as 0x00, so a ROM that was only
    zero-extended does not produce hunks."""
    n = max(len(a), len(b))
    i = 0
    while i < n:
        av = a[i] if i < len(a) else 0
        bv = b[i] if i < len(b) else 0
        if av == bv:
            i += 1
            continue
        start = i
        end = i
        j = i
        while j < n:
            av = a[j] if j < len(a) else 0
            bv = b[j] if j < len(b) else 0
            if av != bv:
                j += 1
                end = j
                continue
            k = j
            while k < n and k - j <= GAP:
                avk = a[k] if k < len(a) else 0
                bvk = b[k] if k < len(b) else 0
                if avk != bvk:
                    break
                k += 1
            if k == n or k - j > GAP:
                break
            j = k
            end = j
        yield start, end
        i = end


def apply_ips(orig, patch):
    assert patch[:5] == b"PATCH"
    out = bytearray(orig)
    i = 5
    while True:
        off = int.from_bytes(patch[i:i + 3], "big")
        if off == EOF_OFFSET:
            break
        ln = int.from_bytes(patch[i + 3:i + 5], "big")
        data = patch[i + 5:i + 5 + ln]
        if off + ln > len(out):
            out += b"\x00" * (off + ln - len(out))
        out[off:off + ln] = data
        i += 5 + ln
    return bytes(out)


def main():
    orig = open(sys.argv[1], "rb").read()
    mod = open(sys.argv[2], "rb").read()
    body = bytearray()
    last = 0
    for start, end in hunks(orig, mod):
        pos = start
        while pos < end:
            chunk_end = min(end, pos + MAX_HUNK)
            if pos == EOF_OFFSET:
                pos -= 1
            data = mod[pos:chunk_end]
            body += pos.to_bytes(3, "big") + len(data).to_bytes(2, "big") + data
            pos = chunk_end
            last = pos
    if last < len(mod):
        # force the patched file to end up exactly as big as the modified image
        body += (len(mod) - 1).to_bytes(3, "big") + b"\x00\x01" + mod[-1:]

    ips = bytes(b"PATCH" + body + b"EOF")
    if len(mod) != len(orig):
        ips += len(mod).to_bytes(3, "big")

    if apply_ips(orig, ips) != mod:
        sys.exit("IPS self-check failed")
    open(sys.argv[3], "wb").write(ips)


if __name__ == "__main__":
    main()
