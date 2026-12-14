# garmin-ai-usage

A Connect IQ glance for the **Garmin Forerunner 165** that shows how much of my AI subscription limits are left: Claude (5-hour session + weekly) and Gemini via Antigravity (5-hour + weekly). The numbers come from [T3 Code](https://github.com/pingdotgg/t3code) running on my laptop.

| Glance | Glance, near the limit | App | App, near the limit |
|---|---|---|---|
| ![glance](docs/screenshots/glance.png) | ![glance critical](docs/screenshots/glance-kritis.png) | ![app](docs/screenshots/app.png) | ![app critical](docs/screenshots/app-kritis.png) |

*Simulator screenshots with sample numbers.* Outer ring / top bar = 5-hour session, inner ring / bottom bar = weekly. Green under 70%, amber 70-89%, red 90%+; the clock icon shows when the limiting window resets. Dimmed with a small age ("46m") = data is more than 30 minutes old. Page 2 of the app shows the Claude/GPT quota through Antigravity and Claude's reset credits. Design notes: [docs/desain.md](docs/desain.md) (Indonesian).

## How it works

```
T3 Code (laptop) ──> pusher/ ──HTTPS PUT──> endpoint/ (Vercel + Upstash Redis) <──HTTPS GET── watch via phone
```

1. **`pusher/`** (Node 22+, no dependencies) reads T3 Code's cached limits (`~/.t3/caches/*.json`). If they are older than 3 minutes it asks the local T3 server to refresh them (at most once every 3 minutes), using a 5-minute read-only token that it revokes right away and never logs. It shrinks everything into a ~160-byte snapshot. Windows Task Scheduler runs it every minute; it only `PUT`s to the endpoint when the numbers change, plus a heartbeat every 10 minutes.
2. **`endpoint/`** (Vercel Function) keeps only the latest snapshot. Writing needs `PUSH_SECRET`; reading needs a separate `READ_TOKEN`. API contract: [endpoint/README.md](endpoint/README.md).
3. **`watch/`** (Monkey C) runs a background job every 5 minutes (the Connect IQ minimum) that fetches the snapshot through the phone and stores it. On top of that the glance fetches when it is shown (at most once a minute), and the app fetches as soon as it opens and whenever you press START, keeping the old numbers on screen with a small spinner while it loads. Usage math for the free tiers: `docs/kuota-layanan.md`.

Why the detour: the watch can only reach the internet through the phone and only over HTTPS, and glance/background code gets 64 KB of memory, so the payload has to be tiny. T3 has no official HTTP/MCP usage endpoint yet. Details: [docs/riset-t3-usage.md](docs/riset-t3-usage.md) (Indonesian).

## Requirements

- **T3 Code must be running.** On Windows, T3 Code has no tray icon. Closing its last window quits the app, and the local T3 server (a child process of the app) quits with it.
  - Source: the `window-all-closed` handler in the desktop bundle calls `app.quit` on non-macOS. This comes from reading T3 Nightly 0.1.17's code, not from a live test.
  - Once T3 is closed, `~/.t3/caches` stops updating and the pusher's refresh fails. The pusher keeps sending the last cached numbers, but only as a heartbeat every 10 minutes and with their original check time, so the watch dims them and shows their age once they are over 30 minutes old.
- **Task Scheduler** (`register-task.ps1`) runs the pusher only while you are signed in. It uses an `Interactive` logon, i.e. "Run only when user is logged on". A locked screen still counts as signed in, so it should keep running while the screen is locked, as long as Windows stays awake. That is how Windows logon sessions work and what users report; Microsoft's docs don't spell it out, and it hasn't been tested here. It does not run after you sign out, which matches T3, since that only runs while you are signed in anyway.
- **Sleep:** nothing runs while the laptop sleeps; the task does not wake the PC. `StartWhenAvailable` starts a missed run after you wake it, and the regular 1-minute trigger resumes. Meanwhile the watch keeps the last snapshot and marks it as old after 30 minutes. The phone needs Garmin Connect running with Bluetooth on (iOS: don't swipe Garmin Connect away).

## Setup (no secrets in this repo)

1. **Endpoint:** deploy `endpoint/` to Vercel and set `PUSH_SECRET`, `READ_TOKEN` and the Upstash Redis variables in the Vercel project (see its README).
2. **Pusher:** copy `pusher/.env.example` to `pusher/.env` (gitignored), fill in `PUSH_URL` and `PUSH_SECRET`, test with `node pusher/push.mjs --dry-run --verbose`, then `node pusher/push.mjs`. To run it every minute: `powershell -File pusher/scheduler/register-task.ps1`.
3. **Watch:** sideloaded apps get no settings page in Garmin Connect, so the endpoint URL and read token are compiled in from a gitignored file. Copy `watch/.env.example` to `watch/.env`, fill in `SNAPSHOT_URL`, `READ_TOKEN` and `CIQ_DEV_KEY` (your Connect IQ developer key, kept outside the repo), then run `node watch/build.mjs`. It generates `watch/source-local/Config.mc` (gitignored) and builds `watch/bin/AiUsage.prg`. Copy the `.prg` to `GARMIN/APPS` on the watch over USB. Don't share that `.prg`: the token is inside it.
4. **Try it in the simulator** without any endpoint: `node pusher/sample-snapshot.mjs`, `node pusher/dev-server.mjs`, then `node watch/build.mjs --run` with an empty `SNAPSHOT_URL` (the default config points at the local dev server). The simulator enforces HTTPS for fr165, so turn off *Settings > Use Device HTTPS Requirements* while testing locally.

## Adding a provider later

Right now only Claude and Antigravity/Gemini are supported.

Each provider has its own key in the snapshot (`c`, `g`), with the same shape: `k` (check time), `s` and `w` (`[percent, resetEpoch]` for the session and weekly windows), plus provider-specific extras.

To add one:
1. Add an entry to `PROVIDERS` in `pusher/push.mjs`: the snapshot key, the T3 provider instance id, and the window ids from `~/.t3/caches/<instance>.json`. The rest of the pusher is generic.
2. On the watch, read it with `Store.provider(snap, "<key>")`. All the gauge, number and reset helpers take that dictionary.
3. Give it a place on screen. The usual choice is its own page, since page 1 only has room for two gauges side by side.

## Notes

- Personal, sideloaded app; not on the Connect IQ Store.
- The Claude and Gemini logos are trademarks of Anthropic and Google, taken from their official icons; sources in [watch/resources/drawables/LOGOS.md](watch/resources/drawables/LOGOS.md). Re-check their brand terms before publishing anything that uses them.
- Not affiliated with Garmin, Anthropic, Google or T3 Code.

Made by Naufal Fahrozi.
