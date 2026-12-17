"""Buat aset watch face T3 Gauge (Cermin di face/, Hairline di hairline/): bitmap font (subset) + logo monokrom.

    python face/tools/make-assets.py [--target face|hairline|all] [--jbm <folder berisi JetBrainsMono-*.ttf>]
                                     [--rc <RobotoCondensed[wght].ttf>] [--logos <folder berisi claude.png, gemini.png>]

Angka: JetBrains Mono (nol polos). Teks kecil (hari/tanggal, BPM/PWR/LOW/AGO): Roboto Condensed Medium
(wght 500) dari font variabel Google Fonts, karena fr165 cuma punya vektor RobotoCondensedBold/Regular.
Tanpa --jbm / --rc, rilis resmi JetBrains Mono v2.304 dan Roboto Condensed[wght] (keduanya SIL OFL 1.1)
diunduh ke folder sementara. Hasil: <proyek>/resources/fonts/*.fnt + *_0.png, OFL.txt (JetBrains Mono),
OFL-RobotoCondensed.txt (Cermin), <proyek>/resources/drawables/logo_*_{mono,dim}.png, dan launcher icon
Hairline. Logo monokrom Cermin dibuat dari logo resmi 48 px di watch/resources/drawables (lihat LOGOS.md);
logo Hairline 14 px langsung dari logo resmi resolusi tinggi (URL di LOGOS.md, diunduh kalau --logos nggak
diberikan) dengan filter area, supaya tepinya halus. Default --target all. Butuh Pillow + fontTools.
"""
import math
import io
import subprocess
import sys
import tempfile
import urllib.request
import zipfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
FONTS = ROOT / "face" / "resources" / "fonts"
DRAW = ROOT / "face" / "resources" / "drawables"
MAKE_FONT = ROOT / "watch" / "tools" / "make-font.py"
JBM_ZIP = "https://github.com/JetBrains/JetBrainsMono/releases/download/v2.304/JetBrainsMono-2.304.zip"
RC_BASE = "https://github.com/google/fonts/raw/main/ofl/robotocondensed/"
RC_TTF = "RobotoCondensed%5Bwght%5D.ttf"

# (nama resource, bobot, ukuran px, glyph) -- ukuran & glyph dari docs/desain-watchface.md ("Cermin").
SPECS = [
    ("quota", "Medium", 24, "0123456789-"),   # angka sisa di subdial
    ("quota3", "Medium", 21, "0123456789"),   # angka 3 digit (100)
    ("tilde", "Regular", 13, "~"),            # tanda perkiraan
    ("hr", "Medium", 22, "0123456789-"),      # angka HR
    ("batt", "Medium", 20, "0123456789"),     # angka baterai
    ("aod", "Regular", 18, "0123456789-~"),   # always-on: kuota & baterai
    ("aodhr", "Regular", 20, "0123456789-"),  # always-on: HR
]

# Roboto Condensed Medium: (nama resource, ukuran px, glyph). Huruf cuma yang dipakai FaceText.
DAY_LETTERS = sorted(set("SUNMONTUEWEDTHUFRISAT"))
LBL_LETTERS = sorted(set("BPMPWRLOWAGOMHD"))
RC_SPECS = [
    ("date", 15, "".join(DAY_LETTERS) + "0123456789 "),  # "THU 17"
    ("label", 12, "".join(LBL_LETTERS) + "0123456789 "),  # BPM, PWR, LOW, "45M AGO"
]
RC_WGHT = 500

# Hairline (docs/desain-watchface.md, bagian Hairline): semua teks JetBrains Mono, nol polos.
HL = ROOT / "hairline" / "resources"
HL_DATE_LETTERS = sorted(set("SUNMONTUEWEDTHUFRISAT" "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC" "MHD"))
HL_SPECS = [
    ("clock", "Light", 100, "0123456789"),     # jam besar (mode aktif)
    ("clockaod", "Thin", 88, "0123456789"),    # jam always-on: goresan tipis + sedikit lebih kecil -> piksel menyala rendah
    ("date", "Regular", 15, "".join(HL_DATE_LETTERS) + "0123456789 "),  # "THU 17 DEC", umur "45M"
    ("num", "Regular", 18, "0123456789-~"),    # angka kuota, "~" perkiraan, "--" tanpa data
    ("vital", "Regular", 16, "0123456789-"),   # HR + baterai
    ("label", "Medium", 11, "BPMWRLO"),        # BPM, PWR, LOW
]


