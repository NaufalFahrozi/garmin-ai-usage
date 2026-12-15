# AGENTS.md: t3-gauge

Instruksi proyek sekaligus serah terima antar thread/model (Claude & Gemini). Baca ini dulu sebelum kerja. **Repo ini publik** (github.com/NaufalFahrozi/t3-gauge): apa pun yang di-commit bisa dibaca siapa saja.

## Tujuan

**Nama: T3 Gauge** (dulu `garmin-ai-usage`, diganti 15 Des 2026 atas keputusan Nopal). Read-only: cuma menampilkan usage/limit, bukan remote control; app T3 lain untuk jam ini nanti dapat nama sendiri (`T3 <fungsi>`). Jangan tambahkan "Garmin" ke nama produk (merek Garmin; platform cukup dijelaskan di deskripsi/README).

Glance + app Connect IQ untuk **Garmin Forerunner 165 (non-music, device id `fr165`)** yang menampilkan usage/limit AI dari **T3 Code** di laptop: **Claude** (sesi 5 jam + mingguan + reset credit) dan **Antigravity/Gemini** (sesi 5 jam + mingguan, plus kuota Claude/GPT via Antigravity). Pemakaian pribadi (sideload), bukan untuk Connect IQ Store.

## Arsitektur

```
T3 Code (laptop) -> pusher/push.mjs -> endpoint/ (Vercel + Upstash Redis) -> HP (Garmin Connect) -> fr165
```

