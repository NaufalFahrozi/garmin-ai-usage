#!/usr/bin/env python3
"""Generate the theme-aware architecture diagrams docs/media/architecture-{dark,light}.svg.

  python docs/tools/make_arch_svgs.py
"""
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]

THEMES = {
    "dark": {
        "card_bg": "#161B22",
        "card_stroke": "#30363D",
        "card_hi_stroke": "#3B434E",
        "zone_bg": "#11161D",
        "zone_stroke": "#30363D",
        "badge_bg": "#161B22",
        "badge_stroke": "#30363D",
        "badge_txt": "#C9D1D9",
        "title": "#E6EDF3",
        "sub": "#8B949E",
        "meta": "#8B949E",
        "wire_lbl": "#8B949E",
        "ico": "#8B949E",
        "accent": "#33DD77",
        "accent_tc": "#D97757",
        "wire_bg": "#30363D",
        "arrow": "#484F58",
        "footer_bg": "#161B22",
        "footer_stroke": "#21262D",
        "footer_txt": "#8B949E",
        "footer_hl": "#E6EDF3",
    },
    "light": {
        "card_bg": "#F6F8FA",
        "card_stroke": "#D0D7DE",
        "card_hi_stroke": "#B6C0CA",
        "zone_bg": "#F0F4F8",
        "zone_stroke": "#C6CFD8",
        "badge_bg": "#FFFFFF",
        "badge_stroke": "#D0D7DE",
        "badge_txt": "#1F2328",
        "title": "#1F2328",
        "sub": "#57606A",
        "meta": "#57606A",
        "wire_lbl": "#57606A",
        "ico": "#57606A",
        "accent": "#1A7F37",
        "accent_tc": "#C25938",
        "wire_bg": "#D0D7DE",
        "arrow": "#8C959F",
        "footer_bg": "#F6F8FA",
        "footer_stroke": "#D0D7DE",
        "footer_txt": "#57606A",
        "footer_hl": "#1F2328",
    },
}