def jbm_dir(arg: str | None) -> Path:
    if arg:
        return Path(arg)
    tmp = Path(tempfile.mkdtemp(prefix="jbm-"))
    print(f"unduh JetBrains Mono v2.304 -> {tmp}")
    data = urllib.request.urlopen(JBM_ZIP, timeout=60).read()
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        for n in z.namelist():
            if n.endswith((".ttf", "OFL.txt")) and ("/ttf/" in n or n.endswith("OFL.txt")):
                target = tmp / Path(n).name
                target.write_bytes(z.read(n))
    return tmp


def rc_files(arg: str | None) -> tuple[Path, Path | None]:
    """(TTF variabel Roboto Condensed, OFL.txt atau None)."""
    if arg:
        ofl = Path(arg).with_name("OFL.txt")
        return Path(arg), (ofl if ofl.exists() else None)
    tmp = Path(tempfile.mkdtemp(prefix="rc-"))
    print(f"unduh Roboto Condensed[wght] -> {tmp}")
    ttf, ofl = tmp / "RobotoCondensed-wght.ttf", tmp / "OFL.txt"
    ttf.write_bytes(urllib.request.urlopen(RC_BASE + RC_TTF, timeout=60).read())
    ofl.write_bytes(urllib.request.urlopen(RC_BASE + "OFL.txt", timeout=60).read())
    return ttf, ofl


# Logo resmi resolusi tinggi (sama dengan watch/resources/drawables/LOGOS.md).
LOGO_URLS = {
    "claude": "https://claude.com/icon.png",
    "gemini": "https://www.gstatic.com/lamda/images/gemini_sparkle_4g_512_lt_f94943af3be039176192d.png",
}


