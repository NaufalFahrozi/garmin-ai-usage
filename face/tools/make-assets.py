"""Buat aset watch face T3 Gauge: bitmap font (subset) + logo monokrom.

    python face/tools/make-assets.py [--jbm <folder berisi JetBrainsMono-*.ttf>] [--rc <RobotoCondensed[wght].ttf>]

Angka: JetBrains Mono (nol polos). Teks kecil (hari/tanggal, BPM/PWR/LOW/AGO): Roboto Condensed Medium
(wght 500) dari font variabel Google Fonts, karena fr165 cuma punya vektor RobotoCondensedBold/Regular.
Tanpa --jbm / --rc, rilis resmi JetBrains Mono v2.304 dan Roboto Condensed[wght] (keduanya SIL OFL 1.1)
diunduh ke folder sementara. Hasil: face/resources/fonts/*.fnt + *_0.png, OFL.txt (JetBrains Mono),
OFL-RobotoCondensed.txt, face/resources/drawables/logo_*_{mono,dim}.png. Logo monokrom dibuat dari logo
resmi di watch/resources/drawables (lihat LOGOS.md). Butuh Pillow + fontTools.
"""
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


def mono_logo(src: Path, dst: Path, size: int, level: float) -> None:
    """Logo resmi -> abu-abu dengan kecerahan `level` (0..1) di atas hitam; alpha dipertahankan."""
    im = Image.open(src).convert("RGBA").resize((size, size), Image.LANCZOS)
    r, g, b, a = im.split()
    gray = Image.merge("RGB", (r, g, b)).convert("L").point(lambda v: round(max(v, 170) * level))
    out = Image.merge("RGBA", (gray, gray, gray, a))
    out.save(dst)
    print(f"{dst.relative_to(ROOT)}: {size}x{size} monokrom {level:.0%}")


def main() -> None:
    arg = sys.argv[sys.argv.index("--jbm") + 1] if "--jbm" in sys.argv else None
    rc_arg = sys.argv[sys.argv.index("--rc") + 1] if "--rc" in sys.argv else None
    src = jbm_dir(arg)
    FONTS.mkdir(parents=True, exist_ok=True)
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


if __name__ == "__main__":
    main()