def build_svg(mode: str) -> str:
    t = THEMES[mode]
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 980 336" width="980" height="336" role="img" aria-label="T3 Gauge architecture pipeline from T3 Code on laptop to Watch App, Private Complication, and the Cermin and Hairline Watch Faces on Garmin Forerunner 165">
  <style>
    .sans {{ font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif; }}
    .mono {{ font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; }}
    .card {{ fill: {t['card_bg']}; stroke: {t['card_stroke']}; stroke-width: 1; }}
    .card-hi {{ fill: {t['card_bg']}; stroke: {t['card_hi_stroke']}; stroke-width: 1.25; }}
    .zone {{ fill: {t['zone_bg']}; stroke: {t['zone_stroke']}; stroke-width: 1.1; stroke-dasharray: 5 4; }}
    .badge-bg {{ fill: {t['badge_bg']}; stroke: {t['badge_stroke']}; stroke-width: 1; }}
    .badge-txt {{ fill: {t['badge_txt']}; font-size: 9.5px; font-weight: 600; letter-spacing: 0.7px; }}
    .title {{ fill: {t['title']}; font-size: 13px; font-weight: 600; }}
    .sub {{ fill: {t['sub']}; font-size: 10.8px; }}
    .meta {{ fill: {t['meta']}; font-size: 9.8px; }}
    .wire-lbl {{ fill: {t['wire_lbl']}; font-size: 9.5px; }}
    .ico {{ fill: none; stroke: {t['ico']}; stroke-width: 1.5; stroke-linecap: round; stroke-linejoin: round; }}
    .ico-accent {{ fill: none; stroke: {t['accent']}; stroke-width: 1.8; stroke-linecap: round; }}
    .ico-tc {{ fill: none; stroke: {t['accent_tc']}; stroke-width: 1.6; stroke-linecap: round; stroke-linejoin: round; }}
    .wire-bg {{ fill: none; stroke: {t['wire_bg']}; stroke-width: 1.5; }}
    .wire-flow {{
      fill: none;
      stroke: {t['accent']};
      stroke-width: 1.5;
      stroke-dasharray: 4 8;
      stroke-opacity: 0.5;
      animation: flowFwd 1.1s linear infinite;
    }}
    .wire-flow-tc {{
      fill: none;
      stroke: {t['accent_tc']};
      stroke-width: 1.5;
      stroke-dasharray: 4 8;
      stroke-opacity: 0.55;
      animation: flowFwd 1.35s linear infinite;
    }}
    .arrow {{ fill: {t['arrow']}; }}
    .arrow-accent {{ fill: {t['accent']}; }}
    .arrow-tc {{ fill: {t['accent_tc']}; }}
    .pkt {{ fill: {t['accent']}; }}
    .pkt-tc {{ fill: {t['accent_tc']}; animation: hopSensor 3.2s cubic-bezier(0.4, 0, 0.2, 1) infinite; }}
    .p1 {{ animation: hop1 4.5s cubic-bezier(0.4, 0, 0.2, 1) infinite; }}
    .p2 {{ animation: hop2 4.5s cubic-bezier(0.4, 0, 0.2, 1) infinite; }}
    .p3 {{ animation: hop3 4.5s cubic-bezier(0.4, 0, 0.2, 1) infinite; }}
    .p4 {{ animation: hop4 4.5s cubic-bezier(0.4, 0, 0.2, 1) infinite; }}
    .p5 {{ animation: hop5 4.5s cubic-bezier(0.4, 0, 0.2, 1) infinite; }}
    .live-dot {{ fill: {t['accent']}; animation: livePulse 2.4s ease-in-out infinite; }}
    .live-dot-tc {{ fill: {t['accent_tc']}; animation: livePulse 2.4s ease-in-out infinite; animation-delay: 0.6s; }}
    .footer-pill {{ fill: {t['footer_bg']}; stroke: {t['footer_stroke']}; stroke-width: 1; }}
    .footer-txt {{ fill: {t['footer_txt']}; font-size: 10.2px; }}
    .footer-hl {{ fill: {t['footer_hl']}; font-weight: 600; }}

    @media (prefers-reduced-motion: reduce) {{
      .wire-flow, .wire-flow-tc, .pkt, .pkt-tc, .live-dot, .live-dot-tc {{ animation: none; }}
      .pkt, .pkt-tc {{ opacity: 0; }}
    }}
    @keyframes flowFwd {{
      from {{ stroke-dashoffset: 24; }}
      to {{ stroke-dashoffset: 0; }}
    }}
    @keyframes hop1 {{
      0% {{ transform: translateX(0px); opacity: 0; }}
      4% {{ opacity: 1; }}
      17% {{ transform: translateX(62px); opacity: 1; }}
      20%, 100% {{ transform: translateX(62px); opacity: 0; }}
    }}
    @keyframes hop2 {{
      0%, 17% {{ transform: translateX(0px); opacity: 0; }}
      21% {{ opacity: 1; }}
      34% {{ transform: translateX(62px); opacity: 1; }}
      37%, 100% {{ transform: translateX(62px); opacity: 0; }}
    }}
    @keyframes hop3 {{
      0%, 34% {{ transform: translateX(0px); opacity: 0; }}
      38% {{ opacity: 1; }}
      51% {{ transform: translateX(62px); opacity: 1; }}
      54%, 100% {{ transform: translateX(62px); opacity: 0; }}
    }}
    @keyframes hop4 {{
      0%, 51% {{ transform: translateY(0px); opacity: 0; }}
      55% {{ opacity: 1; }}
      68% {{ transform: translateY(51px); opacity: 1; }}
      71%, 100% {{ transform: translateY(51px); opacity: 0; }}
    }}
    @keyframes hop5 {{
      0%, 68% {{ transform: translateX(0px); opacity: 0; }}
      72% {{ opacity: 1; }}
      89% {{ transform: translateX(-153px); opacity: 1; }}
      93%, 100% {{ transform: translateX(-153px); opacity: 0; }}
    }}
    @keyframes hopSensor {{
      0%, 15% {{ transform: translateX(0px); opacity: 0; }}
      22% {{ opacity: 1; }}
      62% {{ transform: translateX(85px); opacity: 1; }}
      70%, 100% {{ transform: translateX(85px); opacity: 0; }}
    }}
    @keyframes livePulse {{
      0%, 100% {{ opacity: 0.4; }}
      50% {{ opacity: 1; }}
    }}
  </style>

  <!-- ==================== ROW 1: LAPTOP -> CLOUD -> PHONE ==================== -->
  <!-- Node 1: T3 Code (x=12..198, w=186, cx=105) -->
  <rect class="card" x="12" y="16" width="186" height="98" rx="10" />
  <g transform="translate(93, 27)">
    <rect class="ico" x="3" y="4" width="18" height="12" rx="2" />
    <line class="ico" x1="1" y1="19" x2="23" y2="19" />
  </g>
  <text class="sans title" x="105" y="68" text-anchor="middle">T3 Code</text>
  <text class="mono sub" x="105" y="85" text-anchor="middle">~/.t3/caches/*.json</text>
  <text class="sans meta" x="105" y="102" text-anchor="middle">Auto-discover · multi-account</text>

  <!-- Link 1 (198..269) -->
  <line class="wire-bg" x1="198" y1="65" x2="262" y2="65" />
  <line class="wire-flow" x1="198" y1="65" x2="262" y2="65" />
  <polygon class="arrow" points="262,61 269,65 262,69" />
  <circle class="pkt p1" cx="201" cy="65" r="3" />
  <text class="mono wire-lbl" x="233" y="54" text-anchor="middle">cache / WS</text>
  <text class="mono wire-lbl" x="233" y="82" text-anchor="middle">RPC ≥3m</text>

  <!-- Node 2: pusher/ (x=269..455, w=186, cx=362) -->
  <rect class="card" x="269" y="16" width="186" height="98" rx="10" />
  <g transform="translate(350, 27)">
    <rect class="ico" x="2" y="4" width="20" height="16" rx="3" />
    <polyline class="ico" points="7,9 11,12 7,15" />
    <line class="ico" x1="13" y1="15" x2="17" y2="15" />
  </g>
  <text class="mono title" x="362" y="68" text-anchor="middle">pusher/</text>
  <text class="sans sub" x="362" y="85" text-anchor="middle">Node 22 · every 1m</text>
  <text class="sans meta" x="362" y="102" text-anchor="middle">Diff + 10m heartbeat</text>

  <!-- Link 2 (455..526) -->
  <line class="wire-bg" x1="455" y1="65" x2="519" y2="65" />
  <line class="wire-flow" x1="455" y1="65" x2="519" y2="65" />
  <polygon class="arrow" points="519,61 526,65 519,69" />
  <circle class="pkt p2" cx="458" cy="65" r="3" />
  <text class="mono wire-lbl" x="490" y="54" text-anchor="middle">PUT p[]</text>
  <text class="mono wire-lbl" x="490" y="82" text-anchor="middle">~450 B</text>

  <!-- Node 3: Vercel + Upstash (x=526..712, w=186, cx=619) -->
  <rect class="card" x="526" y="16" width="186" height="98" rx="10" />
  <g transform="translate(607, 27)">
    <ellipse class="ico" cx="12" cy="7" rx="8" ry="3" />
    <path class="ico" d="M4,7 v5 c0,1.7 3.6,3 8,3 s8,-1.3 8,-3 v-5" />
    <path class="ico" d="M4,12 v5 c0,1.7 3.6,3 8,3 s8,-1.3 8,-3 v-5" />
  </g>
  <text class="sans title" x="619" y="68" text-anchor="middle">Vercel + Upstash</text>
  <text class="mono sub" x="619" y="85" text-anchor="middle">/api/usage · 1 key</text>
  <text class="sans meta" x="619" y="102" text-anchor="middle">HTTPS · no-store</text>

  <!-- Link 3 (712..782) -->
  <line class="wire-bg" x1="712" y1="65" x2="775" y2="65" />
  <line class="wire-flow" x1="712" y1="65" x2="775" y2="65" />
  <polygon class="arrow" points="775,61 782,65 775,69" />
  <circle class="pkt p3" cx="715" cy="65" r="3" />
  <text class="mono wire-lbl" x="747" y="54" text-anchor="middle">HTTPS GET</text>
  <text class="mono wire-lbl" x="747" y="82" text-anchor="middle">+ rx / age</text>

  <!-- Node 4: Garmin Connect (x=782..968, w=186, cx=875) -->
  <rect class="card" x="782" y="16" width="186" height="98" rx="10" />
  <g transform="translate(863, 27)">
    <rect class="ico" x="6" y="2" width="12" height="20" rx="2.5" />
    <line class="ico" x1="10" y1="18.5" x2="14" y2="18.5" />
  </g>
  <text class="sans title" x="875" y="68" text-anchor="middle">Garmin Connect</text>
  <text class="sans sub" x="875" y="85" text-anchor="middle">Phone proxy</text>
  <text class="sans meta" x="875" y="102" text-anchor="middle">makeWebRequest</text>

  <!-- ==================== ROW 2: FORERUNNER 165 (ON-WATCH) ==================== -->
  <!-- On-watch dashed zone container -->
  <rect class="zone" x="12" y="156" width="956" height="122" rx="12" />

  <!-- Top-left zone badge -->
  <rect class="badge-bg" x="28" y="145" width="194" height="22" rx="11" />
  <g transform="translate(38, 149) scale(0.58)">
    <path class="ico" d="M9,2 h6 M9,22 h6" />
    <circle class="ico" cx="12" cy="12" r="7" />
    <path class="ico-accent" d="M12,7.5 a4.5,4.5 0 0,1 4.5,4.5" />
  </g>
  <text class="sans badge-txt" x="58" y="159.5">FORERUNNER 165 · ON-WATCH</text>

  <!-- Vertical Link 4: Garmin Connect -> Watch App (Bluetooth BLE, x=868, y=114..174) -->
  <line class="wire-bg" x1="868" y1="114" x2="868" y2="167" />
  <line class="wire-flow" x1="868" y1="114" x2="868" y2="167" />
  <polygon class="arrow" points="864,167 868,174 872,167" />
  <circle class="pkt p4" cx="868" cy="117" r="3" />
  <text class="mono wire-lbl" x="857" y="131" text-anchor="end">Bluetooth</text>
  <text class="mono wire-lbl" x="857" y="145" text-anchor="end">JSON relay</text>

  <!-- On-Watch Node A (Right): Watch App (x=766..954, w=188, cx=860) -->
  <rect class="card" x="766" y="174" width="188" height="90" rx="10" />
  <circle class="live-dot" cx="940" cy="188" r="3" />
  <g transform="translate(848, 181) scale(0.92)">
    <path class="ico" d="M9,2 h6 M9,22 h6" />
    <circle class="ico" cx="12" cy="12" r="7" />
    <path class="ico-accent" d="M12,7.5 a4.5,4.5 0 0,1 4.5,4.5" />
  </g>
  <text class="sans title" x="860" y="220" text-anchor="middle">Watch App</text>
  <text class="mono sub" x="860" y="236" text-anchor="middle">T3Gauge.prg · v0.7.0</text>
  <text class="sans meta" x="860" y="252" text-anchor="middle">Glance + 1..N pages · slot picker</text>

  <!-- Link 5 (Right -> Center): Private Complication (x=766 -> 604, y=219) -->
  <line class="wire-bg" x1="766" y1="219" x2="611" y2="219" />
  <line class="wire-flow" x1="766" y1="219" x2="611" y2="219" />
  <polygon class="arrow-accent" points="611,215 604,219 611,223" />
  <circle class="pkt p5" cx="763" cy="219" r="3" />
  <text class="sans wire-lbl" x="685" y="208" text-anchor="middle" font-weight="600">Private Complication</text>
  <text class="mono wire-lbl" x="685" y="235" text-anchor="middle">Quota.mc · v3 (fam+tag)</text>

  <!-- On-Watch Node B (Center): Watch Face (x=342..604, w=262, cx=473) -->
  <rect class="card-hi" x="342" y="174" width="262" height="90" rx="10" />
  <circle class="live-dot-tc" cx="590" cy="188" r="3" />
  <g transform="translate(461, 181) scale(0.92)">
    <circle class="ico" cx="12" cy="12" r="9.5" />
    <circle class="ico" cx="8.2" cy="12" r="2.6" />
    <circle class="ico-accent" cx="15.8" cy="12" r="2.6" />
    <line class="ico" x1="12" y1="12" x2="9.2" y2="15.4" />
    <line class="ico-tc" x1="12" y1="12" x2="16.4" y2="8.2" />
  </g>
  <text class="sans title" x="473" y="220" text-anchor="middle">Watch Faces (Cermin · Hairline)</text>
  <text class="mono sub" x="473" y="236" text-anchor="middle">T3GaugeFace.prg · T3GaugeHairline.prg</text>
  <text class="sans meta" x="473" y="252" text-anchor="middle">4 families · 4-char tags · 0 extra fetches</text>

  <!-- Link Sensor (Left -> Center): Garmin Native Complications (x=246 -> 342, y=219) -->
  <line class="wire-bg" x1="246" y1="219" x2="335" y2="219" />
  <line class="wire-flow-tc" x1="246" y1="219" x2="335" y2="219" />
  <polygon class="arrow-tc" points="335,215 342,219 335,223" />
  <circle class="pkt-tc" cx="249" cy="219" r="3" />
  <text class="sans wire-lbl" x="294" y="208" text-anchor="middle">System API</text>
  <text class="mono wire-lbl" x="294" y="235" text-anchor="middle">HR + Battery</text>

  <!-- On-Watch Node C (Left): Garmin Native Sensors (x=26..246, w=220, cx=136) -->
  <rect class="card" x="26" y="174" width="220" height="90" rx="10" />
  <g transform="translate(115, 182) scale(0.88)">
    <polyline class="ico-tc" points="0,12 4.5,12 6.8,5.5 9.8,17.5 12.5,9.5 14.5,12 19,12" />
    <rect class="ico" x="26" y="7" width="15" height="10" rx="2" />
    <line class="ico" x1="43" y1="10" x2="43" y2="14" />
    <line class="ico" x1="29.5" y1="10" x2="29.5" y2="14" />
    <line class="ico" x1="33.5" y1="10" x2="33.5" y2="14" />
    <line class="ico" x1="37.5" y1="10" x2="37.5" y2="14" />
  </g>
  <text class="sans title" x="136" y="220" text-anchor="middle">Garmin HR &amp; Battery</text>
  <text class="mono sub" x="136" y="236" text-anchor="middle">HEART_RATE · BATTERY</text>
  <text class="sans meta" x="136" y="252" text-anchor="middle">Native system complications</text>

  <!-- ==================== BOTTOM ENGINEERING SUMMARY PILL ==================== -->
  <rect class="footer-pill" x="12" y="292" width="956" height="34" rx="8" />
  <text class="mono footer-txt" x="490" y="313" text-anchor="middle">
    poll <tspan class="footer-hl">1m</tspan>&#160;&#160;·&#160;&#160;refresh <tspan class="footer-hl">≥3m</tspan>&#160;&#160;·&#160;&#160;bg sync <tspan class="footer-hl">5m</tspan>&#160;&#160;·&#160;&#160;<tspan class="footer-hl">0</tspan> extra face fetches&#160;&#160;·&#160;&#160;bg peak <tspan class="footer-hl">29.5 KB / 60 KB</tspan>&#160;&#160;·&#160;&#160;<tspan class="footer-hl">0</tspan> crashes
  </text>
</svg>
"""


def main() -> None:
    for mode in ("dark", "light"):
        out = REPO / "docs" / "media" / f"architecture-{mode}.svg"
        out.write_text(build_svg(mode), encoding="utf-8", newline="\n")
        print("Wrote", out)


if __name__ == "__main__":
    main()