- `pusher/`: Node 22+ tanpa dependency, dipanggil tiap 1 menit. Baca `~/.t3/caches/{claudeAgent,antigravity}.json`; kalau `checkedAt` > 3 menit, refresh per provider (`server.refreshProviders {limitsOnly:true, instanceId}` + `server.getConfig` lewat WebSocket dengan token T3 jangka pendek `orchestration:read`, TTL 5m, nggak pernah di-print, selalu di-revoke) dengan backoff 3→6→12→24→30 menit (state tervalidasi di `pusher/out/state.json`); saat T3 tutup dicatat sebagai idle skip `t3-closed` tanpa error. Ringkas jadi snapshot ~175 byte. `--dry-run` tulis `pusher/out/snapshot.json`; mode normal `PUT` (dedupe key dengan reset dibulatkan ke 5 menit + heartbeat 10 menit, retry jaringan 1x; `--force` untuk paksa) ke `PUSH_URL` dengan `Authorization: Bearer PUSH_SECRET` (dari `pusher/.env`, di-gitignore).
- `pusher/dev-server.mjs`: sajikan `pusher/out/snapshot.json` di `http://127.0.0.1:8787/api/usage` untuk simulator. `pusher/sample-snapshot.mjs [--kritis] [--stale] [--laptop-off] [--t3-closed]`: tulis snapshot **contoh** (angka karangan) untuk simulator & screenshot.
- `pusher/scheduler/register-task.ps1`: daftar Task Scheduler tiap 1 menit (`conhost --headless`, log `pusher/out/pusher.log` dirotasi 1 MB). **Sudah didaftarkan** (15 Des 2026, izin Nopal; task `t3-gauge-pusher`, cuma saat login). Hapus: `pusher\scheduler\unregister-task.ps1`. Hitungan kuota Upstash/Vercel: `docs/kuota-layanan.md`.
- Telemetri (v0.3.3): jam kirim `X-T3G-Diag` (urut prioritas, anggaran 240 B; begitu satu pasangan nggak muat, sisanya dilewati, cuma `ec` yang menyusut 3→2→1) berisi counter fetch/latency/RAM + `wt` (jam tangan → skew `rx - wt`), `nk`/`nt` notif terakhir, `al`/`at`, `bs` skip BLE, `pv`/`ux` counter UI (modul app-only `UiStats`, di memori lalu key `"ui"` yang cuma ditulis app saat hide/`onStop`; glance tampil ditahan lalu ke key `"gs"`), `ec` top error, `fw`/`cq`. `/api/diag` menerjemahkannya (`lastNotif`, `ui`, `clockSkewSec`, ...). Pusher: `events.jsonl` (+ `issueMs`/`rpcMs`/`revokeMs`, `cacheAgeBy`) dan `history.jsonl` (baris tiap isi snapshot berubah); `node pusher/health.mjs [--history [jam]]`. Semua di `pusher/out/` (gitignored).
- `endpoint/`: Vercel Function `GET/POST/PUT /api/usage` (validasi ketat `v === 1` & `t` numerik pada `PUT`/`POST`, JSON `405` untuk `PATCH`/`DELETE`, prioritas token `GET`: `Authorization: Bearer` > `X-Read-Token` > `?t=`) dan `GET /api/diag` (`PUSH_SECRET`), berbagi satu klien Upstash Redis (`getDefaultRedis()`). **Live:** `https://t3-gauge.vercel.app/api/usage` (secret di `endpoint/.env.local`, sudah disalin ke `pusher/.env` dan `watch/.env`, semuanya gitignored). Project Vercel `t3-gauge` tersambung ke repo GitHub (Root Directory `endpoint`), jadi **setiap push ke `main` otomatis deploy production**; `vercel deploy` dari folder `endpoint/` gagal karena Root Directory. Domain lama `garmin-ai-usage.vercel.app` sudah dicabut (15 Des 2026, sekarang 404). Kontraknya di `endpoint/README.md`; ubah dengan hati-hati karena jam bergantung padanya.
- `watch/`: Monkey C, `type="watch-app"` + glance. Background temporal event tiap 5 menit -> skip web request jika BLE disconnected (`-104`), kalau terhubung `makeWebRequest` GET `Config.SNAPSHOT_URL` (header `Authorization: Bearer READ_TOKEN` + `X-T3G-Diag`) -> `Fetch.persist` tulis `Application.Storage` langsung dari background (API 3.2+, skip tulis ulang jika `t` & `rx` sama) -> `Alerts.mc` (background-only, bitmask `:dismissPrevious` per provider agar notif Claude & Gemini tidak saling hapus) -> tepat satu `Background.exit(null)` -> `onStorageChanged`/`onBackgroundData` gambar ulang. Selain itu glance request sendiri saat tampil (maks 1x/60 dtk, Storage `at`) dan app request saat dibuka (kecuali sukses < 10 dtk lalu atau balik dari Settings, Storage `ok`) + tiap START (spinner 200 ms memakai cache view, bukan baca Storage tiap frame). Helper format app dipisah ke `Fmt.mc` agar bytecode glance hemat. Gagal ambil data: snapshot lama tetap, error diabaikan hanya jika request mulai sebelum sukses terakhir (`:context`). `WatchUi` hanya dipanggil kalau proses punya UI (`_hasUi` di `T3GaugeApp`).
- Desain tampilan (putaran 5, setelah uji di jam asli Forerunner 165): glance = logo + bar sesi/mingguan (46 px) + persen permanen (`42%`, atau `93% ↻1h` mulai 70%, atau ikon jam + persen redup saat data lama); app hal 1 = dua gauge konsentris (cincin dalam 13 px, ujung busur bulat agar 1% terlihat) + `5h 42%` (38 px Bold) + `↻ 2h14m` + `7d 63%` (atau `7d 78% · 2d` >= 70%); hal 2 = detail Claude (bar `5-hour`/`Weekly` + jam reset lokal + `1 reset credit` & kedaluwarsanya); hal 3 = detail Gemini (bar `5-hour`/`Weekly` + `Claude & GPT in Antigravity` cuma kalau > 0%); footer (20 px) = spinner / ikon error + kata + umur / `Laptop off` vs `T3 closed` + umur; menu Settings di jam (tahan UP, `Settings.mc`) untuk toggle `Alerts` dan putar `Alert at` (80/90/95%). Notifikasi opsional dari background dengan 10 ikon 56x56 RGBA (`warn`/`crit`/`full`/`reset`/`resetw`, `automaticPalette="false" dithering="none" compress="true"` -> 16-bpp + alpha plane `flags=0x001f`, fallback 3 lapis), teks anti-basi berjam lokal, dan aksi START `"Open"` yang langsung membuka halaman detail provider terkait (`Notifications.registerForNotificationMessages` di foreground). Detail & alasan: `docs/desain.md`. Jangan ubah arah desain tanpa Nopal.
- Config jam: app sideload **nggak punya halaman setelan** di Garmin Connect (New Developer FAQ, lihat `docs/riset-connectiq.md` 5.1), jadi URL + READ_TOKEN dikompilasi: `watch/build.mjs` membaca `watch/.env` (gitignored) dan membuat `watch/source-local/Config.mc` + `watch/local.jungle` (gitignored). Default di repo (`watch/source-default/Config.mc`) = server lokal, tanpa token. Konstanta dipakai, bukan Properties, karena nilai Properties dari instalasi lama tetap tersimpan setelah update (terlihat di simulator). Jangan bagikan `.prg` hasil build dengan `.env` (token ada di dalamnya).

