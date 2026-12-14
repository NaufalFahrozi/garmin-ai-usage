<div align="center">

# garmin-ai-usage

**Your AI limits, one glance away.**

A Connect IQ glance and app for the **Garmin Forerunner 165** that shows how much of the Claude and Gemini (Antigravity) limits are used, and when they reset. The numbers come from [T3 Code](https://github.com/pingdotgg/t3code) on the laptop.

![Connect IQ SDK 9.2](https://img.shields.io/badge/Connect_IQ_SDK-9.2-007CC3?logo=garmin&logoColor=white)
![Monkey C](https://img.shields.io/badge/Monkey_C-watch_app_%2B_glance-111111)
![Forerunner 165](https://img.shields.io/badge/device-Forerunner_165-444444)
![Node.js 22+](https://img.shields.io/badge/Node.js-22%2B-5FA04E?logo=nodedotjs&logoColor=white)
![Vercel](https://img.shields.io/badge/Vercel-Function-000000?logo=vercel&logoColor=white)
![Upstash Redis](https://img.shields.io/badge/Upstash-Redis-00E9A3?logo=upstash&logoColor=white)

<img src="docs/media/rings.gif" width="300" alt="App on the Forerunner 165 simulator, rings filling from green to red as usage goes up">

<sub>Real frames from the Connect IQ simulator with sample numbers.</sub>

</div>

## What it shows

| Glance | Glance, near the limit | App | App, near the limit |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/glance.png" width="190"> | <img src="docs/screenshots/glance-kritis.png" width="190"> | <img src="docs/screenshots/app.png" width="190"> | <img src="docs/screenshots/app-kritis.png" width="190"> |
| **Page 2** | **Old data** | **Error** | **Notification** |
| <img src="docs/screenshots/app-halaman2.png" width="190"> | <img src="docs/screenshots/app-data-lama.png" width="190"> | <img src="docs/screenshots/app-error.png" width="190"> | <img src="docs/screenshots/notifikasi.png" width="190"> |

- **Two rings per provider.** The thick outer ring is the 5-hour session and the thin inner ring is the week. Below each pair: `5h 42% | 7d 63%`, then the time until each one resets (`↻ 2h14m | 3d`).
- **Color says how close you are:** green below 70%, amber from 70%, red from 90%. The weekly number stays dim while it is low and lights up once it matters.
- **Glance:** a logo and two thin bars per provider. The slot on the right shows the session %, or the reset time once something is at 70% or more.
- **Page 2 (DOWN):** the Claude/GPT quota you use through Antigravity, and how many Claude reset credits are left.
- **Near real time:**
  - The app fetches as soon as it opens, and again on START.
  - The glance fetches when it is shown, at most once a minute.
  - A background job refreshes every 5 minutes, the Connect IQ minimum.
  - The laptop side pushes within a minute of a change.
- **Honest about old data.** Rings dim and a clock shows the age (`45m ago`) once data is more than 30 minutes old. Errors show an icon and a short word, such as `Offline` or `No update`.
- **Optional notification** when a 5-hour session reaches 90% (with its reset time), and again when it resets. It piggybacks on the existing background job, with no extra requests.

## How it works

```mermaid
flowchart LR
    T3["T3 Code<br/>(laptop)"] -->|"cached limits<br/>+ local RPC"| P["pusher/<br/>Node 22, every minute"]
    P -->|"HTTPS PUT<br/>~160 bytes"| E["endpoint/<br/>Vercel Function"]
    E <--> R[("Upstash Redis<br/>1 key")]
    PH["Phone<br/>Garmin Connect"] -->|"HTTPS GET"| E
    W["Forerunner 165<br/>glance + app"] <-->|"Bluetooth"| PH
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

- **Hardware and accounts:**
  - A Forerunner 165. The project targets `fr165` and is only tested in the simulator so far.
  - The phone with Garmin Connect and Bluetooth on. On iOS, don't swipe Garmin Connect away.
  - A Windows laptop running T3 Code with Claude and/or Antigravity signed in.
  - A free Vercel + Upstash account for the endpoint.
- **T3 Code must be running.** On Windows, T3 Code has no tray icon. Closing its last window quits the app and its local server.
  - Source: the desktop bundle's `window-all-closed` handler. This comes from reading T3 Nightly 0.1.17's code, not from a live test.
  - From then on the cache stops updating. The pusher keeps resending the last numbers with their original check time, so the watch marks them as old after 30 minutes.
- **Task Scheduler** runs the pusher only while you are signed in (`Interactive` logon).
  - A locked screen still counts as signed in, so it should keep running while Windows is awake. That is how logon sessions work and what users report; it hasn't been tested here.
  - Signing out stops it, which is fine because T3 stops too.
- **Sleep:**
  - Nothing runs while the laptop sleeps, and the task doesn't wake it.
  - A missed run starts after wake (`StartWhenAvailable`).
  - Meanwhile the watch keeps the last snapshot and marks it as old.
- **Toolchain:** Node 22+, Connect IQ SDK 9.2 with a developer key, and Python 3 only if you regenerate fonts or assets.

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
   - Build: `node watch/build.mjs` builds `watch/bin/AiUsage.prg`.
4. **Install.**
   - Plug the watch in over USB and copy `AiUsage.prg` to `GARMIN/APPS`.
   - Add the glance from the watch's glance list.
   - Don't share that `.prg`: the read token is inside it.

**Simulator only, no endpoint needed:**

1. `node pusher/sample-snapshot.mjs` writes sample numbers. Add `--kritis` for the near-limit case or `--stale` for old data.
2. `node pusher/dev-server.mjs` serves them on `127.0.0.1:8787`.
3. `node watch/build.mjs --run` with an empty `SNAPSHOT_URL` builds and starts the app.

The fr165 simulator enforces HTTPS, so turn off *Settings > Use Device HTTPS Requirements* while testing against the local server.

## Adding a provider later

Only Claude and Antigravity/Gemini are supported right now, on purpose.

The snapshot keeps one key per provider (`c`, `g`). Each has the same shape: `k` is the check time, and `s` and `w` are `[percent, resetEpoch]` for the session and weekly windows. Provider-specific extras sit next to them.

To add one:
1. Add an entry to `PROVIDERS` in `pusher/push.mjs`: the snapshot key, the T3 provider instance id, and the window ids from `~/.t3/caches/<instance>.json`. The rest of the pusher is generic.
2. On the watch, read it with `Store.provider(snap, "<key>")`. The gauge, number and reset helpers all take that dictionary.
3. Give it a place on screen. Its own page is the natural fit, since page 1 holds two gauges side by side.

## Design and docs

The design went through four review rounds with Gemini 4 Neon and Claude Sonnet 5.5. Notes and decisions, in Indonesian:
- [Design](docs/desain.md)
- [T3 data research](docs/riset-t3-usage.md)
- [Connect IQ research](docs/riset-connectiq.md)
- [Free-tier math](docs/kuota-layanan.md)

## Trademarks

- The Claude and Gemini logos belong to Anthropic and Google and are taken from their official icons; sources are in [watch/resources/drawables/LOGOS.md](watch/resources/drawables/LOGOS.md).
- This is a personal, sideloaded app, not on the Connect IQ Store. Check their brand terms before publishing anything that uses the logos.
- Not affiliated with Garmin, Anthropic, Google or T3 Code.

## Credits

Made by **Naufal Fahrozi**.
