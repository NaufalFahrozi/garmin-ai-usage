#!/usr/bin/env python3
"""
Render the README hero animation (docs/media/hero.webp): 60 FPS, 2x supersampled, transparent RGBA
animated WebP that redraws the Forerunner 165 screens synthetically (rings as signed-distance fields)
with sample numbers, in the v0.4.0 countdown style (percent left, 24-hour reset times).

  python docs/tools/render_hero.py                  # -> docs/media/hero.webp
  python docs/tools/render_hero.py --keys           # key screens next to docs/screenshots, to check fidelity
  python docs/tools/check_hero.py docs/media/hero.webp <sheet.png>   # frames on dark & light backgrounds

Needs the Connect IQ SDK device files (fr165 bezel) and fonts under %APPDATA%\\Garmin\\ConnectIQ.
Keep the strings in render_page_*/render_notif_screen in step with the latest simulator screenshots.
"""
import argparse
import math
import os
import subprocess
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO = Path(__file__).resolve().parents[2]
APPDATA = Path(os.environ["APPDATA"])
BEZEL_PATH = APPDATA / "Garmin" / "ConnectIQ" / "Devices" / "fr165" / "fr165.png"
FONT_DIR = APPDATA / "Garmin" / "ConnectIQ" / "Fonts"
DRAWABLES = REPO / "watch" / "resources" / "drawables"
SCRATCH = Path(os.environ.get("TEMP", ".")) / "t3-gauge-hero"  # comparison sheets only
SCRATCH.mkdir(parents=True, exist_ok=True)

# Colors from watch/source/Store.mc
C_OK = (0x33, 0xDD, 0x77)
C_WARN = (0xFF, 0xAA, 0x00)
C_CRIT = (0xFF, 0x40, 0x40)
C_TEXT = (0xFF, 0xFF, 0xFF)
C_TEXT2 = (0xAA, 0xAA, 0xAA)
C_LABEL = (0x88, 0x88, 0x88)
C_DIV = (0x55, 0x55, 0x55)
C_TRACK = (0x38, 0x38, 0x38)
C_EMPTY = (0xA0, 0x22, 0x22)  # jalur kuota habis (sisa 0%)


def left_of(p: float) -> int:
    """Persen sisa dari persen terpakai, dibulatkan seperti yang tampil."""
    return 100 - int(round(max(0.0, min(100.0, p))))


def track_color(p: float) -> tuple[int, int, int]:
    return C_EMPTY if p >= 99.5 else C_TRACK

SS = 2  # 2x supersampling
OLED = 390
OLED_SS = OLED * SS  # 780x780

FPS = 60
DURATION_S = 9.0
TOTAL_FRAMES = int(round(FPS * DURATION_S))  # 540
OUT_W, OUT_H = 380, 568


def ease_in_out_cubic(x: float) -> float:
    x = max(0.0, min(1.0, x))
    return 4 * x * x * x if x < 0.5 else 1 - pow(-2 * x + 2, 3) / 2