def official_logo(prov: str, folder: str | None) -> Image.Image:
    """Logo resmi resolusi tinggi (192/512 px), margin transparan dipotong lalu dijadikan persegi."""
    if folder:
        im = Image.open(Path(folder) / f"{prov}.png")
    else:
        print(f"unduh logo resmi {prov} -> memori")
        # Tanpa User-Agent browser, claude.com menolak urllib (403).
        req = urllib.request.Request(LOGO_URLS[prov], headers={"User-Agent": "Mozilla/5.0"})
        im = Image.open(io.BytesIO(urllib.request.urlopen(req, timeout=60).read()))
    im = im.convert("RGBA")
    im = im.crop(im.getbbox())
    side = max(im.size)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(im, ((side - im.size[0]) // 2, (side - im.size[1]) // 2))
    return sq


def mono_logo(src: Path | Image.Image, dst: Path, size: int, level: float, resample=Image.LANCZOS) -> None:
    """Logo resmi -> abu-abu dengan kecerahan `level` (0..1) di atas hitam; alpha dipertahankan.
    resample=Image.BOX (rata-rata area) untuk sumber resolusi tinggi: tanpa ringing Lanczos di 14 px."""
    im = (src if isinstance(src, Image.Image) else Image.open(src)).convert("RGBA").resize((size, size), resample)
    r, g, b, a = im.split()
    gray = Image.merge("RGB", (r, g, b)).convert("L").point(lambda v: round(max(v, 170) * level))
    out = Image.merge("RGBA", (gray, gray, gray, a))
    out.save(dst)
    print(f"{dst.relative_to(ROOT)}: {size}x{size} monokrom {level:.0%}")


def hairline_icon(dst: Path, size: int = 54) -> None:
    """Launcher icon Hairline: dua busur tipis (kiri hijau, kanan abu) dengan bead berlubang + titik dua jam
    di tengah. Digambar 8x lalu diperkecil."""
    from PIL import ImageDraw
    k = 8
    n = size * k
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([0, 0, n - 1, n - 1], fill=(0, 0, 0, 255))
    c = n / 2
    r = n * 0.38
    w = int(n * 0.07)
    box = [c - r, c - r, c + r, c + r]
    # Sudut PIL: 0 = jam 3, searah jarum jam. Desain: kiri 202..338 (0..100%), kanan 158..22.
    arcs = ((202, 1, 0.62, (0x2E, 0xA0, 0x66, 255)), (158, -1, 0.85, (0x9A, 0x9E, 0xA4, 255)))
    for base, sgn, v, col in arcs:
        a0, a1 = sorted((base - 90, base + sgn * 136 - 90))
        d.arc(box, a0, a1, fill=(0x30, 0x30, 0x30, 255), width=w)
        f0, f1 = sorted((base - 90, base + sgn * 136 * v - 90))
        d.arc(box, f0, f1, fill=col, width=w)
        a = math.radians(base + sgn * 136 * v)
        bx, by = c + (r - w / 2) * math.sin(a), c - (r - w / 2) * math.cos(a)
        br = w * 1.0
        d.ellipse([bx - br, by - br, bx + br, by + br], fill=col)
        d.ellipse([bx - br * 0.5, by - br * 0.5, bx + br * 0.5, by + br * 0.5], fill=(0, 0, 0, 255))
    for dy in (-0.075, 0.075):
        rr = n * 0.04
        d.ellipse([c - rr, c + n * dy - rr, c + rr, c + n * dy + rr], fill=(0xF2, 0xF2, 0xEE, 255))
    im.resize((size, size), Image.LANCZOS).save(dst)
    print(f"{dst.relative_to(ROOT)}: launcher icon {size}x{size}")


def make_face(src: Path, rc_arg: str | None) -> None:
    for name, weight, size, glyphs in SPECS:
        ttf = src / f"JetBrainsMono-{weight}.ttf"
        subprocess.run([sys.executable, str(MAKE_FONT), str(ttf), str(size), str(FONTS / name), glyphs, "--plain-zero"], check=True)
    ofl = src / "OFL.txt"
    if ofl.exists():
        (FONTS / "OFL.txt").write_bytes(ofl.read_bytes())
    rc, rc_ofl = rc_files(rc_arg)
    for name, size, glyphs in RC_SPECS:
        subprocess.run([sys.executable, str(MAKE_FONT), str(rc), str(size), str(FONTS / name), glyphs, "--wght", str(RC_WGHT)], check=True)
    if rc_ofl:
        (FONTS / "OFL-RobotoCondensed.txt").write_bytes(rc_ofl.read_bytes())
    DRAW.mkdir(parents=True, exist_ok=True)
    # Bintang Gemini lebih tipis (cakupan piksel ~10% lebih sedikit), jadi dibuat ~20% lebih terang
    # supaya terlihat setara dengan logo Claude.
    for prov, boost in (("claude", 1.0), ("gemini", 1.2)):
        src_logo = ROOT / "watch" / "resources" / "drawables" / f"logo_{prov}_48.png"
        mono_logo(src_logo, DRAW / f"logo_{prov}_mono.png", 18, 0.8 * boost)  # normal
        mono_logo(src_logo, DRAW / f"logo_{prov}_dim.png", 18, 0.35 * boost)  # basi / tertimpa jarum


def make_hairline(src: Path, logos: str | None) -> None:
    fonts = HL / "fonts"
    draw = HL / "drawables"
    fonts.mkdir(parents=True, exist_ok=True)
    draw.mkdir(parents=True, exist_ok=True)
    for name, weight, size, glyphs in HL_SPECS:
        ttf = src / f"JetBrainsMono-{weight}.ttf"
        subprocess.run([sys.executable, str(MAKE_FONT), str(ttf), str(size), str(fonts / name), glyphs, "--plain-zero"], check=True)
    ofl = src / "OFL.txt"
    if ofl.exists():
        (fonts / "OFL.txt").write_bytes(ofl.read_bytes())
    # Logo 14 px = tinggi digit angka kuota 18 px (13 px); dari logo resmi resolusi tinggi dengan filter area
    # (sumber 48 px + Lanczos bergerigi di 16 px). Gemini lebih terang karena bintangnya lebih tipis, sama dengan Cermin.
    for prov, boost in (("claude", 1.0), ("gemini", 1.2)):
        src_logo = official_logo(prov, logos)
        mono_logo(src_logo, draw / f"logo_{prov}_mono.png", 14, 0.78 * boost, Image.BOX)  # normal
        mono_logo(src_logo, draw / f"logo_{prov}_dim.png", 14, 0.34 * boost, Image.BOX)   # basi / tanpa data
    hairline_icon(draw / "launcher_icon.png")


def main() -> None:
    arg = sys.argv[sys.argv.index("--jbm") + 1] if "--jbm" in sys.argv else None
    rc_arg = sys.argv[sys.argv.index("--rc") + 1] if "--rc" in sys.argv else None
    logos = sys.argv[sys.argv.index("--logos") + 1] if "--logos" in sys.argv else None
    target = sys.argv[sys.argv.index("--target") + 1] if "--target" in sys.argv else "all"
    if target not in ("face", "hairline", "all"):
        sys.exit("--target harus face, hairline, atau all")
    src = jbm_dir(arg)
    if target in ("face", "all"):
        FONTS.mkdir(parents=True, exist_ok=True)
        make_face(src, rc_arg)
    if target in ("hairline", "all"):
        make_hairline(src, logos)


if __name__ == "__main__":
    main()
