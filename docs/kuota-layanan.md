# Kuota layanan: Upstash + Vercel

Hitungan pemakaian per bulan setelah sistemnya dibuat "hampir realtime": pusher jalan tiap 1 menit, jam tetap ambil data di background tiap 5 menit, ditambah request saat glance tampil dan saat app dibuka atau START ditekan.

## Berapa command per request

Satu request ke endpoint = 1 command Redis = 1 invocation Vercel Function:

- `GET /api/usage` → `store.get()` → satu `GET` Redis (`endpoint/lib/handler.ts`, `endpoint/lib/store.ts`)
- `PUT /api/usage` → `store.set()` → satu `SET` Redis

Request yang ditolak (401/413) nggak menyentuh Redis, tapi tetap dihitung sebagai invocation.

## Frekuensi

| Sumber | Aturan | Batas atas |
|---|---|---|
| Pusher (laptop) | Dicek tiap 1 menit. PUT hanya kalau angka berubah, atau heartbeat tiap 10 menit (`HEARTBEAT_SEC`) | 1 per menit |
| Refresh T3 (bukan ke endpoint) | Hanya kalau cache T3 > 3 menit (`MAX_CACHE_AGE_SEC`), maksimal sekali per 3 menit (`REFRESH_COOLDOWN_SEC`) | 1 per 3 menit |
| Background jam | Temporal event 5 menit (minimum Connect IQ) | 1 per 5 menit |
| Glance | Saat tampil, maksimal sekali per 60 detik (`Fetch.GLANCE_MIN_SEC`) | 1 per menit selama dilihat |
| App penuh | Saat dibuka (kecuali baru sukses < 10 detik) + tiap tekan START | sesuai pemakaian |

T3 sendiri juga memperbarui cache limit tanpa disuruh. Waktu dicek, umur cache berkisar 40 detik sampai 4,5 menit, jadi refresh dari pusher cuma menambal saat T3 sedang diam. Batas rate limit penyedia untuk endpoint usage nggak terdokumentasi resmi. Karena itu kupilih jeda 3 menit, ujung yang aman dari rentang 2–3 menit.

## Hitungan per bulan (30 hari = 43.200 menit)

| Pos | Worst case (24/7) | Perkiraan realistis |
|---|---:|---:|
| PUT pusher | 43.200 (angka berubah tiap menit, laptop nyala terus) | ~10.000 (laptop nyala ~12 jam/hari, heartbeat 10 menit + perubahan saat dipakai) |
| GET background | 8.640 | 8.640 |
| GET glance | ~3.000 (100x lihat/hari) | ~1.500 |
| GET app + START | ~1.500 (50x/hari) | ~600 |
| **Total** | **~56.300** | **~20.700** |

- **Upstash free tier: 500.000 command per bulan**, tanpa batas harian. Worst case terpakai ~11%, yang realistis ~4%. Bandwidth: ~200 byte x 56 ribu ≈ 11 MB dari jatah 10 GB.
- **Vercel Hobby:** docs saat ini menulis 1.000.000 invocation per bulan. Ada halaman lama dan laporan komunitas yang menyebut 100.000. Pakai angka terkecil pun, worst case cuma ~56% dan yang realistis ~21%.

## Sumber (dicek 14 Des 2026)

- Upstash billing & free tier: https://upstash.com/docs/redis/overall/billing, https://upstash.com/pricing/redis
- Vercel Hobby & function invocations: https://vercel.com/docs/plans/hobby, https://vercel.com/docs/pricing/serverless-functions; selisih 1M vs 100K: https://community.vercel.com/t/vercel-hobby-plan-function-invocation-limit-discrepancy-1-million-vs-100k-notification/32767
- Temporal event minimum 5 menit: https://developer.garmin.com/connect-iq/api-docs/Toybox/Background.html
- Glance boleh request web: SDK docs Core Topics > Glances ("Most functionality supported in Widget is still supported when running as a Glance, such as accessing application storage and making web requests"), https://developer.garmin.com/connect-iq/core-topics/glances/
