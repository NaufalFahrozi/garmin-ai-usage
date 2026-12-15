# AGENTS.md: t3-gauge

Instruksi proyek sekaligus serah terima antar thread/model (Claude & Gemini). Baca ini dulu sebelum kerja. **Repo ini publik** (github.com/NaufalFahrozi/t3-gauge): apa pun yang di-commit bisa dibaca siapa saja.

## Tujuan

**Nama: T3 Gauge** (dulu `garmin-ai-usage`, diganti 15 Des 2026 atas keputusan Nopal). Read-only: cuma menampilkan usage/limit, bukan remote control; app T3 lain untuk jam ini nanti dapat nama sendiri (`T3 <fungsi>`). Jangan tambahkan "Garmin" ke nama produk (merek Garmin; platform cukup dijelaskan di deskripsi/README).

Glance + app Connect IQ untuk **Garmin Forerunner 165 (non-music, device id `fr165`)** yang menampilkan usage/limit AI dari **T3 Code** di laptop: **Claude** (sesi 5 jam + mingguan + reset credit) dan **Antigravity/Gemini** (sesi 5 jam + mingguan, plus kuota Claude/GPT via Antigravity). Pemakaian pribadi (sideload), bukan untuk Connect IQ Store.

## Arsitektur

```
T3 Code (laptop) -> pusher/push.mjs -> endpoint/ (Vercel + Upstash Redis) -> HP (Garmin Connect) -> fr165
```

- `pusher/`: Node 22+ tanpa dependency, dipanggil tiap 1 menit. Baca `~/.t3/caches/{claudeAgent,antigravity}.json`; kalau `checkedAt` > 3 menit (dan refresh terakhir >= 3 menit lalu, state di `pusher/out/state.json`), minta token T3 jangka pendek (`orchestration:read`, TTL 5m, nggak pernah di-print, selalu di-revoke) lalu `server.refreshProviders {limitsOnly:true}` + `server.getConfig` lewat WebSocket. Ringkas jadi snapshot ~175 byte. `--dry-run` tulis `pusher/out/snapshot.json`; mode normal `PUT` (hanya kalau angka berubah atau heartbeat 10 menit; `--force` untuk paksa) ke `PUSH_URL` dengan `Authorization: Bearer PUSH_SECRET` (dari `pusher/.env`, di-gitignore).
- `pusher/dev-server.mjs`: sajikan `pusher/out/snapshot.json` di `http://127.0.0.1:8787/api/usage` untuk simulator. `pusher/sample-snapshot.mjs [--kritis] [--stale] [--laptop-off] [--t3-closed]`: tulis snapshot **contoh** (angka karangan) untuk simulator & screenshot.
- `pusher/scheduler/register-task.ps1`: daftar Task Scheduler tiap 1 menit (`conhost --headless`, log `pusher/out/pusher.log` dirotasi 1 MB). **Sudah didaftarkan** (15 Des 2026, izin Nopal; task `t3-gauge-pusher`, cuma saat login). Hapus: `pusher\scheduler\unregister-task.ps1`. Hitungan kuota Upstash/Vercel: `docs/kuota-layanan.md`.
- `endpoint/`: Vercel Function `GET/POST/PUT /api/usage`, simpan 1 snapshot di Upstash Redis. **Live:** `https://t3-gauge.vercel.app/api/usage` (secret di `endpoint/.env.local`, sudah disalin ke `pusher/.env` dan `watch/.env`, semuanya gitignored). Project Vercel `t3-gauge` tersambung ke repo GitHub (Root Directory `endpoint`), jadi **setiap push ke `main` otomatis deploy production**; `vercel deploy` dari folder `endpoint/` gagal karena Root Directory. Domain lama `garmin-ai-usage.vercel.app` sudah dicabut (15 Des 2026, sekarang 404). Kontraknya di `endpoint/README.md`; ubah dengan hati-hati karena jam bergantung padanya.
- `watch/`: Monkey C, `type="watch-app"` + glance. Background temporal event tiap 5 menit -> `makeWebRequest` GET `Config.SNAPSHOT_URL` (header `Authorization: Bearer READ_TOKEN`) -> `Fetch.persist` tulis `Application.Storage` langsung dari background (API 3.2+) -> `Background.exit(null)` -> `onStorageChanged`/`onBackgroundData` gambar ulang. Selain itu glance request sendiri saat tampil (maks 1x/60 dtk, Storage `at`) dan app request saat dibuka (kecuali sukses < 10 dtk lalu, Storage `ok`) + tiap START (spinner kecil selama loading). Gagal ambil data: snapshot lama tetap, cuma kode error (`err`) yang dicatat. `WatchUi` hanya dipanggil kalau proses punya UI (`_hasUi` di `T3GaugeApp`): `onStorageChanged` juga terpanggil di proses background dan dulu crash di sana.
- Desain tampilan (putaran 5, setelah uji di jam asli Forerunner 165): glance = logo + bar sesi/mingguan (46 px) + persen permanen (`42%`, atau `93% ↻1h` mulai 70%, atau ikon jam + persen redup saat data lama); app hal 1 = dua gauge konsentris (cincin dalam 13 px, ujung busur bulat agar 1% terlihat) + `5h 42%` (38 px Bold) + `↻ 2h14m` + `7d 63%` (atau `7d 78% · 2d` >= 70%); hal 2 = detail Claude (bar `5-hour`/`Weekly` + jam reset lokal + `1 reset credit` & kedaluwarsanya); hal 3 = detail Gemini (bar `5-hour`/`Weekly` + `Claude & GPT in Antigravity` cuma kalau > 0%); footer (20 px) = spinner / ikon error + kata + umur / `Laptop off` vs `T3 closed` + umur; menu Settings di jam (tahan UP, `Settings.mc`) untuk toggle `Alerts` dan putar `Alert at` (80/90/95%). Notifikasi opsional dari background dengan 10 ikon 85x85 (`warn`/`crit`/`full`/`reset`/`resetw`, `dithering="none"`, fallback otomatis tanpa `:icon`). Detail & alasan: `docs/desain.md`. Jangan ubah arah desain tanpa Nopal.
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

