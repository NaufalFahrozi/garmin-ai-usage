# AGENTS.md: garmin-ai-usage

Instruksi proyek sekaligus serah terima antar thread/model (Claude & Gemini). Baca ini dulu sebelum kerja. **Repo ini publik** (github.com/NaufalFahrozi/garmin-ai-usage): apa pun yang di-commit bisa dibaca siapa saja.

## Tujuan

Glance + app Connect IQ untuk **Garmin Forerunner 165 (non-music, device id `fr165`)** yang menampilkan usage/limit AI dari **T3 Code** di laptop: **Claude** (sesi 5 jam + mingguan + reset credit) dan **Antigravity/Gemini** (sesi 5 jam + mingguan, plus kuota Claude/GPT via Antigravity). Pemakaian pribadi (sideload), bukan untuk Connect IQ Store.

## Arsitektur

```
T3 Code (laptop) -> pusher/push.mjs -> endpoint/ (Vercel + Upstash Redis) -> HP (Garmin Connect) -> fr165
```

- `pusher/`: Node 22+ tanpa dependency, dipanggil tiap 1 menit. Baca `~/.t3/caches/{claudeAgent,antigravity}.json`; kalau `checkedAt` > 3 menit (dan refresh terakhir >= 3 menit lalu, state di `pusher/out/state.json`), minta token T3 jangka pendek (`orchestration:read`, TTL 5m, nggak pernah di-print, selalu di-revoke) lalu `server.refreshProviders {limitsOnly:true}` + `server.getConfig` lewat WebSocket. Ringkas jadi snapshot ~160 byte. `--dry-run` tulis `pusher/out/snapshot.json`; mode normal `PUT` (hanya kalau angka berubah atau heartbeat 10 menit; `--force` untuk paksa) ke `PUSH_URL` dengan `Authorization: Bearer PUSH_SECRET` (dari `pusher/.env`, di-gitignore).
- `pusher/dev-server.mjs`: sajikan `pusher/out/snapshot.json` di `http://127.0.0.1:8787/api/usage` untuk simulator. `pusher/sample-snapshot.mjs [--stale]`: tulis snapshot **contoh** (angka karangan) untuk simulator & screenshot.
- `pusher/scheduler/register-task.ps1`: daftar Task Scheduler tiap 1 menit (`conhost --headless`, log `pusher/out/pusher.log` dirotasi 1 MB). **Sudah didaftarkan** (15 Des 2026, izin Nopal; task `garmin-ai-usage-pusher`, cuma saat login). Hapus: `pusher\scheduler\unregister-task.ps1`. Hitungan kuota Upstash/Vercel: `docs/kuota-layanan.md`.
- `endpoint/`: Vercel Function `GET/POST/PUT /api/usage`, simpan 1 snapshot di Upstash Redis. **Live:** `https://garmin-ai-usage.vercel.app/api/usage` (secret di `endpoint/.env.local`, sudah disalin ke `pusher/.env` dan `watch/.env`, semuanya gitignored). **Dipegang thread "Garmin AI usage: endpoint Vercel (Neon)"**; kontraknya di `endpoint/README.md`. Thread lain jangan mengubahnya.
- `watch/`: Monkey C, `type="watch-app"` + glance. Background temporal event tiap 5 menit -> `makeWebRequest` GET `Config.SNAPSHOT_URL` (header `Authorization: Bearer READ_TOKEN`) -> `Fetch.persist` tulis `Application.Storage` langsung dari background (API 3.2+) -> `Background.exit(null)` -> `onStorageChanged`/`onBackgroundData` gambar ulang. Selain itu glance request sendiri saat tampil (maks 1x/60 dtk, Storage `at`) dan app request saat dibuka (kecuali sukses < 10 dtk lalu, Storage `ok`) + tiap START (spinner kecil selama loading). Gagal ambil data: snapshot lama tetap, cuma kode error (`err`) yang dicatat. `WatchUi` hanya dipanggil kalau proses punya UI (`_hasUi` di `AiUsageApp`): `onStorageChanged` juga terpanggil di proses background dan dulu crash di sana.
- Desain tampilan (final ronde 3, review Gemini Neon + Claude Sonnet; arahan Nopal: cincin dipertahankan, info lengkap tapi proporsional, teks Inggris pendek): glance = logo + bar sesi/mingguan + slot kanan (persen / ikon reset + waktu kalau >= 70% / ikon jam + umur kalau lama); app hal 1 = dua gauge konsentris + `5h 42% | 7d 63%` (vector font Roboto Condensed) + baris reset `↻ 2h14m | 3d` yang selalu tampil; hal 2 = `Claude · GPT` via Antigravity + `1 reset credit`; footer = spinner / ikon error + kata + umur / jam + `45m ago`. Notifikasi opsional (NOTIFY) saat 5h >= 90% dan saat reset, dari background. Detail & alasan: `docs/desain.md`. Jangan ubah arah desain tanpa Nopal.
- Config jam: app sideload **nggak punya halaman setelan** di Garmin Connect (New Developer FAQ, lihat `docs/riset-connectiq.md` 5.1), jadi URL + READ_TOKEN dikompilasi: `watch/build.mjs` membaca `watch/.env` (gitignored) dan membuat `watch/source-local/Config.mc` + `watch/local.jungle` (gitignored). Default di repo (`watch/source-default/Config.mc`) = server lokal, tanpa token. Konstanta dipakai, bukan Properties, karena nilai Properties dari instalasi lama tetap tersimpan setelah update (terlihat di simulator). Jangan bagikan `.prg` hasil build dengan `.env` (token ada di dalamnya).