def ease_out_cubic(x: float) -> float:
    x = max(0.0, min(1.0, x))
    return 1 - pow(1 - x, 3)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def lerp_rgb(c1: tuple[int, int, int], c2: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    return (
        int(round(lerp(c1[0], c2[0], t))),
        int(round(lerp(c1[1], c2[1], t))),
        int(round(lerp(c1[2], c2[2], t))),
    )


def smooth_level_color(p: float) -> tuple[int, int, int]:
    if p < 68.5:
        return C_OK
    if p < 71.0:
        return lerp_rgb(C_OK, C_WARN, (p - 68.5) / 2.5)
    if p < 88.5:
        return C_WARN
    if p < 91.0:
        return lerp_rgb(C_WARN, C_CRIT, (p - 88.5) / 2.5)
    return C_CRIT


def session_color(p: float) -> tuple[int, int, int]:
    return smooth_level_color(p) if p >= 68.5 else C_TEXT


def week_color(p: float) -> tuple[int, int, int]:
    return smooth_level_color(p) if p >= 68.5 else C_TEXT2


def reset_color(p: float) -> tuple[int, int, int]:
    return smooth_level_color(p) if p >= 68.5 else C_TEXT2


def clean_bezel() -> tuple[Image.Image, tuple[int, int, int, int]]:
    """Load fr165.png, floodfill exterior white + decontaminate, and clean inner aperture rim."""
    raw = Image.open(BEZEL_PATH).convert("RGBA")
    arr = np.array(raw)
    h, w = arr.shape[:2]
    rgb = arr[:, :, :3].astype(np.float32)

    white_mask = ((rgb[:, :, 0] >= 244) & (rgb[:, :, 1] >= 244) & (rgb[:, :, 2] >= 244)).astype(np.uint8) * 255
    ff = np.zeros((h + 2, w + 2), np.uint8)
    for seed in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]:
        if white_mask[seed[1], seed[0]] == 255:
            cv2.floodFill(white_mask, ff, seed, 128, flags=4)
    ext = (white_mask == 128)

    alpha = arr[:, :, 3].astype(np.float32)
    alpha[ext] = 0.0

    # Decontaminate exterior 1-2px anti-aliased edge
    dil = cv2.dilate(ext.astype(np.uint8), np.ones((3, 3), np.uint8), iterations=1).astype(bool)
    band = dil & (~ext) & (alpha > 0)
    lum = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
    blend = band & (lum > 105)
    a_frac = np.clip((255.0 - lum) / (255.0 - 55.0), 0.05, 1.0)
    alpha[blend] = a_frac[blend] * 255.0
    for c in range(3):
        ch = rgb[:, :, c]
        decontam = np.clip((ch - (1.0 - a_frac) * 255.0) / np.maximum(a_frac, 0.12), 0.0, 255.0)
        rgb[:, :, c] = np.where(blend, decontam, ch)

    arr[:, :, :3] = rgb.astype(np.uint8)
    arr[:, :, 3] = alpha.astype(np.uint8)

    hole = (np.array(raw)[:, :, 3] == 0)
    hy, hx = np.where(hole)
    ax0, ay0, ax1, ay1 = int(hx.min()), int(hy.min()), int(hx.max()) + 1, int(hy.max()) + 1

    # Tightly crop bezel to non-transparent watch silhouette so hero displays full-bleed at width="300"
    nz_y, nz_x = np.where(arr[:, :, 3] > 8)
    bx0, by0, bx1, by1 = int(nz_x.min()), int(nz_y.min()), int(nz_x.max()) + 1, int(nz_y.max()) + 1
    cropped = Image.fromarray(arr[by0:by1, bx0:bx1], mode="RGBA")
    aperture = (ax0 - bx0, ay0 - by0, ax1 - bx0, ay1 - by0)
    return cropped, aperture


class Assets:
    def __init__(self, font_scale: float = 0.94):
        bold_ttf = str(FONT_DIR / "RobotoCondensed-Bold.ttf")
        reg_ttf = str(FONT_DIR / "RobotoCondensed-Regular.ttf")
        roboto_reg = str(FONT_DIR / "Roboto-Regular.ttf")

        def sz(px: int) -> int:
            return max(10, int(round(px * font_scale * SS)))

        self.f_big = ImageFont.truetype(bold_ttf, sz(38))
        self.f_val = ImageFont.truetype(bold_ttf, sz(32))
        self.f_title = ImageFont.truetype(bold_ttf, sz(28))
        self.f_num = ImageFont.truetype(reg_ttf, sz(25))
        self.f_lbl = ImageFont.truetype(reg_ttf, sz(23))
        self.f_foot = ImageFont.truetype(reg_ttf, sz(20))
        # Real FR165 notification title uses Garmin FONT_SMALL (Roboto Regular, wider than Condensed)
        self.f_notif_title = ImageFont.truetype(roboto_reg, int(round(37 * SS)))

        def load_logo(name: str) -> Image.Image:
            im = Image.open(DRAWABLES / name).convert("RGBA")
            return im.resize((im.width * SS, im.height * SS), Image.Resampling.LANCZOS)

        self.logo_claude_big = load_logo("logo_claude_48.png")
        self.logo_gemini_big = load_logo("logo_gemini_48.png")
        self.logo_claude_sm = load_logo("logo_claude.png")
        self.logo_gemini_sm = load_logo("logo_gemini.png")

        notif_im = Image.open(DRAWABLES / "notif_claude_crit.png").convert("RGBA")
        self.notif_icon = notif_im.resize((85 * SS, 85 * SS), Image.Resampling.LANCZOS)

        self.oled_mask_ss = Image.new("L", (OLED_SS, OLED_SS), 0)
        ImageDraw.Draw(self.oled_mask_ss).ellipse((0, 0, OLED_SS - 1, OLED_SS - 1), fill=255)


