# -*- coding: utf-8 -*-
"""Generate power-state icons (moon for sleep, power symbol for hibernate).

Draws 256x256 RGBA icons with pure stdlib (no Pillow) and writes both a PNG
preview and a PNG-payload ICO (supported on Windows Vista+). Output directory
is caller-supplied; no machine-specific paths are embedded.
"""
import argparse
import math
import os
import struct
import zlib

S = 256


def clamp(v, a=0.0, b=1.0):
    return max(a, min(b, v))


def smooth(edge0, edge1, x):
    t = clamp((x - edge0) / (edge1 - edge0))
    return t * t * (3 - 2 * t)


def write_png(path, w, h, rgba):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw.extend(rgba[y * w * 4:(y + 1) * w * 4])

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

    data = b"\x89PNG\r\n\x1a\n"
    data += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    data += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(data)
    return data


def make_ico(png_bytes, size):
    sb = 0 if size >= 256 else size  # 0 means 256 in ICO dir entry
    header = struct.pack("<HHH", 0, 1, 1)
    entry = struct.pack("<BBBBHHII", sb, sb, 0, 0, 1, 32, len(png_bytes), 6 + 16)
    return header + entry + png_bytes


def blend(dst, i, color, a):
    if a <= 0:
        return
    a = clamp(a)
    for c in range(3):
        dst[i + c] = int(dst[i + c] * (1 - a) + color[c] * a)
    dst[i + 3] = 255


def draw_sleep():
    """Deep-indigo badge with a crescent moon and four-point stars."""
    px = bytearray([0, 0, 0, 0] * (S * S))
    cx = cy = S / 2
    for y in range(S):
        for x in range(S):
            i = (y * S + x) * 4
            dx, dy = x - cx, y - cy
            d = math.hypot(dx, dy)
            bg = 1.0 - smooth(119, 123, d)
            if bg <= 0:
                continue
            t = clamp(d / 122)
            r = int(38 * (1 - t) + 12 * t)
            g = int(54 * (1 - t) + 20 * t)
            b = int(104 * (1 - t) + 48 * t)
            hl = clamp((-(dx + dy) / S) * 1.3 + 0.35) * 0.25
            blend(px, i, (int(r + 40 * hl), int(g + 46 * hl), int(b + 60 * hl)), bg)
            d_out = math.hypot(dx + 6, dy - 2)
            d_in = math.hypot(dx - 20, dy - 16)
            moon = (1.0 - smooth(72, 75, d_out)) * smooth(60, 64, d_in)
            if moon > 0:
                mt = clamp((dx + dy + 80) / 200)
                blend(px, i, (int(255 - 20 * mt), int(240 - 24 * mt), int(170 - 30 * mt)), moon * bg)
            for sx, sy, ss in [(78, 74, 13), (96, 172, 9), (188, 96, 8), (176, 186, 6)]:
                sdx, sdy = x - sx, y - sy
                sr = math.hypot(sdx, sdy)
                th = math.atan2(sdy, sdx)
                star_r = ss * (0.30 + 0.70 * abs(math.cos(2 * th)) ** 6)
                glow = 1.0 - smooth(ss * 0.6, ss * 2.2, sr)
                core = 1.0 - smooth(star_r - 1.5, star_r + 0.5, sr)
                blend(px, i, (255, 252, 224), clamp(core * 0.95 + glow * 0.18) * bg)
    return bytes(px)


def draw_hibernate():
    """Deep-teal badge with a standard power symbol (broken ring + vertical bar)."""
    px = bytearray([0, 0, 0, 0] * (S * S))
    cx = cy = S / 2
    for y in range(S):
        for x in range(S):
            i = (y * S + x) * 4
            dx, dy = x - cx, y - cy
            d = math.hypot(dx, dy)
            bg = 1.0 - smooth(119, 123, d)
            if bg <= 0:
                continue
            t = clamp(d / 122)
            r = int(22 * (1 - t) + 8 * t)
            g = int(78 * (1 - t) + 30 * t)
            b = int(92 * (1 - t) + 44 * t)
            hl = clamp((-(dx + dy) / S) * 1.3 + 0.35) * 0.22
            blend(px, i, (int(r + 30 * hl), int(g + 42 * hl), int(b + 46 * hl)), bg)
            ry = dy - 12
            rr = math.hypot(dx, ry)
            ang = math.atan2(ry, dx)
            ring = smooth(50, 52, rr) * (1.0 - smooth(64, 66, rr))
            top = abs(ang + math.pi / 2)
            if top > math.pi:
                top = 2 * math.pi - top
            ring_a = ring * smooth(0.38, 0.50, top)
            bar = (1.0 - smooth(6.5, 8.0, abs(dx))) * smooth(-74, -70, ry) * (1.0 - smooth(-14, -10, ry))
            blend(px, i, (168, 236, 246), clamp(max(ring_a, bar)) * bg)
    return bytes(px)


def build(out_dir, name, draw):
    os.makedirs(out_dir, exist_ok=True)
    png = write_png(os.path.join(out_dir, name + "_preview.png"), S, S, draw())
    with open(os.path.join(out_dir, name + ".ico"), "wb") as f:
        f.write(make_ico(png, S))


def main():
    ap = argparse.ArgumentParser(description="Generate sleep/hibernate icons (ICO + PNG preview)")
    ap.add_argument("--out-dir", default="./icons", help="Directory to write icons into")
    a = ap.parse_args()
    build(a.out_dir, "sleep", draw_sleep)
    build(a.out_dir, "hibernate", draw_hibernate)
    print("icons written to:", os.path.abspath(a.out_dir))


if __name__ == "__main__":
    main()
