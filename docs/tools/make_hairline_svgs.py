#!/usr/bin/env python3
"""Generate the theme-aware README Hairline watch face schematics docs/media/hairline-anatomy-{dark,light}.svg.

  python docs/tools/make_hairline_svgs.py
"""
import base64
import math
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
CLAUDE_CRIT_B64 = base64.b64encode(
    (REPO / "hairline" / "resources" / "drawables" / "logo_claude_crit.png").read_bytes()
).decode("ascii")
GEMINI_MONO_B64 = base64.b64encode(
    (REPO / "hairline" / "resources" / "drawables" / "logo_gemini_mono.png").read_bytes()
).decode("ascii")

# Canvas & watch bezel geometry (viewBox 0 0 980 390 — matches face-anatomy SVGs 1:1)
W, H = 980, 390
CX, CY = 490.0, 166.0
R_BEZEL = 144.0
R_OLED = 134.0
SCALE = R_OLED / 195.0
C_DIAL = 195.0

# Hairline palette (from hairline/source/HairView.mc)
RH = "#F2F2EE"
LV_OK = "#2EA066"
LV_WARN = "#E5A23D"
LV_CRIT = "#E5484D"

# Sample state: Left slot 88% 5h + weekly <= 10% (crimson icon), Right slot 58% 5h healthy
LEFT_5H, RIGHT_5H = 88, 58

THEMES = {
    "dark": {
        "bezel_outer": "#21262D",
        "bezel_mid": "#161B22",
        "bezel_stroke": "#30363D",
        "title": "#E6EDF3",
        "sub": "#8B949E",
        "leader": "#6E7681",
        "dot": "#8B949E",
        "pill_bg": "#161B22",
        "pill_stroke": "#30363D",
        "pill_txt": "#C9D1D9",
        "pill_hl": "#E6EDF3",
    },
    "light": {
        "bezel_outer": "#E5E7EB",
        "bezel_mid": "#D8DEE4",
        "bezel_stroke": "#D0D7DE",
        "title": "#1F2328",
        "sub": "#57606A",
        "leader": "#8C959F",
        "dot": "#57606A",
        "pill_bg": "#F6F8FA",
        "pill_stroke": "#D0D7DE",
        "pill_txt": "#57606A",
        "pill_hl": "#1F2328",
    },
}


def pt(cx: float, cy: float, r: float, deg: float) -> tuple[float, float]:
    """Design angle: 0 = 12 o'clock, clockwise."""
    rad = math.radians(deg)
    return cx + r * math.sin(rad), cy - r * math.cos(rad)


def to_svg(wx: float, wy: float) -> tuple[float, float]:
    return CX + (wx - C_DIAL) * SCALE, CY + (wy - C_DIAL) * SCALE


def arc_deg(side: int, pct: float) -> float:
    """Hair.mc bezel angles: left 202..338 (0..100%), right 158..22 (0..100%)."""
    p = max(0.0, min(100.0, pct))
    return (202.0 + 1.36 * p) if side == 0 else (158.0 - 1.36 * p)


def bezel_arc_path(side: int, p0: float, p1: float) -> str:
    r = 177.0 * SCALE
    a0, a1 = arc_deg(side, p0), arc_deg(side, p1)
    x0, y0 = pt(CX, CY, r, a0)
    x1, y1 = pt(CX, CY, r, a1)
    sweep = 1 if side == 0 else 0
    large = 1 if abs(a1 - a0) > 180.0 else 0
    return f"M{x0:.2f},{y0:.2f} A{r:.2f},{r:.2f} 0 {large} {sweep} {x1:.2f},{y1:.2f}"


def callout(ax: float, ay: float, ex: float, ey: float, tx: float,
            title: str, sub: str, align: str, accent: str | None, t: dict) -> str:
    dot_fill = accent or t["dot"]
    return f"""    <g>
      <polyline class="leader" points="{ax:.1f},{ay:.1f} {ex:.1f},{ey:.1f} {tx:.1f},{ey:.1f}" />
      <circle cx="{ax:.1f}" cy="{ay:.1f}" r="2.7" fill="{dot_fill}" />
      <text class="sans c-title" x="{tx + (-8 if align == 'end' else 8):.1f}" y="{ey - 3:.1f}" text-anchor="{align}">{title}</text>
      <text class="sans c-sub" x="{tx + (-8 if align == 'end' else 8):.1f}" y="{ey + 12:.1f}" text-anchor="{align}">{sub}</text>
    </g>"""