def draw_ring_sdf(buf: np.ndarray, cx: int, cy: int, r: int, w: int, p: float, color: tuple[int, int, int]):
    """
    Analytical signed-distance-field annular sector + rounded caps directly into float/uint8 RGB buffer
    (OLED_SS x OLED_SS x 4). Zero polyline seam artifacts, silky sub-pixel anti-aliasing.
    """
    cxs, cys, rs, ws = float(cx * SS), float(cy * SS), float(r * SS), float(w * SS)
    half_w = ws / 2.0
    pad = int(math.ceil(rs + half_w + 4))
    x0 = max(0, int(cxs) - pad)
    x1 = min(OLED_SS, int(cxs) + pad + 1)
    y0 = max(0, int(cys) - pad)
    y1 = min(OLED_SS, int(cys) + pad + 1)

    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    dx = xx - cxs
    dy = yy - cys
    dist = np.hypot(dx, dy)

    # Track annulus coverage (1.2px AA filter width at 2x SS)
    d_track = np.abs(dist - rs) - half_w
    cov_track = np.clip(0.5 - d_track / 1.2, 0.0, 1.0)

    roi = buf[y0:y1, x0:x1, :3].astype(np.float32)
    tr = np.array(track_color(p), dtype=np.float32)
    roi = roi * (1.0 - cov_track[..., None]) + tr * cov_track[..., None]

    left = 0.0 if p >= 99.5 else 100.0 - p
    if left > 0.0:
        if left >= 99.95:
            cov_arc = cov_track
        else:
            sweep_deg = (left * 360.0) / 100.0
            sweep_rad = math.radians(sweep_deg)
            # Clockwise angle from 12 o'clock (dx=0, dy<0) in [0, 360)
            ang = (np.degrees(np.arctan2(dx, -dy)) + 360.0) % 360.0
            in_sec = ang <= sweep_deg
            d_sec = np.where(in_sec, d_track, 1e6)

            # Rounded end caps at 0 deg and sweep_rad (cap radius = (w-1)/2 in 1x -> (ws-2)/2 at 2x)
            cap_r = (ws - 1.5) / 2.0
            d_cap0 = np.hypot(dx, dy + rs) - cap_r
            e1x = rs * math.sin(sweep_rad)
            e1y = -rs * math.cos(sweep_rad)
            d_cap1 = np.hypot(dx - e1x, dy - e1y) - cap_r

            d_arc = np.minimum(d_sec, np.minimum(d_cap0, d_cap1))
            cov_arc = np.clip(0.5 - d_arc / 1.2, 0.0, 1.0)

        col = np.array(color, dtype=np.float32)
        roi = roi * (1.0 - cov_arc[..., None]) + col * cov_arc[..., None]

    buf[y0:y1, x0:x1, :3] = np.clip(np.rint(roi), 0, 255).astype(np.uint8)


def draw_reset_icon_ss(d: ImageDraw.ImageDraw, cx: int, cy: int, color: tuple[int, int, int]):
    cx_s, cy_s = cx * SS, cy * SS
    r = 7 * SS
    steps = 32
    pts = []
    for i in range(steps + 1):
        ang = math.radians(-60 + 300 * (i / steps))
        pts.append((cx_s + r * math.cos(ang), cy_s + r * math.sin(ang)))
    d.line(pts, fill=color + (255,), width=int(round(1.8 * SS)), joint="curve")
    d.polygon([
        ((cx + 1) * SS, (cy - 10) * SS),
        ((cx + 7) * SS, (cy - 7) * SS),
        ((cx + 1) * SS, (cy - 3) * SS),
    ], fill=color + (255,))


