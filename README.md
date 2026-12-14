<div align="center">

# garmin-ai-usage

**Your AI limits, one glance away.**

Claude &amp; Gemini (Antigravity) usage limits on a **Garmin Forerunner 165**, synced from [T3 Code](https://github.com/pingdotgg/t3code) on your laptop.

[![CI](https://img.shields.io/github/actions/workflow/status/NaufalFahrozi/garmin-ai-usage/ci.yml?branch=main&style=flat-square&label=CI)](https://github.com/NaufalFahrozi/garmin-ai-usage/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/NaufalFahrozi/garmin-ai-usage?style=flat-square)](https://github.com/NaufalFahrozi/garmin-ai-usage/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE)
![Forerunner 165](https://img.shields.io/badge/device-Forerunner_165-1F2328?style=flat-square)
![Connect IQ SDK 9.2](https://img.shields.io/badge/Connect_IQ-9.2-007CC3?style=flat-square&logo=garmin&logoColor=white)

<br>

[Screens](#screens) · [Reading the dial](#reading-the-dial) · [Controls](#controls) · [How it works](#how-it-works) · [Setup](#setup) · [Docs](#docs)

<br>

<img src="docs/media/hero.webp" width="300" alt="60 fps walkthrough of garmin-ai-usage on a Garmin Forerunner 165">

<sub>60 fps motion walkthrough modeled on the Forerunner 165 v1 layout (sample numbers). Real simulator captures below.</sub>

</div>

## Screens

| Glance | Glance · ≥ 70% | Page 1 · Overview | Page 1 · Near limit |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/glance.png" width="185" alt="Glance with Claude at 42% and Gemini at 12%"> | <img src="docs/screenshots/glance-kritis.png" width="185" alt="Glance showing 93% with 1h reset countdown and 72% with 3d countdown"> | <img src="docs/screenshots/app.png" width="185" alt="Page 1 overview with concentric green rings for Claude and Gemini"> | <img src="docs/screenshots/app-kritis.png" width="185" alt="Page 1 critical state with Claude at 93% red and 78% amber"> |
| **Page 2 · Claude** | **Page 3 · Gemini** | **Settings (hold UP)** | **Alert notification** |
| <img src="docs/screenshots/app-claude.png" width="185" alt="Page 2 Claude detail bars, local reset clock times, and reset credit"> | <img src="docs/screenshots/app-gemini.png" width="185" alt="Page 3 Gemini detail bars and Claude & GPT in Antigravity quota"> | <img src="docs/screenshots/app-settings.png" width="185" alt="On-watch Settings menu for toggling alerts and cycling 80/90/95% threshold"> | <img src="docs/screenshots/notifikasi.png" width="185" alt="Watch notification with Claude logo inside a red ring, Claude 93%, 5h resets 1h19m"> |

<details>
<summary>More states: stale data, error handling &amp; reset notifications</summary>

<br>

| Stale · Laptop off | Glance · Stale | Error + data age | Reset alert | Opened alert |
|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/app-data-lama.png" width="150" alt="Dimmed rings with Laptop off · 45m ago footer"> | <img src="docs/screenshots/glance-data-lama.png" width="150" alt="Glance with clock icon and dimmed percentages"> | <img src="docs/screenshots/app-error.png" width="150" alt="Error icon with data age and START retry arc"> | <img src="docs/screenshots/notifikasi-reset.png" width="150" alt="Reset notification with green refresh arrow around Claude logo"> | <img src="docs/screenshots/notifikasi-detail.png" width="150" alt="Expanded notification showing reset clock time, weekly quota, credits, and Gemini session"> |

</details>

## Reading the dial

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/dial-anatomy-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/media/dial-anatomy-light.svg">
  <img src="docs/media/dial-anatomy-light.svg" width="980" alt="Anatomy of the concentric ring dial on Garmin Forerunner 165">
</picture>

- **Glance:** provider logo, 5-hour session bar (`8 px`), weekly bar (`6 px`), and a permanent percentage readout. From `70%` up, the compact reset countdown sits beside it (`93% ↻1h`); stale data adds a dimmed clock icon.
- **Pages 2 &amp; 3:** labelled `5-hour` and `Weekly` bars with absolute local reset clock times (`Resets 4:27 AM · in 1h19m`), Claude reset credits with purpose and expiry (`refills 5h & 7d · until Dec 20`), and `Claude & GPT in Antigravity` only when used (`> 0%`).
- **Stale distinction:** after 30 minutes without a fresh T3 check, rings dim and the footer separates `Laptop off` (endpoint hasn't received a push in > 15m) from `T3 closed` (pusher is alive, T3 Code isn't checking).
- **Near real-time sync:** app fetches on open (unless synced < 10s ago) and on `START`; glance fetches when shown (at most once per 60s); background job runs every 5 minutes (Connect IQ minimum); laptop polls every minute and triggers T3 refresh at most every 3 minutes.
- **Optional background alerts:** fires once when a 5-hour session crosses your watch threshold (`80%` / `90%` / `95%`, default `90%`) and again when it resets—green arrow when clear, amber when weekly is still `>= 90%`. Piggybacks on the 5-minute background job with zero extra requests.

## Controls

| Input | Action |
|---|---|
| <kbd>START</kbd> | Fetch latest snapshot immediately (shows compact footer spinner) |
| <kbd>UP</kbd> / <kbd>DOWN</kbd> | Cycle between Page 1 (Overview), Page 2 (Claude), and Page 3 (Gemini) |
| <kbd>Hold UP</kbd> | Open on-watch **Settings** (`Alerts` on/off, `Alert at` `80%` / `90%` / `95%`) |
| <kbd>BACK</kbd> | Exit Settings or close the app back to the glance list |

## How it works

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/architecture-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/media/architecture-light.svg">
  <img src="docs/media/architecture-light.svg" width="980" alt="Pipeline from T3 Code on laptop to Garmin Forerunner 165">
</picture>

1. **`pusher/`** (Node 22+, zero dependencies) reads T3 Code's cached limits from `~/.t3/caches`. When a cache is older than 3 minutes, it requests a local refresh over WebSocket using a short-lived `orchestration:read` token (revoked right after use, never logged) and `PUT`s a ~160-byte snapshot on change plus a 10-minute heartbeat.
2. **`endpoint/`** (Vercel Function + Upstash Redis) stores only the latest snapshot under a single key (`~184 B` response including `rx` and `age`). Write access requires `PUSH_SECRET`; watch reads use a separate `READ_TOKEN`. Contract: [endpoint/README.md](endpoint/README.md).
3. **`watch/`** (Monkey C) fetches over HTTPS through Garmin Connect on the phone, persists snapshots directly to `Application.Storage` from background/glance/app contexts, and renders all views from storage.

Why the bridge: Connect IQ watches have no direct internet access (phone-relayed HTTPS only), glance and background contexts are capped at `64 KB` RAM, and T3 Code exposes no standalone usage HTTP API yet. At 1-minute laptop polling, worst-case load stays near ~56K Redis commands/month against Upstash's 500K free tier ([math](docs/kuota-layanan.md)).

## Requirements

- **Garmin Forerunner 165** (`fr165`, non-Music; the Music edition has a distinct device ID). Live HTTPS sync, glance, and `START` refresh are verified on a real watch; the 3-page layout, on-watch Settings menu, and updated background alert icons are simulator-tested and ready for real-watch verification.
- **Phone** running **Garmin Connect** with Bluetooth enabled (on iOS, keep Garmin Connect in the background rather than force-closing it).
- **Windows laptop** running **T3 Code** with Claude and/or Antigravity signed in. Closing T3 Code's last window exits its local server; the watch keeps showing the last snapshot, dimmed after 30 minutes.
- **Node.js 22+** and **Connect IQ SDK 9.2** with a Garmin developer key (`.der` outside the repo).
- Free **Vercel + Upstash Redis** account for the relay endpoint.

## Setup

No secrets are stored in the repository; every credential lives in a gitignored `.env`.

1. **Endpoint.**
   Deploy `endpoint/` to Vercel with Upstash Redis attached and set `PUSH_SECRET` and `READ_TOKEN` ([endpoint/README.md](endpoint/README.md)).

2. **Pusher (laptop).**
   Copy `pusher/.env.example` to `pusher/.env`, set `PUSH_URL` and `PUSH_SECRET`, then test and register the 1-minute Windows Task Scheduler job:

   ```powershell
   node pusher/push.mjs --dry-run --verbose
   node pusher/push.mjs
   powershell -NoProfile -ExecutionPolicy Bypass -File pusher\scheduler\register-task.ps1
   ```

   Remove the scheduled task anytime with `pusher\scheduler\unregister-task.ps1`.

3. **Watch build.**
   Sideloaded Connect IQ apps have no settings screen in Garmin Connect, so the URL and read token are compiled into the binary from `watch/.env`. Copy `watch/.env.example` to `watch/.env`, fill in `SNAPSHOT_URL`, `READ_TOKEN`, and `CIQ_DEV_KEY` (optional: `NOTIFY=0` to disable notifications by default), then build:

   ```bash
   node watch/build.mjs
   ```

4. **Install on watch.**
   Close Garmin Express, connect your Forerunner 165 via USB, and either copy `watch/bin/AiUsage.prg` to `GARMIN/APPS` or run the Windows MTP installer:

   ```bash
   node watch/install.mjs --build
   ```

   Unplug the watch to complete installation, add the glance from the watch's glance list, and keep your built `.prg` private because `READ_TOKEN` is compiled inside it.

<details>
<summary>Simulator-only mode (no Vercel/Upstash endpoint needed)</summary>

You still need `CIQ_DEV_KEY` in `watch/.env`, with `SNAPSHOT_URL` left empty:

1. Generate sample numbers: `node pusher/sample-snapshot.mjs` (flags: `--kritis`, `--stale`, `--laptop-off`, `--t3-closed`, `--pct=c5,cw,g5,gw`).
2. Start the local server: `node pusher/dev-server.mjs` (serves `127.0.0.1:8787`).
3. Open the Connect IQ Simulator (`simulator.exe` in your SDK `bin` directory) and turn off *Settings &gt; Use Device HTTPS Requirements* while testing local HTTP.
4. Build and launch in the simulator: `node watch/build.mjs --run`.

</details>

<details>
<summary>Adding another provider later</summary>

The snapshot stores one object per provider key (`c`, `g`), each with `{ k, s: [pct, resetEpoch], w: [pct, resetEpoch] }` plus provider extras:

1. Add an entry to `PROVIDERS` in `pusher/push.mjs` with the snapshot key, T3 provider instance ID, and window IDs from `~/.t3/caches/<instance>.json`.
2. Read it in Monkey C via `Store.provider(snap, "<key>")`—all ring, bar, and countdown helpers take that dictionary directly.
3. Add a dedicated page in `watch/source/AiUsageView.mc` (Page 1 is sized for two side-by-side gauges).

</details>

## Docs

Technical research and design history (in Indonesian):

- [Design decisions &amp; review rounds](docs/desain.md)
- [T3 Code usage data research](docs/riset-t3-usage.md)
- [Connect IQ SDK &amp; memory notes](docs/riset-connectiq.md)
- [Vercel &amp; Upstash free-tier math](docs/kuota-layanan.md)

## License &amp; Trademarks

- [MIT License](LICENSE) covers all source code and documentation. Releases ship source only; build your own `.prg` using your endpoint URL and read token.
- Changes per version: [CHANGELOG.md](CHANGELOG.md) · Security &amp; secret handling: [SECURITY.md](SECURITY.md).
- Claude and Gemini icons belong to Anthropic and Google and are sourced from their official brand icons ([watch/resources/drawables/LOGOS.md](watch/resources/drawables/LOGOS.md)). Intended strictly for personal sideloaded use; not affiliated with Garmin, Anthropic, Google, or T3 Code.

## Credits

Made by **Naufal Fahrozi**.