Format snapshot `v:1` (detik Unix UTC; `t` = waktu cek T3 terbaru di antara provider, bukan waktu kirim, supaya data dari T3 yang mati tetap terdeteksi basi; reset 0 = nggak diketahui; persen -1 = nggak ada; pusher menolak kirim kalau semua provider kosong):
`{"v":1,"t":..,"c":{"k":..,"s":[pct,reset],"w":[pct,reset],"r":credits,"x":creditExpiry},"g":{"k":..,"s":[..],"w":[..],"o":[pct3pSesi,pct3pMgg]}}`. Endpoint menambah `rx` dan `age` saat GET.

## Perintah

```bash
node pusher/push.mjs --dry-run --verbose        # snapshot asli ke pusher/out/ (di-gitignore)
node pusher/health.mjs                          # laporan kesehatan end-to-end (pusher + /api/diag + USB logs)
node pusher/sample-snapshot.mjs                 # snapshot contoh untuk simulator/screenshot
node pusher/dev-server.mjs                      # server lokal untuk simulator
# build watch: isi watch/.env (lihat .env.example; CIQ_DEV_KEY = developer key .der di LUAR repo)
node watch/build.mjs            # -> watch/bin/T3Gauge.prg (monkeyc -d fr165 -w -l 2; opsi --profile untuk -k)
node watch/build.mjs --run      # build + monkeydo ke simulator yang sudah terbuka (simulator.exe di folder bin SDK)
node watch/install.mjs          # sideload bin/T3Gauge.prg ke jam via MTP (opsi --build, --device "<nama>", --prg <path>)
node watch/logs.mjs             # tarik & ringkas CIQ_LOG.YAML / T3Gauge.TXT / ERR_LOG.txt via MTP (--enable / --disable)
```

SDK yang dipakai saat ini: Connect IQ SDK 9.2.0 (`%APPDATA%\Garmin\ConnectIQ\Sdks\connectiq-sdk-win-9.2.0-...`).

Simulator: fr165 menolak `http://` (`-1001 SECURE_CONNECTION_REQUIRED`). Untuk tes dengan dev-server lokal, set `UseHttpsRequirements=0` di `%APPDATA%\Garmin\ConnectIQ\simulator.ini` saat simulator tertutup (sama dengan menu Settings > Use Device HTTPS Requirements), lalu kembalikan. Simulator membuka app ini dalam mode glance dan START nggak masuk ke tampilan penuh; untuk cek tampilan penuh, build salinan tanpa `getGlanceView` di folder sementara.

## Fakta teknis yang sudah diverifikasi

Sumber: SDK 9.2.0 terpasang (`Devices/fr165/compiler.json` & `simulator.json`, docs bundel SDK yang sama dengan developer.garmin.com/connect-iq/api-docs) + tes di simulator.