**14–15 Des 2026 (ringkasan awal):**
- Riset T3, `pusher/` (tiap 1 menit via Task Scheduler `t3-gauge-pusher`, refresh T3 maks 3 menit, heartbeat 10 menit), `endpoint/` live di Vercel + Upstash (`https://t3-gauge.vercel.app/api/usage`), `watch/` Monkey C (desain visual-first 4 ronde review), repo publik + CI + LICENSE MIT + release `v0.1.0`: selesai.
- Sideload pertama ke **jam asli Forerunner 165** berhasil: HTTPS live data sampai ke jam, glance tampil, dan tombol START di halaman 1 terbukti me-refresh data.
- Desain ulang notifikasi (thread "Garmin Claude Notification", commit `b4d3475`): ikon 85x85 logo + cincin, judul dua baris, body ringkasan.

**Keputusan Nopal:** fokus provider Claude + Antigravity saja (struktur tetap per-provider); sumber data = T3 Code; endpoint = Vercel + Upstash (live); repo publik dengan push rutin; logo provider resmi; teks UI Inggris minimal; tampilan visual-first (cincin + bar); hampir realtime; model Gemini cuma Neon/Hydrogen (bukan Carbon); halaman 2 lama dianggap membingungkan dan diminta dirombak/dihapus bebas sesuai yang paling berguna.
**Diputuskan agent atas mandat Nopal ("urus pokoknya"):** ambang data lama tetap 30 menit; Task Scheduler cuma saat login; rombak jadi 3 halaman (ringkasan + detail Claude + detail Gemini), tambah menu Settings di jam (Menu2 + Storage), tambah installer MTP `watch/install.mjs`, tunda Complications (watch face bawaan Garmin tidak baca CIQ complications dan butuh aset SVG terpisah).

