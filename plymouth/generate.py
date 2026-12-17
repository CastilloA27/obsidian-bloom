#!/usr/bin/env python3
"""Obsidian Bloom boot splash (Plymouth, two-step plugin), per docs/mockups/image14.jpeg.

A glowing eight-petal bloom on pure black with an accent arc sweeping beneath it. The bloom
breathes and the arc's bright head travels along the lower track, as one seamless loop.

Writes system_files/usr/share/plymouth/themes/obsidian-bloom/ (theme file + PNG frames).
Needs pycairo + Pillow (dev machine only; the frames are committed, the image build just copies them).
Deterministic: same input, same bytes.
"""
import json, math
from pathlib import Path

import cairo
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
TOK = json.loads((ROOT / "theme/tokens.json").read_text())
OUT = ROOT / "system_files/usr/share/plymouth/themes/obsidian-bloom"

ACCENT = TOK["night"]["accent"]      # #A020F0
ACCENT2 = TOK["night"]["accent2"]    # #D04BE8
SIZE = 360                           # frame canvas (px), centred on screen
CX, CY = SIZE / 2, SIZE / 2 - 14     # bloom centre
PETAL = 58                           # outer petal length
ARC_R = 96                           # arc radius around the bloom centre
ARC_A0, ARC_A1 = math.radians(28), math.radians(152)   # lower track (cairo angles: 90 deg = straight down)
FRAMES = 96                          # one loop; plymouth plays throbber frames at ~50 fps -> ~1.9 s


def hexrgb(h, a=1.0):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)) + (a,)


def petal(ctx, length, width, angle):
    """Almond-shaped petal from the centre outwards."""
    ctx.save()
    ctx.translate(CX, CY)
    ctx.rotate(angle)
    ctx.move_to(0, 0)
    ctx.curve_to(width, -length * 0.30, width * 0.9, -length * 0.78, 0, -length)
    ctx.curve_to(-width * 0.9, -length * 0.78, -width, -length * 0.30, 0, 0)
    ctx.close_path()
    ctx.restore()


def draw_bloom(ctx, breath):
    # back ring: 8 wide petals, then 8 narrower ones offset by 22.5 deg; translucent so overlaps glow brighter
    for i in range(8):
        petal(ctx, PETAL * (0.97 + 0.03 * breath), 21, i * math.pi / 4)
        g = cairo.LinearGradient(CX, CY, CX, CY - PETAL)
        g.add_color_stop_rgba(0, *hexrgb(ACCENT, 0.55))
        g.add_color_stop_rgba(1, *hexrgb(ACCENT2, 0.42))
        ctx.set_source(g)
        ctx.fill()
    for i in range(8):
        petal(ctx, PETAL * 0.78 * (0.96 + 0.04 * breath), 15, i * math.pi / 4 + math.pi / 8)
        ctx.set_source_rgba(*hexrgb(ACCENT2, 0.38))
        ctx.fill()
    # bright core
    core = cairo.RadialGradient(CX, CY, 0, CX, CY, 20)
    core.add_color_stop_rgba(0, 1, 0.92, 1, 0.95)
    core.add_color_stop_rgba(1, *hexrgb(ACCENT2, 0))
    ctx.set_source(core)
    ctx.arc(CX, CY, 20, 0, 2 * math.pi)
    ctx.fill()


def draw_arc(ctx, t):
    # dim full track
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    ctx.set_line_width(3)
    ctx.set_source_rgba(*hexrgb(ACCENT, 0.16))
    ctx.arc(CX, CY, ARC_R, ARC_A0, ARC_A1)
    ctx.stroke()
    # bright segment: travels left -> right along the track, easing in and out, length breathing
    e = 0.5 - 0.5 * math.cos(math.pi * t)            # eased 0 -> 1 over the loop
    span = ARC_A1 - ARC_A0
    seg = span * (0.30 + 0.25 * math.sin(math.pi * t))
    head = ARC_A0 + (span + seg) * e                   # head runs past the end so the tail exits too
    a0, a1 = max(ARC_A0, head - seg), min(ARC_A1, head)
    if a1 - a0 > 0.01:
        steps = 24
        for k in range(steps):                         # tail fades out towards its end
            s0 = a0 + (a1 - a0) * k / steps
            s1 = a0 + (a1 - a0) * (k + 1) / steps
            ctx.set_source_rgba(*hexrgb(ACCENT if k < steps * 0.6 else ACCENT2, 0.15 + 0.85 * (k + 1) / steps))
            ctx.arc(CX, CY, ARC_R, s0, s1 + 0.004)
            ctx.stroke()