- `fr165` = Forerunner 165, API level 5.2.0, layar bulat 390x390 AMOLED, 16 bit/piksel, tanpa palet tetap, mendukung alpha blending. Tipe app yang ada: watchApp (768 KB), glance (64 KB), background (64 KB), datafield, watchFace. **Nggak ada tipe `widget`**, jadi pakai watch-app + glance. (`compiler.json`)
- Area konten glance 261x124 px mulai x=110, area ikon sistem 50x50 (`simulator.json`). `dc.getWidth()` glance mencakup area di luar lingkaran layar, jadi teks rata kanan kepotong; glance memakai teks rata kiri yang rapat.
- `AppBase.getGlanceView` didukung di Forerunner 165, sejak API 3.1.0. https://developer.garmin.com/connect-iq/api-docs/Toybox/Application/AppBase.html
- Temporal event minimal 5 menit dari event terakhir. https://developer.garmin.com/connect-iq/api-docs/Toybox/Background.html
- `Background.exit` meneruskan data ke app yang jalan, atau menyimpannya sampai app jalan lagi. (halaman yang sama)
- `makeWebRequest` kode `-1001` = `SECURE_CONNECTION_REQUIRED` (wajib https). https://developer.garmin.com/connect-iq/api-docs/Toybox/Communications.html
- Bitmap boleh diberi `scope="glance"` (`bin/resources.xsd` SDK).
- Tes di simulator: build dengan config lokal (URL lain + token dummy) -> request sampai ke dev-server dengan header Authorization.
- Memori di simulator (v0.3.0, dengan `Diag.mc`): background ~14,8/60 KB, glance ~21,9/60 KB, app penuh ~33/764 KB.
- **Firmware menamai Storage & log app dari nama PRG saat PERTAMA dipasang (per UUID)**, dan menghapus `.prg` lewat MTP **tidak** meng-uninstall app (salinan terpasang tetap jalan). Karena itu setelah rename app sempat tetap memakai `DATA/AiUsage.DAT`. 16 Des 2026 app di-uninstall dari jam (Nopal: "Delete from device") lalu dipasang ulang: sekarang `DATA/T3Gauge.DAT` + `LOGS/T3Gauge.TXT` (println terbukti masuk). Uninstall bersih hanya lewat jam/Garmin Express, dan menghapus Storage (setelan + Diag). Update biasa (sideload ulang, UUID sama) mempertahankan Storage.
- T3: lihat `docs/riset-t3-usage.md` (nggak ada endpoint HTTP/MCP resmi untuk usage; data dari cache atau RPC WebSocket).
- Riset docs Connect IQ yang lebih lengkap: `docs/riset-connectiq.md`.

## Batasan (wajib)

- **Repo publik, jadi jangan commit secret atau data pribadi**: token T3, `PUSH_SECRET`, `READ_TOKEN`, URL ber-token, developer key Garmin (`*.der`), snapshot asli (`pusher/out/`), angka usage asli, path/username laptop. Dokumentasi & screenshot pakai `pusher/sample-snapshot.mjs`. Sebelum commit: `git status` + grep secret.
- **Jangan deploy, publish ke Connect IQ Store, atau mendaftarkan Task Scheduler tanpa izin Nopal.** Yang sudah diizinkan: repo GitHub publik ini dengan commit & push rutin, dan deploy `endpoint/` ke Vercel oleh thread endpoint.
- Logo Claude/Gemini di `watch/resources/drawables/` cuma dari aset resmi, sumbernya dicatat di `watch/resources/drawables/LOGOS.md`. Merek milik pemiliknya; cek ulang izinnya kalau suatu saat mau publish.
- Konfigurasi T3 Code read-only dari proyek ini. Token T3 cuma boleh scope `orchestration:read`, TTL pendek, revoke setelah dipakai, jangan pernah di-log.
- Author commit "Naufal Fahrozi" dengan email noreply GitHub (sudah diset di config repo ini), tanpa atribusi/co-author AI.
- Klaim teknis (device id, API level, memori, interval, perilaku `makeWebRequest`) harus dicek ke SDK/docs resmi, jangan dari ingatan; cantumkan sumber.