**15 Des 2026, putaran 5 — rombak UI, menu setelan, hardening notifikasi, dan installer MTP (thread "orchestrator perbaikan & fitur v1", Claude + Gemini Neon):**
- **Rombak app 3 halaman (`T3GaugeView.mc`, `Store.mc`, `pusher/push.mjs`):**
  - Hal 1: font lebih besar (5h 38 px Bold), cincin dalam 13 px + rounded cap `(w - 1) / 2` supaya 1% tampak sebagai titik, `7d` >= 70% ikut reset ringkas 1 satuan (`7d 78% · 2d`), footer 20 px bedakan `Laptop off` vs `T3 closed` (pakai durasi singkat saat ada prefix agar tidak terpotong layar bulat).
  - Hal 2 (Claude) & Hal 3 (Gemini): blok `5-hour` & `Weekly` berlabel dengan jam reset absolut lokal (`Resets 4:34 AM · in 2h13m`), reset credit Claude + penjelasan & kedaluwarsa (`x` baru dari pusher), dan `Claude & GPT in Antigravity` cuma tampil jika pernah dipakai (> 0%).
- **Glance (`T3GaugeGlanceView.mc`):** persen selalu tampil (30 px Bold), reset ditambahkan di sebelahnya mulai 70% (`93% ↻1h`), bar dirapatkan ke 46 px sehingga kasus terlebar `100% ↻59m` lolos di simulator tanpa kepotong bezel. Stale = ikon jam + persen redup.
- **Menu Settings di jam (`Settings.mc`, tahan UP):** `Menu2` untuk toggle `Alerts` (mematikan toggle ikut hapus jejak `"al"` agar tidak memicu notif reset basi nanti) dan putar `Alert at` (`80%`/`90%`/`95%`). Diverifikasi penuh di simulator (toggle ON/OFF, 90→95→80, BACK).
- **Hardening notifikasi (`Fetch.mc`, `T3GaugeServiceDelegate.mc`, `make-notif-icons.py`, `drawables.xml`):** menerapkan seluruh 10 poin review Neon dari thread notifikasi + varian ikon `warn` amber 82% untuk ambang 80%, kepala panah reset diperbaiki + logo 36 px agar celahnya lega, `dithering="none"`, `showNotif` fallback otomatis tanpa `:icon`, perbaikan persen basi saat reset, `otherText` cek expired, deduplikasi reset `0` vs valid, dan `Fetch.persist` return boolean. Kompilasi `-w -l 2` nol warning.
- **Installer MTP (`watch/install.mjs`):** di-merge dari delegasi `t3/watch-mtp-install-script` + hardening (`CopyHere` flag `0x414`, `-STA`, filter non-folder, BOM UTF-8, ikut cek sintaks CI `watch/*.mjs`).
- **`watch/bin/T3Gauge.prg`** sudah dibuild ulang dengan URL + token asli dari `watch/.env` (gitignored, jangan dibagikan).

**15 Des 2026 — polish README, repo hygiene, CI, & rilis `v0.2.0`:**
- 13 screenshot tampilan aktif `docs/screenshots/` v1 di-refresh dari simulator Connect IQ dengan alpha transparan `500×750` bebas halo; 4 file arsip ronde 4 tetap disimpan untuk `docs/desain.md`.
- `docs/media/rings.gif` diganti `docs/media/hero.webp` (540 frame @ 60 fps RGBA, ~0.82 MB) + SVG adaptif Dark/Light (`architecture-{dark,light}.svg` beranimasi CSS + `dial-anatomy-{dark,light}.svg`).
- `README.md` dirombak (tanpa caption hero, 2 tabel 4 kolom, anatomi dial, kontrol `<kbd>`, setup + `watch/install.mjs`). Repo hygiene: `.gitattributes`, `.gitignore` (`__pycache__`), CI `actions/checkout@v7` & `setup-node@v7` + unit test `pusher/push.test.mjs` + `--help` di semua skrip CLI. Setelan GitHub: `homepage` 404 dikosongkan, `has_projects` dimatikan, `delete_branch_on_merge` + Dependabot security updates + PVR aktif. Rilis source-only **`v0.2.0`** dipublikasikan; `watch/bin/T3Gauge.prg` build asli tidak disentuh.

