# Changelog

All notable changes to this project are listed here. Versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Watch
- Redesigned notifications: an 85x85 icon with the provider logo inside a ring (red at 90% and full at 100%, a green refresh arrow on reset, amber when the weekly limit is still high), a two-line title (`Claude · 93%` / `5h resets 1h19m`) and a body with the reset clock time, the weekly limit, credits or the Claude/GPT quota, and the other provider's session.

## [0.1.0] - 2026-12-15

First public release.

### Watch (Forerunner 165)
- Glance with a provider logo, thin session and weekly bars, and a right-hand slot for the percentage, the reset time (from 70%) or the data age.
- Full app with two concentric ring gauges per provider, `5h | 7d` numbers and an always-visible reset row.
- Page 2 with the Claude/GPT quota used through Antigravity and the remaining Claude reset credits.
- Near real-time refresh: on open, on START, when the glance is shown (at most once a minute) and from a 5-minute background job.
- Stale-data dimming after 30 minutes, short error labels, and optional two-line notifications at 90% and on reset.

### Pusher (laptop)
- Reads T3 Code's cached limits, refreshes them through the local server with a short-lived read-only token when they are older than 3 minutes, and pushes a ~160-byte snapshot only when it changes (plus a 10-minute heartbeat).
- Task Scheduler scripts to run it every minute while signed in.

### Endpoint (Vercel + Upstash Redis)
- `GET/PUT /api/usage` storing one snapshot, with separate write and read tokens.

### Known limits
- Tested in the Connect IQ simulator; first sideload to a real watch is in progress.
- The read token is compiled into the `.prg`, so builds are personal and no binary is attached to releases.

[0.1.0]: https://github.com/NaufalFahrozi/garmin-ai-usage/releases/tag/v0.1.0
