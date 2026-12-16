"""Decode an animated WebP and lay key frames on dark (#0d1117) and light backgrounds.

  python docs/tools/check_hero.py docs/media/hero.webp <sheet.png>
"""
import sys, numpy as np
from PIL import Image, ImageDraw, ImageFont
src, out = sys.argv[1], sys.argv[2]
im = Image.open(src)
frames, t = [], 0
border_max = 0
for i in range(im.n_frames):
    im.seek(i)
    f = im.convert("RGBA")
    d = im.info.get("duration", 0)
    frames.append((t, f))
    t += d
    a = np.array(f)[:, :, 3]
    border_max = max(border_max, int(a[0].max()), int(a[-1].max()),
                     int(a[:40, :40].max()), int(a[:40, -40:].max()), int(a[-40:, :40].max()), int(a[-40:, -40:].max()))
print("frames", im.n_frames, "size", im.size, "duration_ms", t, "loop", im.info.get("loop"), "max alpha in corners", border_max)
picks = [(500, "0.5s normal"), (2200, "2.2s draining"), (3700, "3.7s near limit"), (4150, "4.15s slide"),
         (5000, "5.0s Claude"), (6500, "6.5s Gemini"), (7800, "7.8s alert"), (8700, "8.7s refill")]
w, h = im.size
s = 0.62
tw, th = int(w * s), int(h * s)
pad, top = 10, 26
sheet = Image.new("RGBA", (len(picks) * (tw + pad) + pad, 2 * (th + top) + pad), (128, 128, 128, 255))
dr = ImageDraw.Draw(sheet)
font = ImageFont.truetype(r"C:\Windows\Fonts\segoeui.ttf", 16)
for row, bg in enumerate([(0x0D, 0x11, 0x17, 255), (255, 255, 255, 255)]):
    y0 = row * (th + top)
    dr.rectangle((0, y0, sheet.width, y0 + th + top - 1), fill=bg)
    for k, (ms, label) in enumerate(picks):
        f = [fr for tt, fr in frames if tt <= ms][-1].resize((tw, th), Image.Resampling.LANCZOS)
        x = pad + k * (tw + pad)
        sheet.alpha_composite(f, (x, y0 + top))
        dr.text((x + 4, y0 + 3), label, font=font, fill=(200, 205, 210, 255) if row == 0 else (60, 60, 60, 255))
sheet.convert("RGB").save(out)
print("saved", out)
