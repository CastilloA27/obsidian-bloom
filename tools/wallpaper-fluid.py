#!/usr/bin/env python3
"""Obsidian Bloom animated wallpaper: a slow purple fluid, rendered once into a seamless loop.

Original procedural art (domain-warped sine flow). Every time term turns a whole number of times per loop, so the
last frame flows straight into the first. DMS plays the result as a video wallpaper (hardware decode, paused while a
fullscreen app covers the monitor, while locked and while the monitors are off).

  python3 tools/wallpaper-fluid.py night out.mp4            # full loop (needs numpy + ffmpeg)
  python3 tools/wallpaper-fluid.py night still.png --still  # one frame, to check the look
"""
import subprocess
import sys

import numpy as np

# 960x540: the flow is soft, so DMS upscaling it is invisible, and three monitors each decoding + drawing a
# 1080p stream cost DMS ~27% of a core vs ~20% at 540p (measured live, 2026-12-16). Files are 4x smaller too.
W, H = 960, 540
FPS, SECONDS = 30, 24
FRAMES = FPS * SECONDS
TAU = 2 * np.pi

# name: (base, deep, glow, highlight) as 0-255 RGB; night stays dark so desktop icons and windows read on it
PALETTES = {
    "night": ((3, 2, 6), (34, 6, 58), (120, 18, 190), (196, 120, 255)),
    "day": ((236, 230, 244), (214, 196, 238), (176, 120, 232), (250, 246, 255)),
}


def frame(t, pal, gx, gy, rng):
    """t in [0, 1): position in the loop."""
    a = TAU * t
    x, y = gx.copy(), gy.copy()
    # domain warp: each layer bends the coordinates of the next; integer speeds -> seamless loop
    for i, (k, n, ph) in enumerate(((1.1, 1, 0.3), (1.9, 2, 1.7), (2.7, -1, 4.1), (3.6, 3, 2.2), (4.8, -2, 5.0)), 1):
        amp = 0.55 / i
        x = x + amp * np.sin(k * y + n * a + ph)
        y = y + amp * np.cos(k * x - n * a + ph * 0.7)
    v = 0.5 + 0.5 * np.sin(1.3 * x + 0.9 * y + np.sin(a) * 0.4)          # main flow bands
    w = 0.5 + 0.5 * np.sin(2.1 * x - 1.6 * y + 2 * a + 1.3)               # secondary current
    f = np.clip(v * 0.7 + w * 0.3, 0, 1)

    base, deep, glow, hi = (np.array(c, np.float32) / 255 for c in pal)
    # mostly base/deep, glow only on crests, highlight on the thinnest ridges
    c = base + (deep - base) * (f ** 1.6)[..., None]
    c = c + (glow - c) * (np.clip((f - 0.62) / 0.38, 0, 1) ** 2.2)[..., None]
    c = c + (hi - c) * (np.clip((f - 0.93) / 0.07, 0, 1) ** 3)[..., None] * 0.6

    # soft vignette toward the edges (night: darker edges; day: very light touch)
    r = np.sqrt(((gx - gx.mean()) / (np.ptp(gx) / 2)) ** 2 + ((gy - gy.mean()) / (np.ptp(gy) / 2)) ** 2)
    vig = np.clip(1 - 0.35 * r ** 2, 0.55, 1)[..., None]
    c = c * vig if pal is PALETTES["night"] else c * (0.9 + 0.1 * vig)

    # fine dither so dark gradients don't band after video compression
    c = c + (rng.random(c.shape[:2], dtype=np.float32)[..., None] - 0.5) / 255 * 1.5
    return (np.clip(c, 0, 1) * 255 + 0.5).astype(np.uint8)


def main():
    mode, out = sys.argv[1], sys.argv[2]
    pal = PALETTES[mode]
    sx = np.linspace(0, 3.2 * W / H, W, dtype=np.float32)
    sy = np.linspace(0, 3.2, H, dtype=np.float32)
    gx, gy = np.meshgrid(sx, sy)
    rng = np.random.default_rng(7)
    if "--still" in sys.argv:
        from PIL import Image
        Image.fromarray(frame(0.15, pal, gx, gy, rng)).save(out)
        return
    enc = subprocess.Popen(
        ["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
         "-i", "-", "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-tune", "grain", "-pix_fmt", "yuv420p",
         "-g", str(FPS * 2), "-movflags", "+faststart", "-an", out], stdin=subprocess.PIPE)
    for i in range(FRAMES):
        enc.stdin.write(frame(i / FRAMES, pal, gx, gy, rng).tobytes())
    enc.stdin.close()
    sys.exit(enc.wait())


if __name__ == "__main__":
    main()
