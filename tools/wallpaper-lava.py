#!/usr/bin/env python3
"""Obsidian Bloom animated wallpaper: a lava lamp, rendered once into a seamless loop.

Original procedural art: soft glowing blobs rise, stretch, merge and sink in a dark (night) or pale (day) liquid.
Metaballs: each blob moves on a path whose every term turns a whole number of times per loop, so the last frame
flows into the first. Purple (#A020F0 family) so the song-colour tint can recolour it.

  python3 tools/wallpaper-lava.py night out.mp4             # full loop (needs numpy + ffmpeg)
  python3 tools/wallpaper-lava.py night still.png --still 0.2
  python3 tools/wallpaper-lava.py night prev.gif --preview  # quick low-res look at the motion
"""
import subprocess
import sys

import numpy as np

W, H = 960, 540
FPS, SECONDS = 24, 48
FRAMES = FPS * SECONDS
TAU = 2 * np.pi

# name: (liquid top, liquid bottom, blob core, blob rim/glow)
PALETTES = {
    "night": ((2, 1, 6), (18, 4, 34), (96, 22, 160), (196, 128, 255)),
    "day": ((247, 244, 252), (230, 218, 248), (200, 160, 246), (150, 70, 225)),
}

# blobs: (x0, x-sway, x-turns, phase, rise-turns, radius, y-phase); integer turns -> seamless loop
rng0 = np.random.default_rng(5)
BLOBS = []
for i in range(11):
    BLOBS.append((rng0.uniform(0.08, 0.92), rng0.uniform(0.03, 0.08), int(rng0.integers(1, 3)) * rng0.choice([-1, 1]),
                  rng0.uniform(0, TAU), 1, rng0.uniform(0.07, 0.15), rng0.uniform(0, 1)))
# two big pools that stay near the bottom and the top (where a lamp's wax collects)
POOLS = ((0.5, 1.12, 0.40), (0.62, -0.16, 0.18))


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def frame(t, pal, gx, gy):
    a = TAU * t
    asp = gx.max()
    field = np.zeros_like(gx)
    for (x0, sway, xt, ph, rt, r, yph) in BLOBS:
        # rise and sink: a slow elliptic loop, faster in the middle (like warm wax), stretched while moving
        u = (t * rt + yph) % 1.0
        yv = 0.5 - 0.62 * np.cos(TAU * u)               # 1.12 (bottom) .. -0.12 (top)
        speed = abs(np.sin(TAU * u))
        cx = (x0 + sway * np.sin(xt * a + ph)) * asp
        sx, sy = r * (1 - 0.25 * speed), r * (1 + 0.45 * speed)
        d2 = ((gx - cx) / sx) ** 2 + ((gy - yv) / sy) ** 2
        field += 1.0 / (d2 + 0.25)
    for (px, py, r) in POOLS:
        d2 = ((gx - px * asp) / (r * 2.6)) ** 2 + ((gy - py) / r) ** 2
        field += 1.2 / (d2 + 0.25)
    # blob body + soft edge, rim light, outer glow
    body = smooth(2.2, 2.9, field)
    rim = np.clip(1 - np.abs(field - 2.55) / 0.35, 0, 1) ** 2
    glow = smooth(0.9, 2.6, field) * (1 - body)
    shade = smooth(2.6, 7.0, field)                     # cores a little deeper, like light passing through wax

    top, bot, core, edge = (np.array(c, np.float32) / 255 for c in pal)
    yn = gy / gy.max()
    c = top + (bot - top) * (yn ** 1.6)[..., None]      # the lamp lit from below
    c = c + (edge - c) * (glow * 0.18)[..., None]
    # wax lit from inside: a soft brighter heart, never darker (dark cores read as holes)
    blob = core + (edge - core) * (shade * 0.35)[..., None]
    c = c + (blob - c) * body[..., None]
    c = c + (edge - c) * (rim * 0.4)[..., None]
    return c


def render(t, pal, gx, gy, rng):
    c = frame(t, pal, gx, gy)
    c = c + (rng.random(c.shape[:2], dtype=np.float32)[..., None] - 0.5) / 255 * 1.5
    return (np.clip(c, 0, 1) * 255 + 0.5).astype(np.uint8)


def grid(w, h):
    gx, gy = np.meshgrid(np.linspace(0, W / H, w, dtype=np.float32), np.linspace(0, 1, h, dtype=np.float32))
    return gx, gy


def main():
    mode, out = sys.argv[1], sys.argv[2]
    pal = PALETTES[mode]
    rng = np.random.default_rng(3)
    if "--preview" in sys.argv:
        gx, gy = grid(W // 2, H // 2)
        enc = subprocess.Popen(["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s",
                                f"{W // 2}x{H // 2}", "-r", "8", "-i", "-", "-loop", "0", out], stdin=subprocess.PIPE)
        for i in range(0, FRAMES, 6):
            enc.stdin.write(render(i / FRAMES, pal, gx, gy, rng).tobytes())
        enc.stdin.close()
        sys.exit(enc.wait())
    gx, gy = grid(W, H)
    if "--still" in sys.argv:
        from PIL import Image
        i = sys.argv.index("--still")
        t = float(sys.argv[i + 1]) if len(sys.argv) > i + 1 else 0.2
        Image.fromarray(render(t, pal, gx, gy, rng)).save(out)
        return
    enc = subprocess.Popen(
        ["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
         "-i", "-", "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-tune", "grain", "-pix_fmt", "yuv420p",
         "-g", str(FPS * 2), "-movflags", "+faststart", "-an", out], stdin=subprocess.PIPE)
    for i in range(FRAMES):
        enc.stdin.write(render(i / FRAMES, pal, gx, gy, rng).tobytes())
    enc.stdin.close()
    sys.exit(enc.wait())


if __name__ == "__main__":
    main()
