"""Buat bitmap font BMFont (format teks .fnt + atlas .png) dari file TTF, cuma subset glyph tertentu.

Resource compiler Connect IQ membaca font BMFont (SDK docs Core Topics > Resources > Fonts).
Dipakai untuk angka di app: subset digit + "%" + huruf satuan waktu, supaya kecil di memori.

    python watch/tools/make-font.py <font.ttf> <ukuran_px> <out_prefix> [glyph]

Contoh (font ini diuji di ronde 3 lalu nggak dipakai, lihat docs/desain.md):
    python watch/tools/make-font.py BarlowCondensed-Medium.ttf 26 watch/resources/fonts/num
Butuh Pillow.
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


def main() -> None:
    ttf, size, out = sys.argv[1], int(sys.argv[2]), Path(sys.argv[3])
    glyphs = sys.argv[4] if len(sys.argv) > 4 else "0123456789%-hmd "
    font = ImageFont.truetype(ttf, size)
    ascent, descent = font.getmetrics()
    pad = 1

    # Ukur tiap glyph relatif ke titik kiri-baseline.
    boxes = {}
    for ch in glyphs:
        x0, y0, x1, y1 = font.getbbox(ch, anchor="ls") if ch != " " else (0, 0, 0, 0)
        boxes[ch] = (x0, y0, x1, y1)

    # Susun satu baris atlas.
    width = sum(max(1, b[2] - b[0]) + pad * 2 for b in boxes.values())
    height = ascent + descent + pad * 2
    # Coverage glyph ditulis di RGB DAN alpha (abu-abu di atas hitam transparan): converter Connect IQ
    # membaca kecerahan, jadi RGB putih penuh dengan alpha saja membuat glyph jadi tebal/kasar.
    atlas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    draw = ImageDraw.Draw(atlas)

    lines = []
    x = 0
    for ch in glyphs:
        x0, y0, x1, y1 = boxes[ch]
        w, h = max(0, x1 - x0), max(0, y1 - y0)
        gx, gy = x + pad, pad
        if w and h:
            draw.text((gx - x0, gy - y0), ch, font=font, anchor="ls", fill=(255, 255, 255, 255))
        lines.append(
            f"char id={ord(ch)} x={gx} y={gy} width={w} height={h} "
            f"xoffset={x0} yoffset={ascent + y0} xadvance={round(font.getlength(ch))} page=0 chnl=15"
        )
        x += max(1, w) + pad * 2

    r, g, b, a = atlas.split()
    atlas = Image.merge("RGBA", (a, a, a, a))
    out.parent.mkdir(parents=True, exist_ok=True)
    png = out.with_name(out.name + "_0.png")
    atlas.save(png)
    name = font.getname()
    fnt = [
        f'info face="{name[0]} {name[1]}" size={size} bold=0 italic=0 charset="" unicode=1 '
        f"stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=1,1 outline=0",
        f"common lineHeight={ascent + descent} base={ascent} scaleW={width} scaleH={height} "
        f"pages=1 packed=0 alphaChnl=0 redChnl=4 greenChnl=4 blueChnl=4",
        f'page id=0 file="{png.name}"',
        f"chars count={len(glyphs)}",
        *lines,
    ]
    out.with_suffix(".fnt").write_text("\n".join(fnt) + "\n", encoding="utf-8")
    print(f"{out.with_suffix('.fnt')} + {png.name}: {len(glyphs)} glyph, atlas {width}x{height}")


if __name__ == "__main__":
    main()
