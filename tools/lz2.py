"""Minimal LC_LZ2 decompressor (format spec: https://sneslab.net/wiki/LC_LZ2)."""


def decompress(data):
    out = bytearray()
    i = 0
    n = len(data)
    while i < n:
        h = data[i]
        i += 1
        if h == 0xFF:
            break
        cmd = h >> 5
        ln = h & 0x1F
        if cmd == 7:
            cmd = (h >> 2) & 7
            ln = ((h & 3) << 8) | data[i]
            i += 1
        ln += 1
        if cmd == 0:
            out += data[i:i + ln]
            i += ln
        elif cmd == 1:
            out += bytes([data[i]]) * ln
            i += 1
        elif cmd == 2:
            pat = data[i:i + 2]
            i += 2
            out += (pat * ((ln + 1) // 2))[:ln]
        elif cmd == 3:
            b = data[i]
            i += 1
            out += bytes((b + k) & 0xFF for k in range(ln))
        elif cmd == 4:
            off = (data[i] << 8) | data[i + 1]
            i += 2
            for k in range(ln):
                out.append(out[off + k])
        else:
            raise ValueError("unused LC_LZ2 command %d" % cmd)
    return bytes(out)
