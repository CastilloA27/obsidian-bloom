#!/usr/bin/env python3
"""Obsidian Bloom animated wallpaper: purple ink drifting in water, rendered once into a seamless loop.

Original procedural art (look direction: the owner's Gemini reference, docs/reference/gemini/wallpaper-night.gif):
dense ink clouds along the bottom, thin wisps curling down from the top, each wisp with a soft bright edge.
Built like wallpaper-fluid.py: a domain-warped field whose time terms all turn a whole number of times per loop,
so the last frame flows into the first. Purple (#A020F0 family) so the song-colour tint can recolour it.

  python3 tools/wallpaper-ink.py night out.mp4            # full loop (needs numpy + ffmpeg)
  python3 tools/wallpaper-ink.py night still.png --still  # one frame, to check the look
"""
import subprocess
import sys

import numpy as np

W, H = 960, 540
FPS, SECONDS = 24, 60   # slow drift: one noise period per minute
FRAMES = FPS * SECONDS
TAU = 2 * np.pi

# name: (water, cloud, wisp, edge) as 0-255 RGB
PALETTES = {
    "night": ((2, 1, 5), (40, 12, 78), (104, 46, 176), (206, 168, 255)),
    "day": ((244, 241, 250), (214, 196, 240), (168, 112, 230), (120, 40, 200)),
}


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


class Noise:
    """3D value noise, periodic in z (time) with period PZ, so animating z over one period loops seamlessly."""
    PZ = 6

    def __init__(self, seed, octaves=4, size=64):
        rng = np.random.default_rng(seed)
        self.tabs = [rng.uniform(-1, 1, (self.PZ, size, size)).astype(np.float32) for _ in range(octaves)]
        self.size = size

    def _one(self, tab, x, y, z):
        n = self.size
        ix, iy, iz = np.floor(x), np.floor(y), np.floor(z)
        fx, fy, fz = x - ix, y - iy, z - iz
        fx, fy, fz = (f * f * f * (f * (f * 6 - 15) + 10) for f in (fx, fy, fz))   # quintic fade
        ix, iy, iz = ix.astype(np.int64) % n, iy.astype(np.int64) % n, iz.astype(np.int64) % self.PZ
        jx, jy, jz = (ix + 1) % n, (iy + 1) % n, (iz + 1) % self.PZ
        def lerp(a, b, t):
            return a + (b - a) * t
        c0 = lerp(lerp(tab[iz, iy, ix], tab[iz, iy, jx], fx), lerp(tab[iz, jy, ix], tab[iz, jy, jx], fx), fy)
        c1 = lerp(lerp(tab[jz, iy, ix], tab[jz, iy, jx], fx), lerp(tab[jz, jy, ix], tab[jz, jy, jx], fx), fy)
        return lerp(c0, c1, fz)

    def fbm(self, x, y, z):
        v, amp, f = 0, 0.5, 1.0
        for tab in self.tabs:
            v = v + amp * self._one(tab, x * f, y * f, z)
            amp, f = amp * 0.42, f * 2.03
        return v          # ~ -0.5 .. 0.5


N = Noise(11)