def build_svg(mode: str) -> str:
    t = THEMES[mode]
    r_arc = 177.0 * SCALE

    # Ticks at 0/50/100% inside both arcs (r=164..170)
    ticks = []
    for side in (0, 1):
        for p in (0, 50, 100):
            a = arc_deg(side, p)
            x0, y0 = pt(CX, CY, 164.0 * SCALE, a)
            x1, y1 = pt(CX, CY, 170.0 * SCALE, a)
            ticks.append(f'<line x1="{x0:.2f}" y1="{y0:.2f}" x2="{x1:.2f}" y2="{y1:.2f}" stroke="#4A4A4A" stroke-width="1.05" />')

    # Hollow beads at the active arc tips
    beads = []
    for side, v, col in ((0, LEFT_5H, LV_OK), (1, RIGHT_5H, LV_OK)):
        bx, by = pt(CX, CY, r_arc, arc_deg(side, v))
        beads.append(
            f'<circle cx="{bx:.2f}" cy="{by:.2f}" r="{4.5 * SCALE:.2f}" fill="{col}" />'
            f'<circle cx="{bx:.2f}" cy="{by:.2f}" r="{2.9 * SCALE:.2f}" fill="#000000" />'
        )

    # Stacked Label-Top quota columns (sx = 195 +- 64; logo y=236..250, num baseline y=270)
    lx, _ = to_svg(131, 270)
    rx, _ = to_svg(259, 270)
    _, logo_y = to_svg(195, 236)
    _, num_y = to_svg(195, 270)
    _, date_y = to_svg(195, 104)
    _, clk_y = to_svg(195, 209)
    _, vit_y = to_svg(195, 308)
    logo_sz = 14.0 * SCALE

    # Callout anchor points (kept 8-12 px clear of glyphs so dots never overlap text/icons)
    a_date_x, a_date_y = to_svg(138, 100)
    a_arc_x, a_arc_y = pt(CX, CY, r_arc, arc_deg(0, 72))
    a_crit_x, a_crit_y = to_svg(112, 243)
    a_clk_x, a_clk_y = to_svg(322, 176)
    a_slot_x, a_slot_y = to_svg(278, 255)
    a_vit_x, a_vit_y = to_svg(264, 304)

    callouts = "\n".join([
        callout(a_date_x, a_date_y, 344, 60, 290,
                "Day, date &amp; stale age", "Amber 46M suffix when any slot &gt; 30m", "end", None, t),
        callout(a_arc_x, a_arc_y, 336, 152, 290,
                "Thin bezel quota arcs", "100% → 0% left · hollow bead at tip", "end", LV_OK, t),
        callout(a_crit_x, a_crit_y, 342, 252, 290,
                "Clean weekly-critical alert", "Icon or 4-char tag turns red at 7d ≤ 10%", "end", LV_CRIT, t),
        callout(a_clk_x, a_clk_y, 642, 76, 690,
                "Fixed-cell 24h clock", "JetBrains Mono Light · centered colon", "start", None, t),
        callout(a_slot_x, a_slot_y, 646, 174, 690,
                "Unified Label-Top slots", "Logo or 4-char nickname · 27 px clean air", "start", None, t),
        callout(a_vit_x, a_vit_y, 642, 266, 690,
                "Live HR &amp; watch battery", "Native Garmin complications · 0 extra fetches", "start", "#D97757", t),
    ])

    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" role="img" aria-label="Anatomy of the T3 Gauge Hairline watch face on Garmin Forerunner 165: fixed-cell 24-hour clock, thin bezel quota arcs with hollow beads, unified Label-Top provider slots, color-coded weekly alert, and live heart rate and battery">
  <style>
    .sans {{ font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif; }}
    .mono {{ font-family: "JetBrains Mono", "Segoe UI", ui-monospace, SFMono-Regular, Menlo, sans-serif; font-feature-settings: "zero" 0; }}
    .clk {{ font-family: "Segoe UI Light", "Helvetica Neue", Arial, sans-serif; font-weight: 300; }}
    .c-title {{ fill: {t['title']}; font-size: 12.2px; font-weight: 600; }}
    .c-sub {{ fill: {t['sub']}; font-size: 10.4px; }}
    .leader {{ fill: none; stroke: {t['leader']}; stroke-width: 1.1; stroke-linecap: round; stroke-linejoin: round; }}
    .pill {{ fill: {t['pill_bg']}; stroke: {t['pill_stroke']}; stroke-width: 1; }}
    .pill-txt {{ fill: {t['pill_txt']}; font-size: 10.2px; }}
    .pill-hl {{ fill: {t['pill_hl']}; font-weight: 600; }}
    .colon {{ animation: colonPulse 2.4s ease-in-out infinite; }}
    @media (prefers-reduced-motion: reduce) {{
      .colon {{ animation: none; }}
    }}
    @keyframes colonPulse {{
      0%, 100% {{ opacity: 0.75; }}
      50% {{ opacity: 1; }}
    }}
  </style>

  <!-- Watch bezel + OLED screen -->
  <circle cx="{CX:.1f}" cy="{CY:.1f}" r="{R_BEZEL:.1f}" fill="{t['bezel_outer']}" stroke="{t['bezel_stroke']}" stroke-width="1.2" />
  <circle cx="{CX:.1f}" cy="{CY:.1f}" r="{R_BEZEL - 4.5:.1f}" fill="{t['bezel_mid']}" />
  <circle cx="{CX:.1f}" cy="{CY:.1f}" r="{R_OLED:.1f}" fill="#000000" />

  <!-- Bezel tracks (0..100%) + ticks + active arcs + hollow beads -->
  <path d="{bezel_arc_path(0, 0, 100)}" fill="none" stroke="#2A2A2A" stroke-width="2.1" stroke-linecap="butt" />
  <path d="{bezel_arc_path(1, 0, 100)}" fill="none" stroke="#2A2A2A" stroke-width="2.1" stroke-linecap="butt" />
  {''.join(ticks)}
  <path d="{bezel_arc_path(0, 0, LEFT_5H)}" fill="none" stroke="{LV_OK}" stroke-width="2.2" stroke-linecap="butt" />
  <path d="{bezel_arc_path(1, 0, RIGHT_5H)}" fill="none" stroke="{LV_OK}" stroke-width="2.2" stroke-linecap="butt" />
  {''.join(beads)}

  <!-- Date line -->
  <text class="mono" x="{CX:.1f}" y="{date_y:.1f}" text-anchor="middle" font-size="10.2" letter-spacing="2.1">
    <tspan fill="#9CA0A6">SAT </tspan><tspan fill="#DCDCD8">19</tspan><tspan fill="#9CA0A6"> DEC</tspan>
  </text>

  <!-- Fixed-cell 24h digital clock (plain zero, no diagonal slash) -->
  <text class="clk" x="{CX - 55:.1f}" y="{clk_y:.1f}" text-anchor="middle" fill="{RH}" font-size="70">1</text>
  <text class="clk" x="{CX - 22:.1f}" y="{clk_y:.1f}" text-anchor="middle" fill="{RH}" font-size="70">0</text>
  <g class="colon">
    <circle cx="{CX:.1f}" cy="{clk_y - 31:.1f}" r="2.2" fill="#6A6A6A" />
    <circle cx="{CX:.1f}" cy="{clk_y - 14:.1f}" r="2.2" fill="#6A6A6A" />
  </g>
  <text class="clk" x="{CX + 22:.1f}" y="{clk_y:.1f}" text-anchor="middle" fill="{RH}" font-size="70">0</text>
  <text class="clk" x="{CX + 55:.1f}" y="{clk_y:.1f}" text-anchor="middle" fill="{RH}" font-size="70">9</text>

  <!-- Unified Label-Top quota columns (left shows crimson weekly-critical icon!) -->
  <image href="data:image/png;base64,{CLAUDE_CRIT_B64}" x="{lx - logo_sz / 2:.2f}" y="{logo_y:.2f}" width="{logo_sz:.2f}" height="{logo_sz:.2f}" />
  <text class="mono" x="{lx:.1f}" y="{num_y:.1f}" text-anchor="middle" fill="#DCDCD8" font-size="12.6">88</text>
  <image href="data:image/png;base64,{GEMINI_MONO_B64}" x="{rx - logo_sz / 2:.2f}" y="{logo_y:.2f}" width="{logo_sz:.2f}" height="{logo_sz:.2f}" />
  <text class="mono" x="{rx:.1f}" y="{num_y:.1f}" text-anchor="middle" fill="#DCDCD8" font-size="12.6">58</text>

  <!-- Live HR + Watch Battery -->
  <text class="mono" x="{CX:.1f}" y="{vit_y:.1f}" text-anchor="middle" font-size="11.0">
    <tspan fill="#B4B8BE">62</tspan><tspan fill="#80848A" font-size="7.6" letter-spacing="1.0"> BPM</tspan>
    <tspan fill="#000000">&#160;&#160;</tspan>
    <tspan fill="#B4B8BE">78</tspan><tspan fill="#80848A" font-size="7.6" letter-spacing="1.0"> PWR</tspan>
  </text>

  <!-- Callouts -->
{callouts}

  <!-- Bottom summary pill -->
  <rect class="pill" x="18" y="344" width="944" height="32" rx="8" />
  <text class="mono pill-txt" x="490" y="364" text-anchor="middle">
    <tspan class="pill-hl">v0.7.0</tspan>&#160;&#160;·&#160;&#160;Label-Top stacked&#160;&#160;·&#160;&#160;same-family <tspan class="pill-hl">4-char tags</tspan>&#160;&#160;·&#160;&#160;weekly ≤ 10% <tspan fill="{LV_CRIT}" font-weight="600">red icon/tag</tspan>&#160;&#160;·&#160;&#160;AOD <tspan class="pill-hl">~4% lit</tspan> · 3×3 shift
  </text>
</svg>
"""


def main() -> None:
    for mode in ("dark", "light"):
        out = REPO / "docs" / "media" / f"hairline-anatomy-{mode}.svg"
        out.write_text(build_svg(mode), encoding="utf-8", newline="\n")
        print("Wrote", out)


if __name__ == "__main__":
    main()
