#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Génère l'icône 1024x1024 de l'app (PNG RGB opaque, sans dépendance externe).

Usage : python tools/make_icon.py [chemin_de_sortie.png]
Défaut : ios/GTA6Port/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
"""
from __future__ import annotations

import math
import struct
import sys
import zlib
from pathlib import Path


def clamp(v: float, lo: float = 0.0, hi: float = 1.0) -> float:
    return lo if v < lo else hi if v > hi else v


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    t = clamp((x - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


def dist_segment(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    length2 = vx * vx + vy * vy
    t = 0.0 if length2 == 0 else clamp((wx * vx + wy * vy) / length2)
    dx = px - (ax + t * vx)
    dy = py - (ay + t * vy)
    return math.hypot(dx, dy)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def mix(c1, c2, t):
    return tuple(lerp(c1[i], c2[i], t) for i in range(3))


def render(size: int = 1024) -> bytes:
    # Segments du « VI » (coordonnées normalisées 0..1)
    v_segments = [((0.245, 0.27), (0.405, 0.73)), ((0.405, 0.73), (0.565, 0.27))]
    i_segments = [((0.705, 0.27), (0.705, 0.73)), ((0.705, 0.27), (0.775, 0.27)),
                  ((0.705, 0.73), (0.775, 0.73))]
    stroke = 0.046  # demi-épaisseur

    rows = bytearray()
    for y in range(size):
        rows.append(0)  # filtre PNG "None"
        ny = (y + 0.5) / size
        for x in range(size):
            nx = (x + 0.5) / size

            # Fond : dégradé diagonal navy -> violet
            t = clamp((nx * 0.55 + ny * 0.9))
            base = mix((0.030, 0.036, 0.070), (0.115, 0.040, 0.170), t)

            # Halo rose en bas à droite + halo cyan en haut à gauche
            d_pink = math.hypot(nx - 0.80, ny - 0.86)
            glow_pink = 0.55 * math.exp(-(d_pink * d_pink) / 0.085)
            d_cyan = math.hypot(nx - 0.12, ny - 0.10)
            glow_cyan = 0.22 * math.exp(-(d_cyan * d_cyan) / 0.060)

            r = base[0] + glow_pink * 0.95 + glow_cyan * 0.06
            g = base[1] + glow_pink * 0.20 + glow_cyan * 0.42
            b = base[2] + glow_pink * 0.48 + glow_cyan * 0.55

            # Distance minimale aux traits du VI
            d = 9.0
            for segs in (v_segments, i_segments):
                for (a, b2) in segs:
                    dd = dist_segment(nx, ny, a[0], a[1], b2[0], b2[1])
                    if dd < d:
                        d = dd

            # Contour néon : glow large + cœur net
            glow = math.exp(-((max(0.0, d - stroke)) ** 2) / 0.0017)
            core = 1.0 - smoothstep(stroke - 0.006, stroke + 0.004, d)

            neon = mix((1.00, 0.36, 0.58), (1.00, 0.78, 0.38), clamp((ny - 0.25) / 0.5))
            r += glow * 0.55 * neon[0] + core * neon[0]
            g += glow * 0.55 * neon[1] + core * neon[1]
            b += glow * 0.55 * neon[2] + core * neon[2]

            # Liseré bas (signature « sunstrip »)
            if 0.865 < ny < 0.895 and 0.16 < nx < 0.84:
                bar = 1.0 - abs(nx - 0.5) * 1.7
                if bar > 0:
                    r += bar * 0.55 * neon[0]
                    g += bar * 0.55 * neon[1]
                    b += bar * 0.55 * neon[2]

            rows += bytes((
                int(clamp(r) * 255 + 0.5),
                int(clamp(g) * 255 + 0.5),
                int(clamp(b) * 255 + 0.5),
            ))
    return bytes(rows)


def chunk(tag: bytes, data: bytes) -> bytes:
    return (struct.pack(">I", len(data)) + tag + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))


def write_png(path: Path, size: int, raw_rows: bytes) -> None:
    ihdr = struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)  # 8 bits, RGB
    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", ihdr)
           + chunk(b"IDAT", zlib.compress(raw_rows, 9))
           + chunk(b"IEND", b""))
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def main() -> int:
    default = (Path(__file__).resolve().parent.parent
               / "ios" / "GTA6Port" / "Resources" / "Assets.xcassets"
               / "AppIcon.appiconset" / "AppIcon-1024.png")
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else default
    size = 1024
    print(f"[icône] rendu {size}x{size}…")
    raw = render(size)
    write_png(out, size, raw)
    print(f"[icône] écrit : {out} ({out.stat().st_size:,} octets)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
