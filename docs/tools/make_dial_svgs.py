#!/usr/bin/env python3
"""Generate the theme-aware README dial schematics docs/media/dial-anatomy-{dark,light}.svg.

  python docs/tools/make_dial_svgs.py
"""
import base64
import math
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
LOGO_B64 = base64.b64encode((REPO / "watch" / "resources" / "drawables" / "logo_claude_48.png").read_bytes()).decode("ascii")

# Arc math: cx=490, cy=126
CX, CY = 490, 126
R_OUT, W_OUT = 62, 14
R_IN, W_IN = 43, 11

C_OUT = 2 * math.pi * R_OUT
D_OUT = C_OUT * 0.07  # arc = what is left
C_IN = 2 * math.pi * R_IN
D_IN = C_IN * 0.22

THEMES = {
    "dark": {
        "bezel_outer": "#21262D",
        "bezel_stroke": "#30363D",
        "title": "#E6EDF3",
        "sub": "#8B949E",
        "leader": "#6E7681",
        "dot": "#8B949E",
        "pill_bg": "#161B22",
        "pill_stroke": "#30363D",
        "pill_txt": "#C9D1D9",
        "stale_ico": "#8B949E",
    },
    "light": {
        "bezel_outer": "#E5E7EB",
        "bezel_stroke": "#D0D7DE",
        "title": "#1F2328",
        "sub": "#57606A",
        "leader": "#8C959F",
        "dot": "#57606A",
        "pill_bg": "#F6F8FA",
        "pill_stroke": "#D0D7DE",
        "pill_txt": "#1F2328",
        "stale_ico": "#57606A",
    },
}