def frame(t, pal, gx, gy, yn, rng):
    z = t * Noise.PZ                                  # one full period per loop
    x, y = gx, gy
    # domain warp twice (ink curls); the second warp follows the first so billows fold into each other
    qx = N.fbm(x, y, z)
    qy = N.fbm(x + 5.2, y + 1.3, z + 2.0)
    rx = N.fbm(x + 2.4 * qx + 1.7, y + 2.4 * qy + 9.2, z + 1.0)
    ry = N.fbm(x + 2.4 * qx + 8.3, y + 2.4 * qy + 2.8, z + 3.0)
    f = N.fbm(x + 2.2 * rx, y + 2.2 * ry - 0.4, z + 4.0)
    # ink sinks: a heavy bank along the bottom, softer tendrils hanging from the top, the middle mostly clear
    bottom = smooth(0.22, 1.0, yn + 0.45 * rx + 0.25 * f)
    top = smooth(0.48, 0.0, yn - 0.40 * ry) * 0.7
    mass = np.clip(bottom + top, 0, 1)
    dens = np.clip(smooth(-0.38, 0.5, f + 0.3 * rx) * mass * 1.1, 0, 1)
    # lit edges: where the density changes fastest (the rim of each billow catches the light)
    gy_, gx_ = np.gradient(dens)
    rim = np.clip(np.sqrt(gx_ * gx_ + gy_ * gy_) * 30 * dens.shape[1] / 960, 0, 1) ** 1.8   # per 960 px
    # inner wisps: a few soft contours inside the clouds
    wisp = np.exp(-((f * 3.0 + rx * 1.5) % 1.0 - 0.5) ** 2 / 0.008) * dens * 0.2

    water, cl, wi, ed = (np.array(c, np.float32) / 255 for c in pal)
    c = water + (cl - water) * (dens ** 1.25)[..., None]
    c = c + (wi - c) * (np.clip(dens * (0.45 + 0.9 * np.abs(qx)), 0, 1) * 0.5)[..., None]
    c = c + (ed - c) * (np.clip(rim * 0.5 + wisp, 0, 1) * 0.5)[..., None]
    c = c + (rng.random(c.shape[:2], dtype=np.float32)[..., None] - 0.5) / 255 * 1.5
    return (np.clip(c, 0, 1) * 255 + 0.5).astype(np.uint8)


def main():
    mode, out = sys.argv[1], sys.argv[2]
    pal = PALETTES[mode]
    sx = np.linspace(0, 1.5 * W / H, W, dtype=np.float32)
    sy = np.linspace(0, 1.5, H, dtype=np.float32)
    gx, gy = np.meshgrid(sx, sy)
    yn = np.broadcast_to(np.linspace(0, 1, H, dtype=np.float32)[:, None], (H, W))
    rng = np.random.default_rng(11)
    if "--preview" in sys.argv:          # quick look at the motion: every 8th frame at 1/4 size
        out_w, out_h = W // 2, H // 2
        sx2, sy2 = np.linspace(0, 1.5 * W / H, out_w, dtype=np.float32), np.linspace(0, 1.5, out_h, dtype=np.float32)
        gx2, gy2 = np.meshgrid(sx2, sy2)
        yn2 = np.broadcast_to(np.linspace(0, 1, out_h, dtype=np.float32)[:, None], (out_h, out_w))
        enc = subprocess.Popen(["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s",
                                f"{out_w}x{out_h}", "-r", "8", "-i", "-", "-vf", "fps=8", "-loop", "0", out],
                               stdin=subprocess.PIPE)
        for i in range(0, FRAMES, 6):
            enc.stdin.write(frame(i / FRAMES, pal, gx2, gy2, yn2, rng).tobytes())
        enc.stdin.close()
        sys.exit(enc.wait())
    if "--still" in sys.argv:
        from PIL import Image
        t = float(sys.argv[sys.argv.index("--still") + 1]) if len(sys.argv) > sys.argv.index("--still") + 1 else 0.15
        Image.fromarray(frame(t, pal, gx, gy, yn, rng)).save(out)
        return
    enc = subprocess.Popen(
        ["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
         "-i", "-", "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-tune", "grain", "-pix_fmt", "yuv420p",
         "-g", str(FPS * 2), "-movflags", "+faststart", "-an", out], stdin=subprocess.PIPE)
    lo, hi = 0, FRAMES
    if "--chunk" in sys.argv:            # --chunk k/n: render only part k of n (join the parts with ffmpeg concat)
        k, n = map(int, sys.argv[sys.argv.index("--chunk") + 1].split("/"))
        lo, hi = FRAMES * k // n, FRAMES * (k + 1) // n
    for i in range(lo, hi):
        enc.stdin.write(frame(i / FRAMES, pal, gx, gy, yn, rng).tobytes())
    enc.stdin.close()
    sys.exit(enc.wait())


if __name__ == "__main__":
    main()