Format snapshot `v:1` (detik Unix UTC; `t` = waktu cek T3 terbaru di antara provider, bukan waktu kirim, supaya data dari T3 yang mati tetap terdeteksi basi; reset 0 = nggak diketahui; persen -1 = nggak ada; pusher menolak kirim kalau semua provider kosong):
`{"v":1,"t":..,"c":{"k":..,"s":[pct,reset],"w":[pct,reset],"r":credits},"g":{"k":..,"s":[..],"w":[..],"o":[pct3pSesi,pct3pMgg]}}`. Endpoint menambah `rx` dan `age` saat GET.

## Perintah

```bash
node pusher/push.mjs --dry-run --verbose        # snapshot asli ke pusher/out/ (di-gitignore)
node pusher/sample-snapshot.mjs                 # snapshot contoh untuk simulator/screenshot
node pusher/dev-server.mjs                      # server lokal untuk simulator
# build watch: isi watch/.env (lihat .env.example; CIQ_DEV_KEY = developer key .der di LUAR repo)
node watch/build.mjs            # -> watch/bin/AiUsage.prg (monkeyc -d fr165 -w -l 2)
node watch/build.mjs --run      # build + monkeydo ke simulator yang sudah terbuka (simulator.exe di folder bin SDK)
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
- Memori di simulator: glance ~9,3/59,9 KB, app penuh ~11,8/763,6 KB.
- T3: lihat `docs/riset-t3-usage.md` (nggak ada endpoint HTTP/MCP resmi untuk usage; data dari cache atau RPC WebSocket).
- Riset docs Connect IQ yang lebih lengkap (thread Gemini): `docs/riset-connectiq.md` kalau sudah ada.

## Batasan (wajib)

- **Repo publik, jadi jangan commit secret atau data pribadi**: token T3, `PUSH_SECRET`, `READ_TOKEN`, URL ber-token, developer key Garmin (`*.der`), snapshot asli (`pusher/out/`), angka usage asli, path/username laptop. Dokumentasi & screenshot pakai `pusher/sample-snapshot.mjs`. Sebelum commit: `git status` + grep secret.
- **Jangan deploy, publish ke Connect IQ Store, atau mendaftarkan Task Scheduler tanpa izin Nopal.** Yang sudah diizinkan: repo GitHub publik ini dengan commit & push rutin, dan deploy `endpoint/` ke Vercel oleh thread endpoint.
- Logo Claude/Gemini di `watch/resources/drawables/` cuma dari aset resmi, sumbernya dicatat di `watch/resources/drawables/LOGOS.md`. Merek milik pemiliknya; cek ulang izinnya kalau suatu saat mau publish.
- Konfigurasi T3 Code read-only dari proyek ini. Token T3 cuma boleh scope `orchestration:read`, TTL pendek, revoke setelah dipakai, jangan pernah di-log.
- Author commit "Naufal Fahrozi" dengan email noreply GitHub (sudah diset di config repo ini), tanpa atribusi/co-author AI.
- Klaim teknis (device id, API level, memori, interval, perilaku `makeWebRequest`) harus dicek ke SDK/docs resmi, jangan dari ingatan; cantumkan sumber.

## Progres terakhir

**14 Des 2026, Claude (thread "riset data usage T3"):**
- Riset T3, `pusher/`, `watch/`, desain visual-first (2 ronde review Gemini Neon + Claude Sonnet), repo publik: selesai, detail di commit & `docs/`. History dibersihkan dari data asli sebelum push pertama.
- Hampir realtime (permintaan Nopal): pusher tiap 1 menit (refresh T3 maks tiap 3 menit, kirim hanya kalau berubah + heartbeat 10 menit); glance request saat tampil (maks 1x/menit; docs resmi Glances membolehkan web request di glance); app request saat dibuka + START dengan spinner. Background tetap 5 menit. Kuota: worst case ~56K command/bulan (~11% Upstash free). Dites di simulator: glance request + throttle 60 dtk, spinner + START (`docs/screenshots/app-loading.png`), dan bug crash `onStorageChanged` di background ketemu & diperbaiki.
- Endpoint live (thread Neon). `pusher/.env` & `watch/.env` diisi dari `endpoint/.env.local`. Dites: `node pusher/push.mjs` -> PUT 200 dengan data asli, run kedua dilewati (angka sama), GET pakai READ_TOKEN -> 200; watch dibuild dengan URL asli dan glance di simulator menampilkan data asli via HTTPS. **Belum dites di jam asli.**

- Desain ronde 3: angka dikecilkan (5h Bold 26 px, week 22 px, label mini 5h/7d), baris reset selalu tampil, umur `45m ago`, halaman 2 diberi label, ikon error, notifikasi background (dites di simulator). Font custom Barlow diuji tapi nggak dipakai (reviewer terbelah, aturan Nopal: font bawaan). Ronde 4 (review skenario pengguna): kedua reviewer menyatakan layak final setelah perbaikan notifikasi (judul dua baris dengan waktu reset), halaman 2 (`1 reset credit` + pemisah), dan label 18 px; semuanya sudah diterapkan. README publik bahasa Inggris (GIF dari frame simulator asli, diagram mermaid, badges, requirements, setup, cara nambah provider) direview Gemini Neon dan sudah diperbaiki; screenshot docs berlatar transparan. `watch/bin/AiUsage.prg` sudah dibuild dengan URL + token asli (jangan dibagikan). README punya bagian Requirements (T3 harus jalan, Task Scheduler cuma saat login, sleep) dan cara nambah provider.

**Keputusan Nopal:** fokus provider Claude + Antigravity saja (struktur tetap per-provider); sumber data = T3 Code; endpoint = Vercel + Upstash (live); repo publik dengan push rutin; logo provider resmi; teks UI Inggris minimal; tampilan visual-first (cincin + bar); hampir realtime (pusher 1 menit, refresh saat dibuka/START, background 5 menit); model Gemini cuma Neon/Hydrogen (bukan Carbon).
**Diputuskan Claude atas mandat Nopal ("atur semuanya"):** ambang data lama tetap 30 menit (heartbeat pusher 10 menit + background jam 5 menit bikin umur data normal sampai ~15 menit, jadi ambang lebih kecil bakal salah tandai); Task Scheduler cuma saat login (T3 juga cuma jalan saat login).

**15 Des 2026:** Task Scheduler didaftarkan dan run pertama terkirim (HTTP 200). Review kode final (Gemini Neon) menemukan bug notifikasi (alert palsu saat persen -1, notifikasi Claude terhapus notifikasi Gemini, potensi spam karena waktu reset bergeser), race Storage antar proses, umur dari `k`/`t` = 0, teks durasi yang bisa terpotong layar bulat, cache T3 valid tertimpa hasil refresh gagal, rotasi log yang gagal saat file terkunci; semuanya diperbaiki dan dites ulang di simulator (notifikasi, app genting, glance data lama). Timeout pusher diperketat (terburuk ~125 dtk, di bawah batas task 3 menit).

**15 Des 2026 (lanjutan):** `AiUsage.prg` dibuild ulang dan disalin ke jam asli lewat MTP (FR165 tampil sebagai perangkat portabel, bukan drive; salin pakai `Shell.Application` ke `Internal Storage/GARMIN/Apps`). Repo dirapikan atas permintaan Nopal: LICENSE MIT (logo dikecualikan, dijelaskan di README), CI GitHub Actions (typecheck + test endpoint, cek sintaks + sample snapshot), CHANGELOG, SECURITY (private vulnerability reporting aktif), template issue, `.editorconfig`, topics, link homepage `vercel.app` dihapus dari About (root-nya memang 404, project Vercel cuma punya `/api/usage`). Release `v0.1.0` (source saja, tanpa `.prg` karena token ada di dalamnya).

**15 Des 2026, notifikasi didesain ulang (thread "Garmin Claude Notification", Claude + brainstorm Gemini Neon high):** Nopal bilang notifikasi jelek. Sekarang ikon 85x85 logo provider di dalam cincin (merah 92%/penuh, panah refresh hijau/kuning saat reset; `watch/tools/make-notif-icons.py`, logo hi-res diunduh dari sumber di `LOGOS.md`), judul dua baris, dan body ringkasan (jam reset, 7d, credit/kuota AG, provider satunya). Dites di simulator dengan notifikasi yang dipicu dari app; jalur background dengan ikon baru **belum dikonfirmasi** (temporal event simulator nggak terpicu saat ditunggu; kompilasi tanpa warning, notifikasi teks dari background sudah terbukti sebelumnya). Detail: `docs/desain.md` bagian Notifikasi. **Belum dicek di jam asli**; `.prg` perlu dibuild ulang dan disalin lagi.

**Langkah berikutnya (Nopal):** cabut USB, tambahkan glance AI Usage di daftar glance jam, lalu cek glance, refresh saat dibuka, background, notifikasi dua baris, keterbacaan label 18 px, dan kecerahan. Kalau lolos, ubah README/CHANGELOG ("only tested in the simulator") dan pertimbangkan rilis v1.0.0.