## Progres terakhir

**Keputusan Nopal:** fokus provider Claude + Antigravity (struktur tetap per-provider); sumber data T3 Code; endpoint Vercel + Upstash (live); repo publik + push rutin; logo resmi; teks UI Inggris minimal; visual-first (cincin + bar); hampir realtime; model Gemini cuma Neon/Hydrogen (bukan Carbon); halaman 2 lama dirombak bebas sesuai yang paling berguna; **`v0.4.0` (proyeksi kuota) ditunda** (desain selesai di thread desain).
**Diputuskan agent (mandat "urus pokoknya"):** ambang stale 30 menit; Task Scheduler cuma saat login; layout 3 halaman + menu Settings di jam (`Menu2` + Storage) + installer MTP `watch/install.mjs`; tunda Complications.

**14–15 Des 2026 — `v0.1.0` s.d. `v0.2.0` + rename ke T3 Gauge:**
- **`v0.1.0`:** riset T3, pusher (Task Scheduler tiap 1 m), endpoint Vercel + Upstash, watch Monkey C 4 ronde review, CI, MIT, dan sideload pertama ke Forerunner 165 asli (live HTTPS + START refresh sukses).
- **`v0.2.0` (putaran 5 + polish):** rombak app jadi 3 halaman (ringkasan + detail Claude/Gemini), glance permanen persen (`93% ↻1h` mulai 70%), menu Settings (`Alerts` & `Alert at` 80/90/95%), 10 ikon notif 85×85 (`dithering="none"`, fallback tanpa `:icon`), installer MTP `watch/install.mjs`, refresh 13 screenshot transparan + `hero.webp` 60 fps + SVG Dark/Light, unit test pusher + CI Node 24 (`checkout@v7`/`setup-node@v7`), rilis source-only `v0.2.0`.
- **Rename ke T3 Gauge (keputusan Nopal):** repo `t3-gauge`, app `T3 Gauge`, `T3Gauge*.mc`/`T3Gauge.prg` (`install.mjs` hapus `AiUsage.prg` lama), Vercel `t3-gauge.vercel.app` (domain lama dicabut), Redis `t3-gauge:latest`, Task Scheduler `t3-gauge-pusher`, folder `projects\t3-gauge`. UUID app tetap (setelan di jam terbawa). Diverifikasi live di jam asli.

**15 Des 2026 — `v0.3.0` diagnostics (commit `6beb728`, dirilis):** `Diag.mc` + header `X-T3G-Diag` (0 request ekstra, fallback 24 jam jika `-200`/`-102`), menu `Settings > Diagnostics`, `build.mjs --profile`, `watch/logs.mjs`; endpoint `GET /api/diag` (ring buffer Redis 200 entri); pusher `events.jsonl` + `health.mjs`. Lolos OTA di jam asli.

**15 Des 2026 — hardening `v0.3.1` (commit `6dad49f`, dirilis):** pusher (fail-fast WebSocket, `normalizeState`, jam mundur, refresh per provider + backoff 3→30 menit, idle skip `t3-closed`, dedupe reset 5 menit, retry PUT 1x); endpoint (validasi `v`/`t`, Redis client bersama, JSON 405, prioritas token); watch (`Alerts.mc` background-only + bitmask `:dismissPrevious`, `:context` start time, `-9003`, satu `Background.exit`, hemat flash/baterai, `Fmt.mc` glance 9,96→6,14 KB). OTA jam asli: peak RAM `bg 17.4 KB` / `glance 23.0 KB` / `app 37.7 KB`. **Keputusan Nopal:** `v0.4.0` (proyeksi kuota) ditunda.

