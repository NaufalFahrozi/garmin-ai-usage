#!/usr/bin/env python3
"""Buat ikon notifikasi 85x85 (ukuran preview notifikasi fr165, simulator.json `notification.icon`).

Notifikasi dikirim dari background (memori 64 KB), jadi ikonnya bitmap jadi, bukan digambar saat jalan.
Komposisi mengikuti tampilan app: logo provider resmi di tengah cincin.
  - warn: cincin sesi 5 jam amber 82% di atas jalur abu (80-89%, saat ambang alert diset 80%).
  - crit: cincin sesi 5 jam merah 92% di atas jalur abu (90-99%: beda 92 vs 95% nggak terbaca sekilas).
  - full: cincin merah tertutup penuh (100%, habis total).
  - reset: cincin hijau dengan kepala panah (simbol "terisi lagi").
  - resetw: sama tapi kuning, untuk reset saat limit mingguan masih >= 90%.

  python watch/tools/make-notif-icons.py <logo_claude_hires.png> <logo_gemini_hires.png> [out_dir]

Logo hi-res: sumber resmi di watch/resources/drawables/LOGOS.md (claude.com/icon.png, ikon Gemini gstatic).
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

SIZE = 85           # preview notifikasi fr165; versi buka (56x56) diskalakan sistem
SS = 8              # supersampling
TRACK = (0x38, 0x38, 0x38, 255)
CRIT = (0xFF, 0x40, 0x40, 255)
OK = (0x33, 0xDD, 0x77, 255)
WARN = (0xFF, 0xAA, 0x00, 255)
RING_W = 10         # tebal cincin (px di 85x85), ~6,6 px saat diperkecil ke 56
LOGO = 40           # sisi logo (px) untuk warn/crit/full
LOGO_RESET = 36     # sedikit lebih kecil untuk reset/resetw supaya nggak mepet ujung dalam kepala panah


def ring(draw, box, width, color, start_deg, sweep_deg):
    """Arc searah jarum jam mulai jam 12, ujung membulat."""
    if sweep_deg <= 0:
        return
    if sweep_deg >= 360:
        draw.ellipse(box, outline=color, width=width)
        return
    a0 = -90 + start_deg
    a1 = a0 + sweep_deg
    draw.arc(box, a0, a1, fill=color, width=width)
    # Ujung bulat.
    cx = (box[0] + box[2]) / 2
    cy = (box[1] + box[3]) / 2
    r = (box[2] - box[0]) / 2 - width / 2
    for a in (a0, a1):
        x = cx + r * math.cos(math.radians(a))
        y = cy + r * math.sin(math.radians(a))
        draw.ellipse((x - width / 2, y - width / 2, x + width / 2, y + width / 2), fill=color)


def arrow_head(draw, cx, cy, r, ang_deg, width, color):
    """Kepala panah segitiga di ujung arc (arah searah jarum jam)."""
    a = math.radians(ang_deg)
    px, py = cx + r * math.cos(a), cy + r * math.sin(a)
    # arah tangen searah jarum jam (koordinat layar: y ke bawah)
    tx, ty = -math.sin(a), math.cos(a)
    nx, ny = math.cos(a), math.sin(a)
    L = width * 1.85
    Wd = width * 1.2
    tip = (px + tx * L * 0.9, py + ty * L * 0.9)
    b1 = (px + nx * Wd - tx * L * 0.25, py + ny * Wd - ty * L * 0.25)
    b2 = (px - nx * Wd - tx * L * 0.25, py - ny * Wd - ty * L * 0.25)
    draw.polygon([tip, b1, b2], fill=color)


def logo_layer(path):
    im = Image.open(path).convert('RGBA')
    im = im.crop(im.getbbox())
    side = max(im.size)
    sq = Image.new('RGBA', (side, side), (0, 0, 0, 0))
    sq.paste(im, ((side - im.size[0]) // 2, (side - im.size[1]) // 2))
    return sq


def make(logo, kind):
    S = SIZE * SS
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    w = RING_W * SS
    pad = 2 * SS  # 2 px margin supaya tepi nggak terpotong saat diskalakan
    box = (pad, pad, S - pad - 1, S - pad - 1)
    cx = cy = S / 2
    r = (box[2] - box[0]) / 2 - w / 2
    if kind in ('warn', 'crit', 'full'):
        d.ellipse(box, outline=TRACK, width=w)
        if kind == 'warn':
            ring(d, box, w, WARN, 0, 360 * 0.82)
        else:
            ring(d, box, w, CRIT, 0, 360 * 0.92 if kind == 'crit' else 360)
        logo_sz = LOGO
    else:
        color = OK if kind == 'reset' else WARN
        # Cincin hampir penuh dengan celah + kepala panah: simbol refresh yang tetap terbaca kecil.
        gap = 52
        ring(d, box, w, color, gap / 2, 360 - gap - 14)
        arrow_head(d, cx, cy, r, -90 + 360 - gap / 2 - 14, w, color)
        logo_sz = LOGO_RESET
    lg = logo.resize((logo_sz * SS, logo_sz * SS), Image.LANCZOS)
    img.alpha_composite(lg, ((S - logo_sz * SS) // 2, (S - logo_sz * SS) // 2))
    small = img.resize((SIZE, SIZE), Image.LANCZOS)
    # Diratakan ke latar hitam (latar notifikasi fr165): alpha parsial dari PNG RGBA jadi bergerigi
    # di simulator (terlihat dibulatkan ke transparan/tidak), sedangkan tepi yang sudah dicampur ke
    # hitam tetap halus.
    flat = Image.new('RGB', (SIZE, SIZE), (0, 0, 0))
    flat.paste(small, (0, 0), small)
    return flat


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    out = Path(sys.argv[3]) if len(sys.argv) > 3 else Path(__file__).resolve().parent.parent / 'resources' / 'drawables'
    out.mkdir(parents=True, exist_ok=True)
    for name, src in (('claude', sys.argv[1]), ('gemini', sys.argv[2])):
        logo = logo_layer(src)
        for kind in ('warn', 'crit', 'full', 'reset', 'resetw'):
            make(logo, kind).save(out / f'notif_{name}_{kind}.png')
    print('ok ->', out)


if __name__ == '__main__':
    main()
