"""Buat aset watch face T3 Gauge: bitmap font JetBrains Mono (nol polos, subset) + logo monokrom.

    python face/tools/make-assets.py [--jbm <folder berisi JetBrainsMono-*.ttf>]

Tanpa --jbm, rilis resmi JetBrains Mono v2.304 (OFL) diunduh ke folder sementara. Hasil:
face/resources/fonts/*.fnt + *_0.png, face/resources/fonts/OFL.txt, face/resources/drawables/logo_*_mono.png.
Logo monokrom dibuat dari logo resmi di watch/resources/drawables (lihat LOGOS.md). Butuh Pillow + fontTools.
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
    src = jbm_dir(arg)
    FONTS.mkdir(parents=True, exist_ok=True)
    for name, weight, size, glyphs in SPECS:
        ttf = src / f"JetBrainsMono-{weight}.ttf"
        subprocess.run([sys.executable, str(MAKE_FONT), str(ttf), str(size), str(FONTS / name), glyphs, "--plain-zero"], check=True)
    ofl = src / "OFL.txt"
    if ofl.exists():
        (FONTS / "OFL.txt").write_bytes(ofl.read_bytes())
    DRAW.mkdir(parents=True, exist_ok=True)
    for prov in ("claude", "gemini"):
        src_logo = ROOT / "watch" / "resources" / "drawables" / f"logo_{prov}_48.png"
        mono_logo(src_logo, DRAW / f"logo_{prov}_mono.png", 18, 0.8)  # normal
        mono_logo(src_logo, DRAW / f"logo_{prov}_dim.png", 18, 0.35)  # basi / tertimpa jarum


if __name__ == "__main__":
    main()
