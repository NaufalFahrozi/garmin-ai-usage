<div align="center">

# garmin-ai-usage

**Your AI limits, one glance away.**

A Connect IQ glance and app for the **Garmin Forerunner 165** that tracks your Claude and Gemini (Antigravity) usage limits and when they reset, synced from [T3 Code](https://github.com/pingdotgg/t3code) on your laptop.

[![CI](https://github.com/NaufalFahrozi/garmin-ai-usage/actions/workflows/ci.yml/badge.svg)](https://github.com/NaufalFahrozi/garmin-ai-usage/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/NaufalFahrozi/garmin-ai-usage)](https://github.com/NaufalFahrozi/garmin-ai-usage/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
![Connect IQ SDK 9.2](https://img.shields.io/badge/Connect_IQ_SDK-9.2-007CC3?logo=garmin&logoColor=white)
![Monkey C](https://img.shields.io/badge/Monkey_C-watch_app_%2B_glance-111111)
![Forerunner 165](https://img.shields.io/badge/device-Forerunner_165-444444)
![Node.js 22+](https://img.shields.io/badge/Node.js-22%2B-5FA04E?logo=nodedotjs&logoColor=white)
![Vercel](https://img.shields.io/badge/Vercel-Function-000000?logo=vercel&logoColor=white)
![Upstash Redis](https://img.shields.io/badge/Upstash-Redis-00A37A?logo=upstash&logoColor=white)

<img src="docs/media/rings.gif" width="300" alt="App on the Forerunner 165 simulator, rings filling from green to red as usage goes up">

<sub>Real frames from the Connect IQ simulator with sample numbers.</sub>

</div>

## What it shows

| Glance | Glance, near the limit | App | App, near the limit |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/glance.png" width="190" alt="Glance with two providers, both green"> | <img src="docs/screenshots/glance-kritis.png" width="190" alt="Glance with Claude in red and its reset time"> | <img src="docs/screenshots/app.png" width="190" alt="App with two ring gauges"> | <img src="docs/screenshots/app-kritis.png" width="190" alt="App with Claude at 93 percent in red"> |
| **Page 2** | **Old data** | **Error** | **Notification** |
| <img src="docs/screenshots/app-halaman2.png" width="190" alt="Page 2: Claude and GPT quota via Antigravity and reset credits"> | <img src="docs/screenshots/app-data-lama.png" width="190" alt="Dimmed rings with 45m ago"> | <img src="docs/screenshots/app-error.png" width="190" alt="Error icon with a short message and data age"> | <img src="docs/screenshots/notifikasi.png" width="190" alt="Notification: Claude logo in a red ring, Claude · 93%, 5h resets 1h19m"> |

- **Two rings per provider.** The thick outer ring is the 5-hour session and the inner ring tracks the weekly limit, with rounded arc caps so even 1% stays visible. Below each pair: `5h 42%`, `↻ 2h14m` (5h reset countdown), and `7d 63%`.
- **Color says how close you are:** green below 70%, amber from 70%, red from 90%. When the weekly limit hits 70%+, its compact reset time joins the `7d` line (`7d 78% · 2d`).
- **Glance:** a logo and two thin bars per provider. The percentage is always visible; from 70% up, the reset countdown sits beside it (`93% ↻1h`), and stale data adds a dimmed clock icon.
- **Pages 2 & 3 (UP/DOWN):** dedicated **Claude** and **Gemini** detail pages with `5-hour` and `Weekly` bars, absolute local reset clock times (`Resets 4:34 AM · in 2h13m`), Claude's reset credits with purpose and expiry (`refills 5h & 7d · until Dec 20`), and `Claude & GPT in Antigravity` only when used (> 0%).
- **On-watch Settings (hold UP):** toggle notifications on/off and cycle the 5h alert threshold (`80%`, `90%`, `95%`) right on the watch, since sideloaded apps have no Garmin Connect settings page.
- **Near real-time:**
  - The app fetches as soon as it opens (unless it just did), and again on START.
  - The glance fetches when it is shown, at most once a minute.
  - A background job refreshes every 5 minutes, the Connect IQ minimum.
  - The laptop checks every minute and pushes on change. It asks T3 to refresh at most every 3 minutes.
- **Stale data and errors.** Rings dim once data is more than 30 minutes old, and the footer distinguishes `Laptop off` from `T3 closed` alongside the age (`Laptop off · 46m ago`). Errors show an icon and a short word, such as `Offline` or `No update`.
- **Optional notifications** when a 5-hour session reaches your threshold (default 90%, configurable to 80/90/95% on the watch) and again when it resets: the provider logo inside an amber/red ring (or a green/amber refresh arrow on reset), a two-line title with the reset time, and a short summary when opened. It piggybacks on the existing background job, with no extra requests.

## How it works

```mermaid
flowchart LR
    T3["T3 Code<br/>(laptop)"] -->|"cached limits<br/>+ local RPC"| P["pusher/<br/>Node 22, every minute"]
    P -->|"HTTPS PUT<br/>~160 bytes"| E["endpoint/<br/>Vercel Function"]
    E <--> R[("Upstash Redis<br/>1 key")]
    E <-->|"HTTPS GET"| PH["Phone<br/>Garmin Connect"]
    PH <-->|"Bluetooth"| W["Forerunner 165<br/>glance + app"]
```

1. **`pusher/`** (Node 22+, no dependencies) reads T3 Code's cached limits from `~/.t3/caches`.
   - If the cache is older than 3 minutes, it asks the local T3 server to refresh it, at most once every 3 minutes. For that it uses a 5-minute read-only token that is revoked right away and never logged.
   - It shrinks everything to a ~160-byte snapshot and `PUT`s it only when the numbers change, plus a heartbeat every 10 minutes.
2. **`endpoint/`** (Vercel Function) keeps only the latest snapshot in Upstash Redis.
   - Writing needs `PUSH_SECRET`; reading needs a separate `READ_TOKEN`.
   - Contract: [endpoint/README.md](endpoint/README.md).
3. **`watch/`** (Monkey C) fetches through the phone and stores the snapshot, then draws the glance and the app from storage.

Why the detour: the watch reaches the internet only through the phone and only over HTTPS. Glance and background code also get just 64 KB of memory. T3 has no official usage API yet.

With pushes every minute, it stays far inside the free tiers: about 56K Redis commands a month in the worst case, against 500K ([math](docs/kuota-layanan.md)).

## Requirements

- A **Forerunner 165** (the non-music `fr165`; the Music model is a separate device id). Live HTTPS sync, glance, and START refresh are verified on a real watch; the 3-page overhaul, on-watch Settings menu, and background icon notifications are simulator-tested and ready for real-watch verification.
- A phone with Bluetooth on and Garmin Connect running. On iOS, don't force-close Garmin Connect from the app switcher.
- A Windows laptop running **T3 Code** with Claude and/or Antigravity signed in.
  - T3 Code has no tray icon on Windows. Closing its last window quits the app and its local server, and the numbers stop updating.
  - The watch keeps showing the last ones, dimmed with their age after 30 minutes.
- **Task Scheduler** runs the pusher every minute while you're signed in. It should keep running with the screen locked; that's untested.
  - It doesn't run while the laptop sleeps or after you sign out.
  - A missed run starts after wake.
- A free **Vercel + Upstash** account for the endpoint.
- **Node 22+** and the **Connect IQ SDK 9.2** with a developer key.

## Setup

No secrets live in this repo; every secret goes into a gitignored `.env`.

1. **Endpoint.**
   - Deploy `endpoint/` to Vercel with Upstash Redis attached.
   - Set `PUSH_SECRET` and `READ_TOKEN`. Details: [endpoint/README.md](endpoint/README.md).
2. **Pusher.**
   - Copy `pusher/.env.example` to `pusher/.env` and fill in `PUSH_URL` and `PUSH_SECRET`.
   - Check what would be sent: `node pusher/push.mjs --dry-run --verbose`.
   - Send once: `node pusher/push.mjs`.
   - Run it every minute: `powershell -NoProfile -ExecutionPolicy Bypass -File pusher\scheduler\register-task.ps1`. Undo with `unregister-task.ps1`.
3. **Watch.**
   - Sideloaded apps get no settings page in Garmin Connect, so the URL and read token are compiled in.
   - Copy `watch/.env.example` to `watch/.env` and fill in `SNAPSHOT_URL`, `READ_TOKEN` and `CIQ_DEV_KEY` (your developer key, kept outside the repo). Optionally set `NOTIFY=0` to turn notifications off.
   - Build: run `node watch/build.mjs` to generate `watch/bin/AiUsage.prg`.
4. **Install.**
   - Close Garmin Express, plug the watch in over USB and copy `AiUsage.prg` to `GARMIN/APPS`.
   - Or let the script do it over MTP (Windows): `node watch/install.mjs` (`--build` builds first; `--device "<name>"` if the watch isn't listed as `Forerunner…`; `--prg <path>` for a build elsewhere). It replaces the old `AiUsage.prg`; unplug afterwards so the watch installs it.
   - Add the glance from the watch's glance list.
   - Don't share that `.prg`: the read token is inside it.

**Simulator only, no endpoint needed** (you still need `CIQ_DEV_KEY` in `watch/.env`):

1. `node pusher/sample-snapshot.mjs` writes sample numbers. Add `--kritis` for the near-limit case or `--stale` for old data.
2. `node pusher/dev-server.mjs` serves them on `127.0.0.1:8787`.
3. Open the Connect IQ Simulator (`simulator.exe` in the SDK's `bin` folder).
4. Leave `SNAPSHOT_URL` empty and run `node watch/build.mjs --run`. It builds the app and loads it into the open simulator.

The fr165 simulator enforces HTTPS, so turn off *Settings > Use Device HTTPS Requirements* while testing against the local server.

## Adding a provider later

Only Claude and Antigravity/Gemini are supported right now, by design.

The snapshot keeps one key per provider (`c`, `g`). Each has the same shape: `k` is the check time, and `s` and `w` are `[percent, resetEpoch]` for the session and weekly windows. Provider-specific extras sit next to them.

To add one:
1. Add an entry to `PROVIDERS` in `pusher/push.mjs`: the snapshot key, the T3 provider instance id, and the window ids from `~/.t3/caches/<instance>.json`. The rest of the pusher is generic.
2. On the watch, read it with `Store.provider(snap, "<key>")`. The gauge, number and reset helpers all take that dictionary.
3. Give it a place on screen. Its own page is the natural fit, since page 1 holds two gauges side by side.

## Design and docs

Design notes and technical research (in Indonesian):
- [Design](docs/desain.md)
- [T3 data research](docs/riset-t3-usage.md)
- [Connect IQ research](docs/riset-connectiq.md)
- [Free-tier math](docs/kuota-layanan.md)

## License

[MIT](LICENSE) for the code and docs. The provider logos are not covered; see below. Changes per version are in [CHANGELOG.md](CHANGELOG.md), and how to report a security problem is in [SECURITY.md](SECURITY.md).

Releases ship source only. The app needs your own endpoint URL and read token compiled in, so build your own `.prg` with the steps above.

## Trademarks

- The Claude and Gemini logos belong to Anthropic and Google and are taken from their official icons; sources are in [watch/resources/drawables/LOGOS.md](watch/resources/drawables/LOGOS.md).
- This is a personal, sideloaded app, not on the Connect IQ Store. Check their brand terms before publishing anything that uses the logos.
- Not affiliated with Garmin, Anthropic, Google or T3 Code.

## Credits

Made by **Naufal Fahrozi**.