**15–16 Des 2026 — redesign notifikasi `v0.3.2` (menunggu tes jam asli & rilis):**
- Berdasarkan foto notifikasi `v0.3.1` di Forerunner 165 asli (ikon 85×85 ter-crop keras ke 56×56 oleh firmware + kotak hitam memotong gradien hijau OS + copy countdown cepat basi & duplikat):
- **10 ikon 56×56 RGBA native (`make-notif-icons.py`, `drawables.xml`):** 1:1 slot detail `fr165`, tanpa flatten ke hitam, `automaticPalette="false" dithering="none" compress="true"` (`flags=0x001f` 16-bpp + alpha plane), `RING_W=6`, `LOGO=28`/`24`, `TRACK=#4A4A4A`, `crit=86%`.
- **Copy anti-basi & edge cases (`Alerts.mc`, `Fmt.mc`, `Diag.mc` `0.3.2`):** judul 2 baris (`Claude 5h · 93%` / `Resets 8:12 PM`), body 3 baris tanpa duplikasi & tanpa wrap (window penentu 1 baris untuk `Claude/GPT` & cadangan `7d >= 90%`), cegah `"Ready to use"` palsu setelah reset dini, fallback `"Waiting for update"` bila `pFresh < 0`.
- **Aksi START `"Open"` (`Alerts.mc`, `T3GaugeApp.mc`, `T3GaugeView.mc`):** fallback 3 lapis di `Alerts.post`, `registerForNotificationMessages` di foreground (0 B di background/glance) langsung melompat ke halaman detail Claude (hal 2) / Gemini (hal 3).
- Lolos uji simulator (background ~19,1/59,9 KB, glance ~24,6/59,9 KB, app ~38,8/763,6 KB), cross-review Hydrogen, build produksi 0 warning, dan disideload ke Forerunner 165.

- **Verifikasi OTA `v0.3.2` (16 Des 2026):** app di-uninstall dari jam lalu dipasang ulang bersih; `health.mjs` → `Watch: v0.3.2`, 13 ok / 0 err; `T3Gauge.TXT` terisi println. Rilis source-only `v0.3.2`. Belum dicek di jam asli: tampilan notifikasi baru + aksi `Open` (tunggu notif asli berikutnya).

**16 Des 2026 — `v0.3.3` telemetri & logger (branch `t3/enhanced-telemetry-logging`, belum di-merge/rilis):**
- Field header baru + ringkasan `/api/diag` + `history.jsonl` + rincian refresh + `health.mjs --history` (lihat Arsitektur & `CHANGELOG.md`). Menu Diagnostics + `Last alert` & `Usage`. Build stats: code bg 8,4→9,8 KB, glance 12,1→13,5 KB; memori simulator saat `recordFetch` bg 19,5→21,4 KB, glance 25,4→27,1 KB.
- Perbaikan review silang Gemini Neon (commit kedua): tanpa inversi prioritas header (`ec` menyusut, `fw` tiap request ke-12), counter UI ke key `"ui"` (nggak RMW `"dg"`), skip BLE 1 tulisan/tick, reset history lewat fase `[0,0]` & reset credit. Simulator setelahnya: bg 21,5 KB, glance ~26,9–27,2 KB; header counter besar 236 B dengan urutan benar.
- Simulator: START otomatis 50x → memori app saat `recordFetch` naik ~50 B/request hanya sampai ring buffer 16 event penuh (42.848 B), lalu datar; idle datar 40.432 B. Jadi kenaikan 38.984→40.104 B di jam asli = ring buffer, bukan bocor.

**Langkah berikutnya:** review & merge `v0.3.3`, cek di jam asli (header lolos tanpa `-200`/`-102`, `health.mjs` menampilkan skew/firmware/UI usage, notif terakhir sesuai notif asli), lalu rilis. `v0.4.0` (proyeksi kuota) ditunda sesuai keputusan Nopal.