def draw_clock_icon_ss(d: ImageDraw.ImageDraw, cx: int, cy: int, color: tuple[int, int, int]):
    cx_s, cy_s = cx * SS, cy * SS
    r = 6 * SS
    w = int(round(1.8 * SS))
    d.ellipse((cx_s - r, cy_s - r, cx_s + r, cy_s + r), outline=color + (255,), width=w)
    d.line((cx_s, cy_s, cx_s, cy_s - 4 * SS), fill=color + (255,), width=w)
    d.line((cx_s, cy_s, cx_s + 3 * SS, cy_s), fill=color + (255,), width=w)


def text_width(d: ImageDraw.ImageDraw, txt: str, font: ImageFont.FreeTypeFont) -> float:
    b = d.textbbox((0, 0), txt, font=font)
    return float(b[2] - b[0])


def draw_labelled_row(d: ImageDraw.ImageDraw, cx: int, cy: int, label: str, lf: ImageFont.FreeTypeFont,
                      val: str, vf: ImageFont.FreeTypeFont, val_color: tuple[int, int, int], suffix: str = ""):
    gap = 5 * SS
    wl = text_width(d, label, lf)
    wv = text_width(d, val, vf)
    ws = gap + text_width(d, suffix, lf) if suffix else 0
    x0 = cx * SS - (wl + gap + wv + ws) / 2.0
    asc_v, _ = vf.getmetrics()
    base_y = cy * SS + asc_v * 0.42
    d.text((x0, base_y), label, font=lf, fill=C_TEXT2 + (255,), anchor="ls")
    d.text((x0 + wl + gap, base_y), val, font=vf, fill=val_color + (255,), anchor="ls")
    if suffix:
        d.text((x0 + wl + gap + wv + gap, base_y), suffix, font=lf, fill=C_TEXT2 + (255,), anchor="ls")


def fmt_dur(sec: float) -> str:
    sec_i = max(60, int(round(sec)))
    if sec_i < 3600:
        return f"{sec_i // 60}m"
    h = sec_i // 3600
    m = (sec_i % 3600) // 60
    return f"{h}h{m}m" if (m > 0 and h < 10) else f"{h}h"


