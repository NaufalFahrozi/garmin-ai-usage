<div align="center">

# T3 Gauge

**Your AI limits, right on your wrist.**

A read-only Garmin Connect IQ **glance**, **companion app**, and two **watch faces** for the **Forerunner 165** that track how much of your Claude &amp; Gemini (Antigravity) usage limits you have left—synced from [T3 Code](https://github.com/pingdotgg/t3code) and bridged to the watch faces over a private complication with zero extra fetches.

[![CI](https://img.shields.io/github/actions/workflow/status/NaufalFahrozi/t3-gauge/ci.yml?branch=main&style=flat-square&label=CI)](https://github.com/NaufalFahrozi/t3-gauge/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/NaufalFahrozi/t3-gauge?style=flat-square&label=Release)](https://github.com/NaufalFahrozi/t3-gauge/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)
![Forerunner 165](https://img.shields.io/badge/Device-Forerunner_165-30363D?style=flat-square)
![Connect IQ SDK 9.2](https://img.shields.io/badge/Connect_IQ-9.2-007CC3?style=flat-square&logo=garmin&logoColor=white)

[Watch Faces](#watch-faces) · [Watch App &amp; Glance](#watch-app--glance) · [Controls](#controls) · [How It Works](#how-it-works) · [Engineering](#engineering) · [Setup](#setup) · [Docs](#docs)

<br>

<img src="docs/media/hero.webp" width="320" alt="60 FPS preview on Garmin Forerunner 165: Cermin chronograph watch face with live EKG and draining quota subdials, Always-On Display, touch-and-hold launch into T3 Gauge app pages, and critical alert notification">

*60 FPS live preview · **Cermin** chronograph watch face (sweeping EKG &amp; quota drain) → Always-On Display → touch &amp; hold into the app → detail pages &amp; alert*

</div>

---

## Watch Faces

Two faces share the same data, colors, and rules: red only ever means critical quota, stale data dims per provider, and touch &amp; hold opens the app. Pick one to match your mood: **Cermin** is an analog chronograph with a heartbeat, **Hairline** is a big digital clock inside two thin quota arcs.

### Cermin

A calm, horological bi-compax chronograph built so you can check your AI runway at a glance—without scrolling into a glance or opening an app. Two `270°` subdials carry your **5-hour Claude &amp; Gemini quota left**; the vertical axis mirrors your body and watch vitals: day/date + live heart rate with a sweeping monitor EKG at 12 o'clock, and a 10-bar battery meter at 6 o'clock.

| Active · Normal | Critical Quota &amp; High HR | Weekly Alert &amp; Empty | Always-On Display |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/face-normal.png" width="185" alt="Cermin watch face in normal state: Claude 58% left, Gemini 88% left, 62 BPM with single-beat EKG, 78% battery"> | <img src="docs/screenshots/face-low.png" width="185" alt="Cermin watch face under load: Claude 10% left in red, 148 BPM in terracotta with 3-beat EKG, battery 17% in amber"> | <img src="docs/screenshots/face-weekly.png" width="185" alt="Cermin watch face showing Claude 88% with a red weekly alert dot and Gemini at 0% on a dim red track"> | <img src="docs/screenshots/face-aod.png" width="185" alt="Cermin Always-On Display: skeleton outline hands, dimmed quota arcs, date, HR dot, and battery using ~3% lit pixels"> |

<details>
<summary>More Cermin states: stale data, one stale provider, offline reset estimate &amp; empty</summary>

<br>

| Stale Data (`> 30m`) | Only Gemini Stale | Offline Reset Estimate &amp; Hand Auto-Swap | No Data Yet |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/face-stale.png" width="175" alt="Stale watch face with both subdials dimmed and a 46M AGO amber footer"> | <img src="docs/screenshots/face-gstale.png" width="175" alt="Watch face where only the Gemini subdial is dimmed while Claude stays bright, with a 46M AGO amber footer"> | <img src="docs/screenshots/face-est.png" width="175" alt="Watch face at 20:00: Claude ~100 estimated reset automatically swaps above the hub to clear the hour hand, battery 7% orange LOW"> | <img src="docs/screenshots/face-empty.png" width="175" alt="Watch face without snapshot data showing clean dashes on both subdials"> |

</details>

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/face-anatomy-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/media/face-anatomy-light.svg">
  <img src="docs/media/face-anatomy-light.svg" width="980" alt="Anatomy of the Cermin watch face on Garmin Forerunner 165: day/date, live HR with sweeping EKG, Claude and Gemini 5-hour subdials, weekly critical dot, 10-bar battery meter, and rhodium block hands">
</picture>

- **Color discipline:** red is reserved exclusively for critical AI quota (`≤ 10%` left or the weekly critical dot). High heart rate shifts to warm terracotta (`≥ 145 BPM`) and low battery shifts to amber (`≤ 20%`) / orange `LOW` (`≤ 10%`).
- **Sweeping EKG trace:** scales cleanly with heart rate—`1` beat resting (`< 75`), `2` beats active (`75–124`), `3` beats intense (`≥ 125`), and a flat grey line when off-wrist.
- **Zero-obstruction legibility:** rhodium block hands carry a `3 px` black halo, bars and EKG dim automatically when the minute hand sweeps across them, and subdial numerals flip above the pinion whenever a hand crosses the bottom of a subdial.
- **Weekly critical dot:** when a provider's 7-day quota drops to `≤ 10%` left, a small red dot appears on that subdial's vertical axis, right under the needle pivot and above the number, so it sits symmetrically on the dial.
- **Per-provider stale data:** freshness is judged for Claude and Gemini separately (`> 30m` since T3 last checked that provider). If only Gemini is stale, only its subdial dims (in Always-On too) and the footer label (`46M AGO`) shows the age of the oldest stale provider.
- **Offline reset estimate:** once a window's reset timestamp passes without a laptop sync, the watch displays a dimmed `~100` estimate instead of going blank.
- **AMOLED Always-On &amp; tap-to-open:** skeleton hands and dimmed thin arcs keep lit pixels around `2–3.5%` with a 4-step minute burn-in shift. Touch and hold anywhere on the dial to launch the full T3 Gauge app.
- **Public complications included:** the companion app also publishes `T3 Claude 5h` and `T3 Gemini 5h` public complications for compatible watch faces.

### Hairline

The quiet one. The time is the biggest thing on screen, in 24-hour JetBrains Mono, and the quota hugs the bezel as two thin arcs: **Claude on the left, Gemini on the right**, full at `100%` left and draining toward the bottom as you spend it, with a hollow bead at the tip. Under the clock sits one row with each provider's logo and percent left, then heart rate and watch battery.

| Active · Normal | Critical Quota &amp; High HR | Weekly Alert &amp; Empty | Always-On Display |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/hairline-normal.png" width="185" alt="Hairline watch face showing 10:09 with a green Claude arc on the left and Gemini arc on the right, Claude 58 and Gemini 88 left, 62 BPM and 78 PWR"> | <img src="docs/screenshots/hairline-low.png" width="185" alt="Hairline watch face at 14:27 with the Claude arc almost empty in red and Claude 10 in red, Gemini 50, 148 BPM in terracotta, battery 17 in amber"> | <img src="docs/screenshots/hairline-weekly.png" width="185" alt="Hairline watch face at 12:01 with Claude 88 and a small red weekly dot under it, Gemini at 0 with a dim red empty arc"> | <img src="docs/screenshots/hairline-aod.png" width="185" alt="Hairline Always-On Display showing a thin grey 23:48, the date, dimmed quota numbers and vitals, with no arcs"> |

<details>
<summary>More Hairline states: stale data, one stale provider, offline reset estimate &amp; empty</summary>

<br>

| Stale Data (`> 30m`) | Only Gemini Stale | Offline Reset Estimate | No Data Yet |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/hairline-stale.png" width="175" alt="Hairline with dimmed arcs and an amber 46M next to the date"> | <img src="docs/screenshots/hairline-gstale.png" width="175" alt="Hairline where only the Gemini arc and number are dimmed, with 46M in amber next to the date"> | <img src="docs/screenshots/hairline-est.png" width="175" alt="Hairline at 20:00 with Claude shown as an estimated ~100 after its reset time passed, Gemini as dashes, battery 7 with orange LOW"> | <img src="docs/screenshots/hairline-empty.png" width="175" alt="Hairline without snapshot data showing dashes for both providers"> |

</details>

- **How it differs from Cermin:** same data and complication, same colors for quota levels, `BPM` and `PWR` labels, and the same `~100` offline estimate. The difference is the layout: no hands and no subdials, so nothing ever covers the numbers, and the weekly critical dot sits under the affected provider's logo and number instead of under a needle pivot.
- **Stable clock:** 24-hour time with a leading zero, every digit in a fixed-width cell and the colon locked to the screen center, so the clock never wobbles when digits change.
- **Stale data:** the age (`46M`, amber) goes into the date line, and only the stale provider's arc and number dim.
- **Always-On:** no arcs, a thin grey clock and dimmed numbers, shifted on a `3×3` grid every minute against burn-in. About `4%` of the pixels light up in the simulator (Cermin: about `3.6%`).
- **Touch &amp; hold** inside the arcs opens the T3 Gauge app, same as Cermin.

Design notes and the review round: [docs/desain-watchface.md](docs/desain-watchface.md).

---

## Watch App &amp; Glance

Open the glance or touch and hold the watch face for the full breakdown—both **5-hour** and **weekly** windows, exact 24-hour local reset times, Claude reset credits, third-party model quota in Antigravity, on-watch settings, and diagnostics.

| Glance | Glance · ≤ 30% left | Page 1 · Overview | Page 1 · Near limit |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/glance.png" width="185" alt="Glance with Claude at 58% left and Gemini at 88% left"> | <img src="docs/screenshots/glance-kritis.png" width="185" alt="Glance showing Claude at 7% left with a 1h reset countdown and Gemini at 28% left with a 3d countdown"> | <img src="docs/screenshots/app.png" width="185" alt="Page 1 overview with mostly full green rings, Claude 5h 58% left and Gemini 5h 88% left"> | <img src="docs/screenshots/app-kritis.png" width="185" alt="Page 1 near the limit: Claude 5h 7% left in red and 7d 22% left in amber, Gemini 5h 65% left and 7d 28% left"> |

| Page 2 · Claude | Page 3 · Gemini | Settings (hold UP) | Alert notification |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/app-claude.png" width="185" alt="Page 2 Claude detail with 7% and 22% left bars, local reset clock times, and reset credit"> | <img src="docs/screenshots/app-gemini.png" width="185" alt="Page 3 Gemini detail with 65% and 28% left bars and the Claude & GPT in Antigravity quota"> | <img src="docs/screenshots/app-settings.png" width="185" alt="On-watch Settings menu with an Alerts toggle, Alert at set to 5h at 10% left, and Diagnostics"> | <img src="docs/screenshots/notifikasi.png" width="185" alt="Watch notification with the Claude logo inside a nearly empty red ring, Claude 5h · 7% left, Resets 18:41"> |

<details>
<summary>More app states: stale data, errors &amp; reset notifications</summary>

<br>

| Stale · Laptop off | Glance · Stale | Error + data age | Reset alert | Opened alert |
|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/app-data-lama.png" width="150" alt="Dimmed rings with Laptop off · 45m ago footer"> | <img src="docs/screenshots/glance-data-lama.png" width="150" alt="Glance with clock icon and dimmed percentages"> | <img src="docs/screenshots/app-error.png" width="150" alt="Error icon with data age and START retry arc"> | <img src="docs/screenshots/notifikasi-reset.png" width="150" alt="Reset notification with green refresh arrow around Claude logo"> | <img src="docs/screenshots/notifikasi-detail.png" width="150" alt="Expanded notification showing reset clock time, weekly quota left, reset credit, and Gemini session left"> |

</details>

### Reading the app dial

Every percentage across the watch face, glance, app, and notifications shows what you have **left**, counting down `100% → 0%` like a battery. Green stays above `30%` left, amber covers `11–30%`, red marks `≤ 10%`, and a spent `0%` window gets a dim red track.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/dial-anatomy-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/media/dial-anatomy-light.svg">
  <img src="docs/media/dial-anatomy-light.svg" width="980" alt="Anatomy of the concentric ring dial on Garmin Forerunner 165: outer ring is the 5-hour quota left, inner ring is the weekly quota left">
</picture>

- **Glance:** logo, 5-hour bar (`8 px`), weekly bar (`6 px`), and permanent percent left (`58%`). At `≤ 30%` left, it focuses on the lowest window with its compact reset countdown (`7% ↻1h`, `28% ↻3d`); past-reset windows show dimmed `~100%`, and stale data adds a dimmed clock icon.
- **Pages 2 &amp; 3:** `5-hour` and `Weekly` bars with percent left and 24-hour local reset times (`Resets 18:41 · in 1h19m`), Claude reset credits with expiry, and `Claude & GPT in Antigravity` only once used.
- **Stale footer:** after 30 minutes without a fresh check, rings dim and the footer distinguishes `Laptop off` (no push in `> 15m`) from `T3 closed` (pusher active, T3 Code not checking).
- **Sync &amp; alerts:** fetches on open (`≥ 10s` cooldown), on `START`, on glance show (`60s` cooldown), and via a 5-minute background job. Optional alerts fire once at your threshold (`20%` / `10%` / `5%` left, default `10%`) and again on reset, with a <kbd>START</kbd> → **Open** action that jumps straight to the matching provider page.

---

## Controls

| Surface | Input | Action |
|---|---|---|
| **Watch Faces** | <kbd>Touch &amp; hold</kbd> | Launch the **T3 Gauge** app directly (`Complications.exitTo`; on Hairline inside the arcs) |
| **Watch App** | <kbd>START</kbd> | Refresh immediately (shows footer spinner) |
| **Watch App** | <kbd>UP</kbd> / <kbd>DOWN</kbd> | Cycle Page 1 (Overview), Page 2 (Claude), and Page 3 (Gemini) |
| **Watch App** | <kbd>Hold UP</kbd> | Open **Settings** (`Alerts` on/off, `Alert at` `20%` / `10%` / `5%` left, **Diagnostics**) |
| **Watch App** | <kbd>BACK</kbd> | Exit Settings or return to the glance list |

---

## How It Works

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/architecture-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/media/architecture-light.svg">
  <img src="docs/media/architecture-light.svg" width="980" alt="Two-tier architecture pipeline from T3 Code on laptop through pusher, Vercel + Upstash, and Garmin Connect to the Watch App, private complication bridge, and Cermin Watch Face on Forerunner 165">
</picture>

1. **`pusher/`** (Node 22+, zero dependencies) reads `~/.t3/caches` every minute. When a provider's cache is older than 3 minutes (Antigravity: just past T3's own 5-minute probe throttle, then it waits a few seconds for T3's asynchronous probe), it refreshes just that provider locally over WebSocket with a 5-minute `orchestration:read` token (revoked right after use, never logged; only real failures back off, up to 30 minutes, so Gemini numbers keep pace with T3's throttle instead of getting stuck, and nothing is requested while T3 is closed) and `PUT`s a `~175 B` snapshot on change plus a 10-minute heartbeat.
2. **`endpoint/`** (Vercel Function + Upstash Redis) stores the latest snapshot under one key (`~200 B` response with `rx` and `age`). Writes use `PUSH_SECRET`; watch reads use `READ_TOKEN` ([endpoint/README.md](endpoint/README.md)).
3. **`watch/`** (Monkey C) fetches over HTTPS via Garmin Connect on the phone, persists snapshots to `Application.Storage`, renders the glance + 3 pages, fires background alerts, and publishes 3 Connect IQ complications.
4. **`face/` (Cermin), `hairline/` + `face-shared/` + `shared/`** (Monkey C) subscribe to the app's private `"T3 Gauge data"` complication (encoded/decoded via `shared/Quota.mc`, with the freshness of each provider carried separately) and Garmin's native `HEART_RATE` and `BATTERY` complications—giving both watch faces live quota data with **zero duplicate network requests**.

---

## Engineering

Measured on a real **Garmin Forerunner 165** (`fw 29.52`, Connect IQ `5.2.0`) and in the Connect IQ `9.2.0` simulator:

| Metric | Value | Notes |
|---|---|---|
| **App background peak RAM** | `23.2 KB / 60 KB` | Verified on real FR165 with complication publishing &amp; alerts |
| **App glance / full peak RAM** | `27.6 KB / 60 KB` · `45.9 KB / 764 KB` | Verified on real FR165 (`0` crashes) |
| **Cermin peak RAM** | `24.5 KB / 124 KB` | Simulator peak; includes custom JetBrains Mono &amp; Roboto Condensed bitmaps |
| **Always-On lit pixels** | `~2–3.5%` Cermin · `~4%` Hairline | Simulator; well under Garmin's ~10% AMOLED burn-in cap, with a minute-by-minute shift |
| **Watch face extra fetches** | `0` | Reads app's private complication (`shared/Quota.mc`) |
| **Snapshot payload** | `~175 B` PUT · `~200 B` GET | Single Redis key; piggybacked diagnostics header `≤ 240 B` |
| **Monthly cloud usage** | `~56K / 500K` Redis cmds | Free tier on Vercel + Upstash ([math](docs/kuota-layanan.md)) |
| **Automated tests** | `137` tests passing | `68` Node tests + `69` Connect IQ Run No Evil tests (`16` app + `26` Cermin + `27` Hairline) |

---

## Requirements

- **Garmin Forerunner 165** (`fr165`, non-Music; the Music model uses a separate device ID).
- **Phone** with Bluetooth on and **Garmin Connect** running (on iOS, don't force-close it from the app switcher).
- **Windows laptop** running **T3 Code** with Claude and/or Antigravity signed in.
- **Node.js 22+**, **Connect IQ SDK 9.2** with a developer key (`.der` outside the repo), and a free **Vercel + Upstash Redis** account.

---

## Setup

1. **Endpoint.**
   Deploy `endpoint/` to Vercel with Upstash Redis attached and set `PUSH_SECRET` and `READ_TOKEN` ([endpoint/README.md](endpoint/README.md)).

2. **Pusher (laptop).**
   Copy `pusher/.env.example` to `pusher/.env`, set `PUSH_URL` and `PUSH_SECRET`, then verify and register the 1-minute Windows Task Scheduler job:

   ```powershell
   node pusher/push.mjs --dry-run --verbose
   node pusher/push.mjs
   powershell -NoProfile -ExecutionPolicy Bypass -File pusher\scheduler\register-task.ps1
   ```

   Remove the task anytime with `pusher\scheduler\unregister-task.ps1`.

3. **Build Watch App &amp; Watch Faces.**
   Sideloaded apps have no settings screen in Garmin Connect, so `SNAPSHOT_URL` and `READ_TOKEN` are compiled into the app from `watch/.env`. Copy `watch/.env.example` to `watch/.env`, add `SNAPSHOT_URL`, `READ_TOKEN`, and `CIQ_DEV_KEY` (optional: `NOTIFY=0` to disable alerts by default), then build the `.prg` files with the **same developer key** (required so the watch faces can read the app's private complication). Build only the faces you want:

   ```bash
   node watch/build.mjs          # -> watch/bin/T3Gauge.prg (contains READ_TOKEN, keep private)
   node watch/build.mjs --face   # -> watch/bin/T3GaugeFace.prg (Cermin, no token inside)
   node watch/build.mjs --hairline   # -> watch/bin/T3GaugeHairline.prg (Hairline, no token inside)
   ```

4. **Install on watch.**
   Close Garmin Express, plug the watch in over USB, and install them via the Windows MTP installer (or copy the `.prg` files to `GARMIN/Apps`):

   ```bash
   node watch/install.mjs          # installs T3Gauge.prg
   node watch/install.mjs --face   # installs T3GaugeFace.prg (Cermin)
   node watch/install.mjs --hairline   # installs T3GaugeHairline.prg (Hairline)
   ```

   Pass `--build` later to rebuild and install in one command. Unplug to install, open **T3 Gauge** once so it publishes its initial complication, then pick **T3 Gauge Face** (Cermin) or **T3 Gauge Hairline** from the watch face picker. The two faces have separate IDs, so both can stay installed and you can switch by mood.

<details>
<summary>Simulator-only mode (no endpoint needed)</summary>

Set only `CIQ_DEV_KEY` in `watch/.env` (leave `SNAPSHOT_URL` empty):

- **Watch Face preview:** build with injected sample data (`normal`, `low`, `weekly`, `stale`, `gstale` for only Gemini stale, `est`, `empty`) into a separate file so release builds are never overwritten (use `--hairline` for Hairline):
  ```bash
  node watch/build.mjs --face --sample normal --run
  node watch/build.mjs --hairline --sample gstale --run
  ```
- **Watch App preview:**
  1. Write sample data: `node pusher/sample-snapshot.mjs` (`--kritis`, `--stale`, `--laptop-off`, `--t3-closed`, `--reset-passed`, `--pct=c5,cw,g5,gw`; snapshot values are percent *used*).
  2. Start the local server: `node pusher/dev-server.mjs` (`127.0.0.1:8787`).
  3. Open `simulator.exe` (in your SDK `bin` folder) and turn off *Settings &gt; Use Device HTTPS Requirements* for local HTTP.
  4. Build and launch: `node watch/build.mjs --run`.
- **Unit tests (with simulator open):** `node watch/test.mjs` (app), `node watch/test.mjs --face` (Cermin), and `node watch/test.mjs --hairline` (Hairline).

</details>

<br>

<details>
<summary>Diagnostics, health CLI &amp; USB logs</summary>

- **On watch:** hold <kbd>UP</kbd> → **Diagnostics** for request counts, last/max latency, last error, peak RAM per process, alerts sent, last alert, UI usage counters, 16 recent events, and reset stats.
- **End-to-end health (laptop):** `node pusher/health.mjs` (`--json`, `--local-only`, `--hours 24`, `--history [hours]`) combines local pusher JSONL stats (`pusher/out/events.jsonl`), snapshot history (`pusher/out/history.jsonl`), remote watch telemetry (`GET /api/diag` via `PUSH_SECRET`), and pulled USB logs. It also prints the watch's **battery drain in %/day** (24 h and 7 d windows, charging periods left out), computed from hourly battery samples the endpoint keeps for 14 days (`watch.batteryHistory.drain`).
- **Watch USB logs (Windows MTP):** `node watch/logs.mjs` pulls and summarizes `CIQ_LOG.YAML`/`.BAK`, `ERR_LOG.txt`, `T3Gauge.TXT`, and `.PRF` into `watch/out/logs/`. Run `--enable` / `--disable` to toggle on-device `System.println` logging, or build with `node watch/build.mjs --profile` (`monkeyc -k`) for hardware profiling.

</details>

<br>

<details>
<summary>Adding another provider later</summary>

Each provider sits under its own snapshot key (`c`, `g`) with `{ k, s: [pct, resetEpoch], w: [pct, resetEpoch] }`, where `pct` is the percent used (the watch does the `100 - pct`):

1. Add an entry to `PROVIDERS` in `pusher/push.mjs` with the snapshot key, T3 provider instance ID, and window IDs from `~/.t3/caches/<instance>.json`.
2. Read the provider with `Store.provider(snap, "<key>")`, extract windows via `Store.window(prov, "s" | "w")`, and feed percentages/windows into the existing gauge, bar, and countdown helpers.
3. Wire it into glance rows (`T3GaugeGlanceView.mc`), page routing (`T3GaugeView.mc`), background alerts (`Alerts.mc`), and the shared complication payload (`shared/Quota.mc`).

</details>

---

## Docs

Design notes and technical research (in Indonesian):

- [Watch face design (Cermin &amp; Hairline) &amp; verification](docs/desain-watchface.md)
- [Design decisions &amp; review rounds](docs/desain.md)
- [T3 Code usage data research](docs/riset-t3-usage.md)
- [Connect IQ SDK &amp; memory notes](docs/riset-connectiq.md)
- [Vercel &amp; Upstash free-tier math](docs/kuota-layanan.md)

## License &amp; Trademarks

- [MIT](LICENSE) by **Naufal Fahrozi** for code and docs. Releases ship source only; build your own `.prg` with your endpoint URL and read token.
- Fonts bundled as subsetted bitmaps in `face/resources/fonts/`: **JetBrains Mono** and **Roboto Condensed** ([OFL-1.1](face/resources/fonts/OFL.txt)).
- [CHANGELOG.md](CHANGELOG.md) · [SECURITY.md](SECURITY.md)
- Claude and Gemini icons belong to Anthropic and Google ([watch/resources/drawables/LOGOS.md](watch/resources/drawables/LOGOS.md)). Personal sideloaded use only; not affiliated with Garmin, Anthropic, Google, or T3 Code.