def build_svg(mode: str) -> str:
    t = THEMES[mode]
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 980 342" width="980" height="342" role="img" aria-label="Anatomy of the Forerunner 165 gauge dial: rings and numbers show the quota left">
  <style>
    .sans {{ font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif; }}
    .mono {{ font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; }}
    .lbl-title {{ fill: {t['title']}; font-size: 13px; font-weight: 600; }}
    .lbl-sub {{ fill: {t['sub']}; font-size: 11.5px; }}
    .leader {{ fill: none; stroke: {t['leader']}; stroke-width: 1; }}
    .anchor {{ fill: {t['dot']}; }}
    .anchor-dial {{ fill: #E6EDF3; stroke: #000000; stroke-width: 1.5; }}
    .watch-lbl {{ fill: #AAAAAA; font-size: 12px; font-weight: 400; }}
    .watch-5h {{ fill: #FF4040; font-size: 21px; font-weight: 700; }}
    .watch-rst {{ fill: #FF4040; font-size: 13.5px; font-weight: 400; }}
    .watch-7d {{ fill: #FFAA00; font-size: 13.5px; font-weight: 400; }}
    .legend-box {{ fill: {t['pill_bg']}; stroke: {t['pill_stroke']}; stroke-width: 1; }}
    .legend-txt {{ fill: {t['pill_txt']}; font-size: 11px; }}
    .legend-muted {{ fill: {t['sub']}; font-size: 11px; }}
  </style>

  <!-- Watch bezel & circular OLED face -->
  <circle cx="490" cy="146" r="134" fill="{t['bezel_outer']}" stroke="{t['bezel_stroke']}" stroke-width="1.5" />
  <circle cx="490" cy="146" r="124" fill="#000000" stroke="#1F242A" stroke-width="1" />

  <!-- Outer ring (5h session, 7% left, red) -->
  <circle cx="{CX}" cy="{CY}" r="{R_OUT}" fill="none" stroke="#383838" stroke-width="{W_OUT}" />
  <circle cx="{CX}" cy="{CY}" r="{R_OUT}" fill="none" stroke="#FF4040" stroke-width="{W_OUT}"
          stroke-linecap="round"
          stroke-dasharray="{D_OUT:.2f} {C_OUT:.2f}"
          transform="rotate(-90 {CX} {CY})" />

  <!-- Inner ring (7d weekly, 22% left, amber) -->
  <circle cx="{CX}" cy="{CY}" r="{R_IN}" fill="none" stroke="#383838" stroke-width="{W_IN}" />
  <circle cx="{CX}" cy="{CY}" r="{R_IN}" fill="none" stroke="#FFAA00" stroke-width="{W_IN}"
          stroke-linecap="round"
          stroke-dasharray="{D_IN:.2f} {C_IN:.2f}"
          transform="rotate(-90 {CX} {CY})" />

  <!-- Official Claude logo centered inside inner ring -->
  <image href="data:image/png;base64,{LOGO_B64}" x="{CX - 19}" y="{CY - 19}" width="38" height="38" />

  <!-- Three compact readout rows matching Page 1 -->
  <text class="sans" x="{CX}" y="210" text-anchor="middle">
    <tspan class="watch-lbl">5h </tspan><tspan class="watch-5h">7%</tspan><tspan class="watch-lbl"> left</tspan>
  </text>
  <g transform="translate(460, 219)">
    <path d="M5,0 a5,5 0 1,1 -4.3,2.5" fill="none" stroke="#FF4040" stroke-width="1.6" stroke-linecap="round" />
    <polygon points="5,-3 9,0 5,3" fill="#FF4040" />
  </g>
  <text class="sans watch-rst" x="500" y="229" text-anchor="middle">1h19m</text>
  <text class="sans" x="{CX}" y="247" text-anchor="middle">
    <tspan class="watch-lbl">7d </tspan><tspan class="watch-7d">22% · 2d</tspan>
  </text>

  <!-- Left callouts (elbows stay outside bezel x=344, strictly non-crossing) -->
  <!-- 1. Countdown -> remaining arc of the outer ring at (503, 65) -->
  <text class="sans lbl-title" x="276" y="48" text-anchor="end">Counts down like a battery</text>
  <text class="sans lbl-sub" x="276" y="65" text-anchor="end">Arc = what’s left · even 1% stays as a dot</text>
  <polyline class="leader" points="286,52 368,52 446,82" />
  <circle class="anchor" cx="286" cy="52" r="2.5" />
  <circle class="anchor-dial" cx="446" cy="82" r="3.5" />

  <!-- 2. Outer ring -> 9 o'clock outer ring (428, 126) -->
  <text class="sans lbl-title" x="276" y="122" text-anchor="end">Outer ring</text>
  <text class="sans lbl-sub" x="276" y="139" text-anchor="end">5-hour session, % left</text>
  <polyline class="leader" points="286,126 426,126" />
  <circle class="anchor" cx="286" cy="126" r="2.5" />
  <circle class="anchor-dial" cx="426" cy="126" r="3.5" />

  <!-- 3. Inner ring -> 7:30 o'clock inner ring (459, 157) -->
  <text class="sans lbl-title" x="276" y="196" text-anchor="end">Inner ring</text>
  <text class="sans lbl-sub" x="276" y="213" text-anchor="end">7-day weekly limit, % left</text>
  <polyline class="leader" points="286,200 344,200 459,157" />
  <circle class="anchor" cx="286" cy="200" r="2.5" />
  <circle class="anchor-dial" cx="459" cy="157" r="3.5" />

  <!-- Right callouts (elbows stay outside bezel x=636, strictly non-crossing) -->
  <!-- 1. Color thresholds -> red 7% arc (503, 65) -->
  <text class="sans lbl-title" x="704" y="48" text-anchor="start">Color thresholds</text>
  <text class="sans lbl-sub" x="704" y="65" text-anchor="start">Green &gt; 30% left · Amber 11–30% · Red ≤ 10%</text>
  <polyline class="leader" points="694,52 612,52 503,65" />
  <circle class="anchor" cx="694" cy="52" r="2.5" />
  <circle class="anchor-dial" cx="503" cy="65" r="3.5" />

  <!-- 2. 5h readout & reset -> beside the 5h 7% left row (533, 203) -->
  <text class="sans lbl-title" x="704" y="122" text-anchor="start">5h readout &amp; reset timer</text>
  <text class="sans lbl-sub" x="704" y="139" text-anchor="start">Session % left · permanent reset countdown</text>
  <polyline class="leader" points="694,126 636,126 533,203" />
  <circle class="anchor" cx="694" cy="126" r="2.5" />
  <circle class="anchor-dial" cx="533" cy="203" r="3.5" />

  <!-- 3. Compact weekly reset -> beside 7d 22% · 2d row (544, 243) -->
  <text class="sans lbl-title" x="704" y="196" text-anchor="start">Compact weekly reset</text>
  <text class="sans lbl-sub" x="704" y="213" text-anchor="start">7d reset joins at ≤ 30% left (22% · 2d)</text>
  <polyline class="leader" points="694,200 636,200 544,243" />
  <circle class="anchor" cx="694" cy="200" r="2.5" />
  <circle class="anchor-dial" cx="544" cy="243" r="3.5" />

  <!-- Bottom legend strip: colors by quota left, spent, stale -->
  <rect class="legend-box" x="60" y="294" width="860" height="36" rx="8" />
  <circle cx="97" cy="312" r="5" fill="#33DD77" />
  <text class="sans legend-txt" x="109" y="316">&gt; 30% left</text>

  <circle cx="220" cy="312" r="5" fill="#FFAA00" />
  <text class="sans legend-txt" x="232" y="316">11–30% left</text>

  <circle cx="351" cy="312" r="5" fill="#FF4040" />
  <text class="sans legend-txt" x="363" y="316">≤ 10% left</text>

  <circle cx="478" cy="312" r="5" fill="#000000" stroke="#A02222" stroke-width="2.6" />
  <text class="sans legend-txt" x="491" y="316">0% left (dim red track)</text>

  <g transform="translate(688, 312)">
    <circle cx="0" cy="0" r="5" fill="none" stroke="{t['stale_ico']}" stroke-width="1.4" />
    <polyline points="0,-3 0,0 2.5,0" fill="none" stroke="{t['stale_ico']}" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round" />
  </g>
  <text class="sans legend-muted" x="700" y="316">&gt; 30m Stale (dimmed + age)</text>
</svg>
"""


def main():
    for mode in ("dark", "light"):
        out = REPO / "docs" / "media" / f"dial-anatomy-{mode}.svg"
        out.write_text(build_svg(mode), encoding="utf-8", newline="\n")
        print("Wrote", out)


if __name__ == "__main__":
    main()