def layer(draw):
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, SIZE, SIZE)
    ctx = cairo.Context(surf)
    ctx.set_antialias(cairo.ANTIALIAS_BEST)
    draw(ctx)
    surf.flush()
    # cairo ARGB32 is premultiplied BGRA (little-endian) -> straight RGBA for PIL
    im = Image.frombuffer("RGBa", (SIZE, SIZE), bytes(surf.get_data()), "raw", "BGRa", 0, 1)
    return im.convert("RGBA")


def frame(i):
    t = i / FRAMES
    breath = 0.5 - 0.5 * math.cos(2 * math.pi * t)     # 0..1..0, seamless
    sharp = layer(lambda c: (draw_bloom(c, breath), draw_arc(c, t)))
    glow = sharp.filter(ImageFilter.GaussianBlur(14 + 4 * breath))
    halo = sharp.filter(ImageFilter.GaussianBlur(34))
    out = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    for im, k in ((halo, 0.55 + 0.25 * breath), (glow, 0.9), (sharp, 1.0)):
        r, g, b, a = im.split()
        out = Image.alpha_composite(out, Image.merge("RGBA", (r, g, b, a.point(lambda v: min(255, int(v * k))))))
    return out


THEME = f"""[Plymouth Theme]
Name=Obsidian Bloom
Description=Obsidian Bloom boot splash: a glowing bloom with an arc sweeping beneath it
ModuleName=two-step

[two-step]
Font=Inter 12
TitleFont=Inter Light 28
ImageDir=/usr/share/plymouth/themes/obsidian-bloom
DialogHorizontalAlignment=.5
DialogVerticalAlignment=.70
TitleHorizontalAlignment=.5
TitleVerticalAlignment=.30
HorizontalAlignment=.5
VerticalAlignment=.5
WatermarkHorizontalAlignment=.5
WatermarkVerticalAlignment=.5
Transition=none
TransitionDuration=0.0
BackgroundStartColor=0x000000
BackgroundEndColor=0x000000
MessageBelowAnimation=true

[boot-up]
UseEndAnimation=false
UseFirmwareBackground=false

[shutdown]
UseEndAnimation=false
UseFirmwareBackground=false

[reboot]
UseEndAnimation=false
UseFirmwareBackground=false

[updates]
SuppressMessages=true
ProgressBarShowPercentComplete=true
UseProgressBar=true
Title=Installing updates...
SubTitle=Do not turn off your computer

[system-upgrade]
SuppressMessages=true
ProgressBarShowPercentComplete=true
UseProgressBar=true
Title=Upgrading system...
SubTitle=Do not turn off your computer

[firmware-upgrade]
SuppressMessages=true
ProgressBarShowPercentComplete=true
UseProgressBar=true
Title=Upgrading firmware...
SubTitle=Do not turn off your computer
"""


def entry_images():
    """Password prompt pieces (only seen with an encrypted disk): a dark pill and accent bullets."""
    w, h = 320, 40
    def pill(c):
        r = h / 2 - 1
        c.new_sub_path()
        c.arc(w - r - 1, h / 2, r, -math.pi / 2, math.pi / 2)
        c.arc(r + 1, h / 2, r, math.pi / 2, 3 * math.pi / 2)
        c.close_path()
        c.set_source_rgba(*hexrgb(TOK["night"]["raised"], 0.92)); c.fill_preserve()
        c.set_line_width(1.5); c.set_source_rgba(*hexrgb(ACCENT, 0.9)); c.stroke()
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h); pill(cairo.Context(surf)); surf.flush()
    entry = Image.frombuffer("RGBa", (w, h), bytes(surf.get_data()), "raw", "BGRa", 0, 1).convert("RGBA")
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, 12, 12); c = cairo.Context(surf)
    c.arc(6, 6, 4, 0, 2 * math.pi); c.set_source_rgba(*hexrgb(ACCENT2)); c.fill(); surf.flush()
    bullet = Image.frombuffer("RGBa", (12, 12), bytes(surf.get_data()), "raw", "BGRa", 0, 1).convert("RGBA")
    return entry, bullet


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("throbber-*.png"):
        old.unlink()
    for i in range(FRAMES):
        frame(i).save(OUT / f"throbber-{i + 1:04d}.png", optimize=True)
    entry, bullet = entry_images()
    entry.save(OUT / "entry.png", optimize=True)
    bullet.save(OUT / "bullet.png", optimize=True)
    (OUT / "obsidian-bloom.plymouth").write_text(THEME)
    print(f"wrote {FRAMES} frames + theme to {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