def render_page1(assets: Assets, c5: float, c7: float, c_sec: float, g5: float, g7: float, g_sec: float) -> Image.Image:
    buf = np.zeros((OLED_SS, OLED_SS, 4), dtype=np.uint8)
    buf[:, :, 3] = 255

    # Analytical SDF rings for both gauges
    draw_ring_sdf(buf, 105, 150, 72, 16, c5, smooth_level_color(c5))
    draw_ring_sdf(buf, 105, 150, 50, 13, c7, smooth_level_color(c7))
    draw_ring_sdf(buf, 285, 150, 72, 16, g5, smooth_level_color(g5))
    draw_ring_sdf(buf, 285, 150, 50, 13, g7, smooth_level_color(g7))

    im = Image.fromarray(buf, mode="RGBA")
    d = ImageDraw.Draw(im)

    def col_text(x: int, p5: float, p7: float, sec5: float, d7: int, logo: Image.Image):
        im.alpha_composite(logo, (x * SS - logo.width // 2, 150 * SS - logo.height // 2))
        draw_labelled_row(d, x, 258, "5h", assets.f_lbl, f"{left_of(p5)}%", assets.f_big, session_color(p5), "left")

        rs = fmt_dur(sec5)
        tw = text_width(d, rs, assets.f_num)
        left = x * SS - (16 * SS + 5 * SS + tw) / 2.0
        rc = reset_color(p5)
        draw_reset_icon_ss(d, int(round(left / SS)) + 7, 291, rc)
        d.text((left + 21 * SS, 291 * SS), rs, font=assets.f_num, fill=rc + (255,), anchor="lm")

        wt = f"{left_of(p7)}%"
        if p7 >= 70.0:
            wt += f" · {d7}d"
        draw_labelled_row(d, x, 319, "7d", assets.f_lbl, wt, assets.f_num, week_color(p7))

    col_text(105, c5, c7, c_sec, 2, assets.logo_claude_big)
    col_text(285, g5, g7, g_sec, 3, assets.logo_gemini_big)
    return im


def draw_detail_block(d: ImageDraw.ImageDraw, assets: Assets, y: int, label: str, p: float, reset_line: str):
    x1, x2 = 70 * SS, 320 * SS
    ys = y * SS
    d.text((x1, ys), label, font=assets.f_num, fill=C_TEXT2 + (255,), anchor="lm")
    asc_v, _ = assets.f_val.getmetrics()
    base = ys + asc_v * 0.42
    d.text((x2, base), "left", font=assets.f_lbl, fill=C_TEXT2 + (255,), anchor="rs")
    vx = x2 - text_width(d, "left", assets.f_lbl) - 5 * SS
    d.text((vx, base), f"{left_of(p)}%", font=assets.f_val, fill=session_color(p) + (255,), anchor="rs")

    by = (y + 27) * SS
    bh = 10 * SS
    d.rounded_rectangle((x1, by - bh // 2, x2, by + bh // 2), radius=5 * SS, fill=track_color(p) + (255,))
    if left_of(p) > 0:
        fw = max(bh, int(round((x2 - x1) * left_of(p) / 100.0)))
        d.rounded_rectangle((x1, by - bh // 2, x1 + fw, by + bh // 2), radius=5 * SS, fill=smooth_level_color(p) + (255,))

    d.text((195 * SS, (y + 54) * SS), reset_line, font=assets.f_lbl, fill=reset_color(p) + (255,), anchor="mm")


def draw_checked_now(d: ImageDraw.ImageDraw, assets: Assets):
    t = "Checked now"
    tw = text_width(d, t, assets.f_foot)
    left = 195 * SS - (14 * SS + 6 * SS + tw) / 2.0
    draw_clock_icon_ss(d, int(round(left / SS)) + 7, 349, C_LABEL)
    d.text((left + 20 * SS, 349 * SS), t, font=assets.f_foot, fill=C_LABEL + (255,), anchor="lm")


def render_page_claude(assets: Assets) -> Image.Image:
    im = Image.new("RGBA", (OLED_SS, OLED_SS), (0, 0, 0, 255))
    d = ImageDraw.Draw(im)
    name = "Claude"
    tw = text_width(d, name, assets.f_title)
    lw = assets.logo_claude_sm.width
    left = 195 * SS - (lw + 8 * SS + tw) / 2.0
    im.alpha_composite(assets.logo_claude_sm, (int(round(left)), 46 * SS - assets.logo_claude_sm.height // 2))
    d.text((left + lw + 8 * SS, 46 * SS), name, font=assets.f_title, fill=C_TEXT + (255,), anchor="lm")

    draw_detail_block(d, assets, 92, "5-hour", 93, "Resets 18:41 · in 1h19m")
    draw_detail_block(d, assets, 184, "Weekly", 78, "Resets Fri 22:21 · in 2d4h")
    d.text((195 * SS, 276 * SS), "1 reset credit", font=assets.f_num, fill=C_TEXT + (255,), anchor="mm")
    d.text((195 * SS, 303 * SS), "refills 5h & 7d · until Dec 21", font=assets.f_lbl, fill=C_TEXT2 + (255,), anchor="mm")
    draw_checked_now(d, assets)
    return im


def render_page_gemini(assets: Assets) -> Image.Image:
    im = Image.new("RGBA", (OLED_SS, OLED_SS), (0, 0, 0, 255))
    d = ImageDraw.Draw(im)
    name = "Gemini"
    tw = text_width(d, name, assets.f_title)
    lw = assets.logo_gemini_sm.width
    left = 195 * SS - (lw + 8 * SS + tw) / 2.0
    im.alpha_composite(assets.logo_gemini_sm, (int(round(left)), 46 * SS - assets.logo_gemini_sm.height // 2))
    d.text((left + lw + 8 * SS, 46 * SS), name, font=assets.f_title, fill=C_TEXT + (255,), anchor="lm")

    draw_detail_block(d, assets, 92, "5-hour", 35, "Resets 20:21 · in 2h59m")
    draw_detail_block(d, assets, 184, "Weekly", 72, "Resets Sun 17:21 · in 3d23h")
    d.text((195 * SS, 276 * SS), "Claude & GPT in Antigravity", font=assets.f_lbl, fill=C_TEXT2 + (255,), anchor="mm")
    d.text((195 * SS, 303 * SS), "5h 60%  ·  7d 88%", font=assets.f_num, fill=C_TEXT + (255,), anchor="mm")
    draw_checked_now(d, assets)
    return im


def render_notif_screen(assets: Assets) -> Image.Image:
    im = Image.new("RGBA", (OLED_SS, OLED_SS), (0, 0, 0, 255))
    d = ImageDraw.Draw(im)
    im.alpha_composite(assets.notif_icon, ((195 - 42) * SS, (138 - 42) * SS))
    d.text((195 * SS, 214 * SS), "Claude 5h · 7% left", font=assets.f_notif_title, fill=C_TEXT + (255,), anchor="mm")
    d.text((195 * SS, 258 * SS), "Resets 18:41", font=assets.f_notif_title, fill=C_TEXT + (255,), anchor="mm")
    return im


def draw_page_dots(screen: Image.Image, active_idx: int, opacity: float = 1.0):
    if opacity <= 0.01:
        return
    overlay = Image.new("RGBA", screen.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    x0 = (195 - 2 * 7) * SS
    a = int(round(255 * max(0.0, min(1.0, opacity))))
    for i in range(3):
        c = C_TEXT if i == active_idx else C_DIV
        cx = x0 + i * 14 * SS
        cy = 375 * SS
        r = 3 * SS
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=c + (a,))
    screen.alpha_composite(overlay)


def slide_vertical(top_img: Image.Image, bot_img: Image.Image, progress: float) -> Image.Image:
    dy = int(round(OLED_SS * ease_out_cubic(progress)))
    out = Image.new("RGBA", (OLED_SS, OLED_SS), (0, 0, 0, 255))
    out.paste(top_img, (0, -dy))
    out.paste(bot_img, (0, OLED_SS - dy))
    return out


def composite_watch(screen: Image.Image, bezel: Image.Image, aperture: tuple[int, int, int, int], oled_mask_1x: Image.Image, out_size: tuple[int, int]) -> Image.Image:
    ax0, ay0, ax1, ay1 = aperture
    scr_1x = screen.resize((ax1 - ax0, ay1 - ay0), Image.Resampling.LANCZOS)
    comp = Image.new("RGBA", bezel.size, (0, 0, 0, 0))
    # Paint solid black slightly oversized (+2px) behind the bezel inner aperture rim so zero light hairline appears
    ImageDraw.Draw(comp).ellipse((ax0 - 2, ay0 - 2, ax1 + 1, ay1 + 1), fill=(0, 0, 0, 255))
    comp.paste(scr_1x, (ax0, ay0), oled_mask_1x)
    comp = Image.alpha_composite(comp, bezel)
    return comp.resize(out_size, Image.Resampling.LANCZOS)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--font-scale", type=float, default=0.88)
    parser.add_argument("--preview-only", action="store_true")
    parser.add_argument("--keys", action="store_true", help="compare key screens with docs/screenshots")
    parser.add_argument("--out", type=Path, default=REPO / "docs" / "media" / "hero.webp")
    args = parser.parse_args()

    bezel, aperture = clean_bezel()
    out_w = 380
    out_h = (int(round(out_w * bezel.height / bezel.width)) // 2) * 2
    out_size = (out_w, out_h)
    ax0, ay0, ax1, ay1 = aperture
    assets = Assets(font_scale=args.font_scale)
    oled_mask_1x = assets.oled_mask_ss.resize((ax1 - ax0, ay1 - ay0), Image.Resampling.LANCZOS)

    page2_raw = render_page_claude(assets)
    page2 = page2_raw.copy()
    draw_page_dots(page2, 1)
    page3_raw = render_page_gemini(assets)
    page3 = page3_raw.copy()
    draw_page_dots(page3, 2)
    notif = render_notif_screen(assets)

    if args.keys:
        def p1(*a):
            s_ = render_page1(assets, *a)
            draw_page_dots(s_, 0)
            return s_
        keys = [
            ("app.png", p1(42.0, 63.0, 2 * 3600 + 14 * 60, 12.0, 5.0, 4 * 3600 + 29 * 60)),
            ("app-kritis.png", p1(93.0, 78.0, 3600 + 19 * 60, 35.0, 72.0, 2 * 3600 + 59 * 60)),
            ("app-claude.png", page2),
            ("app-gemini.png", page3),
            ("notifikasi.png", notif),
        ]
        cw, ch = out_w, out_h
        cmp = Image.new("RGBA", (len(keys) * (cw + 16) - 16, 2 * ch + 60), (13, 17, 23, 255))
        d = ImageDraw.Draw(cmp)
        lf = ImageFont.truetype(str(FONT_DIR / "Roboto-Regular.ttf"), 20)
        for i, (name, scr) in enumerate(keys):
            x = i * (cw + 16)
            real = Image.open(REPO / "docs" / "screenshots" / name).convert("RGBA").resize(out_size, Image.Resampling.LANCZOS)
            fin = composite_watch(scr, bezel, aperture, oled_mask_1x, out_size)
            cmp.alpha_composite(real, (x, 30))
            cmp.alpha_composite(fin, (x, ch + 60))
            d.text((x + 10, 4), "simulator: " + name, fill=(230, 237, 243, 255), font=lf)
            d.text((x + 10, ch + 34), "hero render", fill=(230, 237, 243, 255), font=lf)
        outp = SCRATCH / "hero-keys-vs-simulator.png"
        cmp.convert("RGB").save(outp)
        print("Saved", outp, out_size)
        return

    if args.preview_only:
        scr = render_page1(assets, 42.0, 63.0, 2 * 3600 + 14 * 60, 12.0, 5.0, 4 * 3600 + 29 * 60)
        draw_page_dots(scr, 0)
        final = composite_watch(scr, bezel, aperture, oled_mask_1x, out_size)
        # Save side-by-side comparison with real docs/screenshots/app.png in scratch
        real_app = Image.open(REPO / "docs" / "screenshots" / "app.png").convert("RGBA").resize(out_size, Image.Resampling.LANCZOS)
        cmp = Image.new("RGBA", (out_w * 2 + 24, out_h + 36), (13, 17, 23, 255))
        cmp.paste(real_app, (0, 36), real_app)
        cmp.paste(final, (out_w + 24, 36), final)
        d = ImageDraw.Draw(cmp)
        d.text((140, 12), "Real simulator app.png", fill=(230, 237, 243, 255))
        d.text((out_w + 140, 12), f"Hero render (scale={args.font_scale}, {out_w}x{out_h})", fill=(230, 237, 243, 255))
        out_cmp = SCRATCH / "hero_calib.png"
        cmp.save(out_cmp)
        print("Saved calibration check ->", out_cmp)
        return

    bezel_down_tick = bezel.copy()
    td = ImageDraw.Draw(bezel_down_tick)
    td.rounded_rectangle((max(0, ax0 - 56), ay0 + 296, max(4, ax0 - 40), ay0 + 358), radius=6, fill=(255, 255, 255, 42))

    out_webp = args.out
    cmd = [
        "ffmpeg", "-y",
        "-f", "rawvideo",
        "-pix_fmt", "rgba",
        "-s", f"{out_w}x{out_h}",
        "-r", str(FPS),
        "-i", "-",
        "-c:v", "libwebp_anim",
        "-pix_fmt", "yuva420p",
        "-lossless", "0",
        "-q:v", "82",
        "-compression_level", "5",
        "-loop", "0",
        str(out_webp),
    ]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)

    N_C5, N_C7, N_CS = 42.0, 63.0, 2 * 3600 + 14 * 60
    N_G5, N_G7, N_GS = 12.0, 5.0, 4 * 3600 + 29 * 60
    K_C5, K_C7, K_CS = 93.0, 78.0, 1 * 3600 + 19 * 60
    K_G5, K_G7, K_GS = 35.0, 72.0, 2 * 3600 + 59 * 60

    crit_p1_raw = render_page1(assets, K_C5, K_C7, K_CS, K_G5, K_G7, K_GS)
    crit_p1 = crit_p1_raw.copy()
    draw_page_dots(crit_p1, 0)
    norm_p1_raw = render_page1(assets, N_C5, N_C7, N_CS, N_G5, N_G7, N_GS)
    norm_p1 = norm_p1_raw.copy()
    draw_page_dots(norm_p1, 0)

    try:
        for f in range(TOTAL_FRAMES):
            t = f / FPS
            use_bezel = bezel

            if t < 1.00:
                screen = norm_p1
            elif t < 3.30:
                u = ease_in_out_cubic((t - 1.00) / 2.30)
                screen = render_page1(
                    assets,
                    lerp(N_C5, K_C5, u), lerp(N_C7, K_C7, u), lerp(N_CS, K_CS, u),
                    lerp(N_G5, K_G5, u), lerp(N_G7, K_G7, u), lerp(N_GS, K_GS, u),
                )
                draw_page_dots(screen, 0)
            elif t < 4.00:
                screen = crit_p1
            elif t < 5.55:
                dt = t - 4.00
                if dt < 0.11:
                    use_bezel = bezel_down_tick
                if dt < 0.30:
                    p = dt / 0.30
                    screen = slide_vertical(crit_p1_raw, page2_raw, p)
                    draw_page_dots(screen, 1 if p >= 0.5 else 0)
                else:
                    screen = page2
            elif t < 7.05:
                dt = t - 5.55
                if dt < 0.11:
                    use_bezel = bezel_down_tick
                if dt < 0.30:
                    p = dt / 0.30
                    screen = slide_vertical(page2_raw, page3_raw, p)
                    draw_page_dots(screen, 2 if p >= 0.5 else 1)
                else:
                    screen = page3
            elif t < 8.28:
                dt = t - 7.05
                if dt < 0.28:
                    p = dt / 0.28
                    screen = slide_vertical(page3_raw, notif, p)
                    draw_page_dots(screen, 2, opacity=max(0.0, 1.0 - p * 2.0))
                else:
                    screen = notif
            else:
                # 8.28 -> 9.00: notif slides cleanly UP into Page 1 returning to exact normal state
                dt = t - 8.28
                u_back = ease_in_out_cubic(dt / 0.72)
                p1_ret = render_page1(
                    assets,
                    lerp(K_C5, N_C5, u_back), lerp(K_C7, N_C7, u_back), lerp(K_CS, N_CS, u_back),
                    lerp(K_G5, N_G5, u_back), lerp(K_G7, N_G7, u_back), lerp(K_GS, N_GS, u_back),
                )
                if dt < 0.28:
                    p = dt / 0.28
                    screen = slide_vertical(notif, p1_ret, p)
                    draw_page_dots(screen, 0, opacity=min(1.0, max(0.0, (p - 0.4) / 0.6)))
                else:
                    draw_page_dots(p1_ret, 0)
                    screen = p1_ret

            final = composite_watch(screen, use_bezel, aperture, oled_mask_1x, out_size)
            proc.stdin.write(final.tobytes())

        proc.stdin.close()
        _, err = proc.communicate(timeout=180)
        if proc.returncode != 0:
            raise RuntimeError(f"ffmpeg failed:\n{err.decode(errors='replace')}")
    finally:
        if proc.poll() is None:
            proc.kill()

    sz_mb = out_webp.stat().st_size / (1024 * 1024)
    print(f"Rendered {TOTAL_FRAMES} frames @ {FPS} FPS -> {out_webp} ({sz_mb:.2f} MB)")


if __name__ == "__main__":
    main()
