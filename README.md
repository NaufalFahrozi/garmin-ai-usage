<div align="center">

# T3 Gauge

**Your AI limits, one glance away.**

A read-only Garmin Connect IQ watch app + glance for the **Forerunner 165** that shows how much of your Claude &amp; Gemini (Antigravity) usage limits you have left, synced from [T3 Code](https://github.com/pingdotgg/t3code).

[![CI](https://img.shields.io/github/actions/workflow/status/NaufalFahrozi/t3-gauge/ci.yml?branch=main&style=flat-square&label=CI)](https://github.com/NaufalFahrozi/t3-gauge/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/NaufalFahrozi/t3-gauge?style=flat-square&label=Release)](https://github.com/NaufalFahrozi/t3-gauge/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)
![Forerunner 165](https://img.shields.io/badge/Device-Forerunner_165-30363D?style=flat-square)
![Connect IQ SDK 9.2](https://img.shields.io/badge/Connect_IQ-9.2-007CC3?style=flat-square&logo=garmin&logoColor=white)

[Screens](#screens) · [Reading the dial](#reading-the-dial) · [Controls](#controls) · [How it works](#how-it-works) · [Setup](#setup) · [Docs](#docs)

<img src="docs/media/hero.webp" width="300" alt="Garmin Forerunner 165 showing Claude and Gemini rings counting down the quota left, then both detail pages and a 7% left notification">

</div>

## Screens

| Glance | Glance · ≤ 30% left | Page 1 · Overview | Page 1 · Near limit |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/glance.png" width="185" alt="Glance with Claude at 58% left and Gemini at 88% left"> | <img src="docs/screenshots/glance-kritis.png" width="185" alt="Glance showing Claude at 7% left with a 1h reset countdown and Gemini at 28% left with a 3d countdown"> | <img src="docs/screenshots/app.png" width="185" alt="Page 1 overview with mostly full green rings, Claude 5h 58% left and Gemini 5h 88% left"> | <img src="docs/screenshots/app-kritis.png" width="185" alt="Page 1 near the limit: Claude 5h 7% left in red and 7d 22% left in amber, Gemini 5h 65% left and 7d 28% left"> |

| Page 2 · Claude | Page 3 · Gemini | Settings (hold UP) | Alert notification |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/app-claude.png" width="185" alt="Page 2 Claude detail with 7% and 22% left bars, local reset clock times, and reset credit"> | <img src="docs/screenshots/app-gemini.png" width="185" alt="Page 3 Gemini detail with 65% and 28% left bars and the Claude & GPT in Antigravity quota"> | <img src="docs/screenshots/app-settings.png" width="185" alt="On-watch Settings menu with an Alerts toggle, Alert at set to 5h at 10% left, and Diagnostics"> | <img src="docs/screenshots/notifikasi.png" width="185" alt="Watch notification with the Claude logo inside a nearly empty red ring, Claude 5h · 7% left, Resets 18:41"> |

<details>
<summary>More states: stale data, errors &amp; reset notifications</summary>

<br>

| Stale · Laptop off | Glance · Stale | Error + data age | Reset alert | Opened alert |
|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/app-data-lama.png" width="150" alt="Dimmed rings with Laptop off · 45m ago footer"> | <img src="docs/screenshots/glance-data-lama.png" width="150" alt="Glance with clock icon and dimmed percentages"> | <img src="docs/screenshots/app-error.png" width="150" alt="Error icon with data age and START retry arc"> | <img src="docs/screenshots/notifikasi-reset.png" width="150" alt="Reset notification with green refresh arrow around Claude logo"> | <img src="docs/screenshots/notifikasi-detail.png" width="150" alt="Expanded notification showing reset clock time, weekly quota left, reset credit, and Gemini session left"> |

</details>

## Reading the dial

Every number on the watch is what you have **left**. It counts down from 100% to 0% like a battery (or Body Battery), and the rings and bars drain with it. Colors tell you how close you are: green above `30%` left, amber at `11–30%`, red at `10%` or less. A window that's completely spent gets a dim red track.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/dial-anatomy-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/media/dial-anatomy-light.svg">
  <img src="docs/media/dial-anatomy-light.svg" width="980" alt="Anatomy of the concentric ring dial on Garmin Forerunner 165: outer ring is the 5-hour quota left, inner ring is the weekly quota left">
</picture>

- **Glance:** logo, 5-hour bar (`8 px`), weekly bar (`6 px`), and a permanent percentage left (`58%`). At `≤ 30%` left, the readout switches to whichever window is running lowest, with its compact reset countdown (`7% ↻1h`, `28% ↻3d`); stale data adds a dimmed clock icon.
- **Pages 2 &amp; 3:** `5-hour` and `Weekly` bars with the percentage left (`7% left`) and local 24-hour reset clock times (`Resets 18:41 · in 1h19m`), Claude reset credits with expiry (`refills 5h & 7d · until Dec 21`), and `Claude & GPT in Antigravity` only once some of that quota has been used.
- **Stale footer:** after 30 minutes without a fresh check, rings dim and the footer distinguishes `Laptop off` (no push received in `> 15m`) from `T3 closed` (pusher active, T3 Code not checking).
- **Sync &amp; alerts:** fetches on open (if `≥ 10s` old), on `START`, on glance show (`60s` cooldown), and via a 5-minute background job. Optional alerts use stale-proof local reset times, fire once when the 5-hour quota drops to your threshold (`20%` / `10%` / `5%` left, default `10%`) and again on reset (amber arrow if weekly is still at `10%` left or less), and include a <kbd>START</kbd> → **Open** action that jumps straight to the matching provider's detail page.

## Controls

| Input | Action |
|---|---|
| <kbd>START</kbd> | Refresh immediately (shows footer spinner) |
| <kbd>UP</kbd> / <kbd>DOWN</kbd> | Cycle Page 1 (Overview), Page 2 (Claude), and Page 3 (Gemini) |
| <kbd>Hold UP</kbd> | Open **Settings** (`Alerts` on/off, `Alert at` `20%` / `10%` / `5%` left, **Diagnostics**) |
| <kbd>BACK</kbd> | Exit Settings or return to the glance list |

## How it works

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/architecture-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/media/architecture-light.svg">
  <img src="docs/media/architecture-light.svg" width="980" alt="Pipeline from T3 Code on laptop to Garmin Forerunner 165">
</picture>

1. **`pusher/`** (Node 22+, zero dependencies) reads `~/.t3/caches`. When a provider's cache is older than 3 minutes, it refreshes just that provider locally over WebSocket with a 5-minute `orchestration:read` token (revoked right after use, never logged; failed or throttled refreshes back off up to 30 minutes, and nothing is requested while T3 is closed) and `PUT`s a `~175 B` snapshot on change plus a 10-minute heartbeat.
2. **`endpoint/`** (Vercel Function + Upstash Redis) stores the latest snapshot under one key (`~200 B` response with `rx` and `age`). Writes use `PUSH_SECRET`; watch reads use `READ_TOKEN` ([endpoint/README.md](endpoint/README.md)).
3. **`watch/`** (Monkey C) fetches over HTTPS via Garmin Connect on the phone, persists snapshots to `Application.Storage`, and renders all views from storage.

Connect IQ glances and background services have no direct internet access (phone-relayed HTTPS only), run inside a `64 KB` memory budget, and T3 Code has no standalone usage HTTP API yet. At 1-minute laptop polling plus piggybacked watch telemetry (`X-T3G-Diag`), worst-case load stays around ~83K Redis commands/month (~42K typical) out of Upstash's 500K free tier with zero extra Vercel invocations ([math](docs/kuota-layanan.md)).

## Requirements

- **Garmin Forerunner 165** (`fr165`, non-Music; the Music model uses a separate device ID).
- **Phone** with Bluetooth on and **Garmin Connect** running (on iOS, don't force-close it from the app switcher).
- **Windows laptop** running **T3 Code** with Claude and/or Antigravity signed in.
- **Node.js 22+**, **Connect IQ SDK 9.2** with a developer key (`.der` outside the repo), and a free **Vercel + Upstash Redis** account.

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

3. **Watch build.**
   Sideloaded apps have no settings screen in Garmin Connect, so `SNAPSHOT_URL` and `READ_TOKEN` are compiled in from `watch/.env`. Copy `watch/.env.example` to `watch/.env`, add `SNAPSHOT_URL`, `READ_TOKEN`, and `CIQ_DEV_KEY` (optional: `NOTIFY=0` to disable alerts by default), then build:

   ```bash
   node watch/build.mjs
   ```

4. **Install on watch.**
   Close Garmin Express, plug the watch in over USB, and copy `watch/bin/T3Gauge.prg` to `GARMIN/Apps`—or run the Windows MTP installer:

   ```bash
   node watch/install.mjs
   ```

   Pass `--build` later to rebuild and install in one command. Unplug to install, add the glance from the watch's glance list, and keep your built `.prg` private (`READ_TOKEN` is compiled inside it).

<details>
<summary>Simulator-only mode (no endpoint needed)</summary>

Set only `CIQ_DEV_KEY` in `watch/.env` (leave `SNAPSHOT_URL` empty):

1. Write sample data: `node pusher/sample-snapshot.mjs` (`--kritis`, `--stale`, `--laptop-off`, `--t3-closed`, `--pct=c5,cw,g5,gw`; snapshot values are percent *used*).
2. Start the local server: `node pusher/dev-server.mjs` (`127.0.0.1:8787`).
3. Open `simulator.exe` (in your SDK `bin` folder) and turn off *Settings &gt; Use Device HTTPS Requirements* for local HTTP.
4. Build and launch: `node watch/build.mjs --run`. The simulator opens in glance mode; to preview full-screen pages directly, build a temp copy without `getGlanceView()`.

</details>

<br>

<details>
<summary>Diagnostics, health CLI &amp; USB logs</summary>

- **On watch:** hold <kbd>UP</kbd> → **Diagnostics** for request counts, last/max latency, last error, peak RAM per process, alerts sent, last alert, UI usage counters, 16 recent events, and reset stats.
- **End-to-end health (laptop):** `node pusher/health.mjs` (`--json`, `--local-only`, `--hours 24`, `--history [hours]`) combines local pusher JSONL stats (`pusher/out/events.jsonl`), snapshot history (`pusher/out/history.jsonl`), remote watch telemetry (`GET /api/diag` via `PUSH_SECRET`), and pulled USB logs.
- **Watch USB logs (Windows MTP):** `node watch/logs.mjs` pulls and summarizes `CIQ_LOG.YAML`/`.BAK`, `ERR_LOG.txt`, `T3Gauge.TXT`, and `.PRF` into `watch/out/logs/`. Run `--enable` / `--disable` to toggle on-device `System.println` logging, or build with `node watch/build.mjs --profile` (`monkeyc -k`) for hardware profiling.

</details>

<br>

<details>
<summary>Adding another provider later</summary>

Each provider sits under its own snapshot key (`c`, `g`) with `{ k, s: [pct, resetEpoch], w: [pct, resetEpoch] }`, where `pct` is the percent used (the watch does the `100 - pct`):

1. Add an entry to `PROVIDERS` in `pusher/push.mjs` with the snapshot key, T3 provider instance ID, and window IDs from `~/.t3/caches/<instance>.json`.
2. Read the provider with `Store.provider(snap, "<key>")`, extract windows via `Store.window(prov, "s" | "w")`, and feed percentages/windows into the existing gauge, bar, and countdown helpers.
3. Wire it into glance rows (`T3GaugeGlanceView.mc`), page routing (`T3GaugeView.mc`), and background alerts (`Alerts.mc`).

</details>

## Docs

Design notes and technical research (in Indonesian):

- [Design decisions &amp; review rounds](docs/desain.md)
- [T3 Code usage data research](docs/riset-t3-usage.md)
- [Connect IQ SDK &amp; memory notes](docs/riset-connectiq.md)
- [Vercel &amp; Upstash free-tier math](docs/kuota-layanan.md)

## License &amp; Trademarks

- [MIT](LICENSE) by **Naufal Fahrozi** for code and docs. Releases ship source only; build your own `.prg` with your endpoint URL and read token.
- [CHANGELOG.md](CHANGELOG.md) · [SECURITY.md](SECURITY.md)
- Claude and Gemini icons belong to Anthropic and Google ([watch/resources/drawables/LOGOS.md](watch/resources/drawables/LOGOS.md)). Personal sideloaded use only; not affiliated with Garmin, Anthropic, Google, or T3 Code.