**15 Des 2026 — ganti nama jadi T3 Gauge (keputusan Nopal, dieksekusi agent):** repo GitHub `t3-gauge` (URL lama redirect 301), deskripsi baru + homepage 404 dikosongkan; nama app di jam `T3 Gauge`; `watch/source/T3Gauge*.mc`, output `T3Gauge.prg`; `watch/install.mjs` ikut menghapus `AiUsage.prg` lama (UUID sama, jadi jangan sampai terpasang dobel); project Vercel `t3-gauge` + domain `t3-gauge.vercel.app`; key Redis `t3-gauge:latest`; label token pusher & Task Scheduler `t3-gauge-pusher`; folder lokal pindah ke `projects\t3-gauge` (disalin lalu diverifikasi identik, Task Scheduler didaftarkan ulang dari folder baru, proyek T3 diganti nama + path; folder lama dibersihkan). `.prg` baru sudah dites di simulator: background job mengambil data asli dari domain baru. **Tetap:** UUID app (setelan di jam ikut terbawa) dan riwayat git/rilis lama. Sudah dipasang ke jam asli lewat `watch/install.mjs`: glance + hal 1–3 tampil dengan data live dari domain baru (foto Nopal), lalu domain lama dicabut. Catatan: `.prg` menyimpan path folder build sebagai info debug, jadi build ulang setelah pindah folder.

**15 Des 2026 — diagnostics, telemetry & logging (`v0.3.0`, thread "T3 Gauge: diagnostics & logging v0.3.0"):**
- **Watch (`Diag.mc`, `Fetch.mc`, `Settings.mc`, `build.mjs`, `logs.mjs`):** diagnostik ringan di Storage key `"dg"` (< 2 KB, counter fetch, latency, peak RAM per proses, baterai live, error terakhir, ring buffer 16 event, `System.println`); header piggyback `X-T3G-Diag` pada `GET /api/usage` (0 request ekstra, fallback otomatis 24 jam jika ditolak `-200`/`-102`); menu `Settings > Diagnostics` di jam; `build.mjs --profile` (`monkeyc -k`); skrip MTP `watch/logs.mjs [--enable|--disable]` (tarik ke `watch/out/logs/`, gitignored).
- **Endpoint (`lib/diag.ts`, `api/diag.ts`, `lib/store.ts`, `lib/handler.ts`, `test/diag.test.ts`):** parser ketat `X-T3G-Diag` (<= 256 B), tulis Redis pipeline `LPUSH`/`LTRIM 0 199` ke `t3-gauge:diag:watch` dengan bounded wait 250 ms (tidak menghambat jam & tidak di-await jika snapshot gagal), route `GET /api/diag` (`PUSH_SECRET` only).
- **Pusher (`push.mjs`, `health.mjs`, `health.test.mjs`):** structured JSONL `pusher/out/events.jsonl` + counter di `state.json` (skip `--dry-run`, read-merge-write), CLI `node pusher/health.mjs` end-to-end (pusher + `/api/diag` + USB logs terfilter T3 Gauge + `.BAK` + `ERR_LOG.txt`). CI & `docs/kuota-layanan.md` diperbarui.
- **Verifikasi nyata & rilis `v0.3.0`:** disideload ke Forerunner 165 asli (`233.356` B) + `T3Gauge.TXT` diaktifkan; bukti over-the-air lewat Garmin Connect Mobile di `node pusher/health.mjs` → `Watch: v0.3.0, last seen 28s ago`, sumber `bg 1` & `app 2`, `0 err`, peak memory `bg 15.1 KB` & `app 34.6 KB` (`X-T3G-Diag` lolos tanpa fallback). Rilis GitHub source-only **`v0.3.0`** terbit pada commit `6beb728`.

**Langkah berikutnya:** batch hardening v0.3.1 (dikerjakan orkestrator) lalu proyeksi laju v0.4.0.
