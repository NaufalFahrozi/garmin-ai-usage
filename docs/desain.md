# Desain UI: glance & app (Forerunner 165)

Catatan keputusan desain tampilan jam: dari mana masukannya, apa yang diambil, apa yang ditolak dan kenapa. Semua screenshot dari simulator Connect IQ (SDK 9.2.0, device `fr165`) dengan **data contoh** (`pusher/sample-snapshot.mjs`), bukan data asli.

## Batasan perangkat (dicek dari SDK lokal)

- Layar bulat 390x390, AMOLED, 16 bit/piksel tanpa palet tetap, alpha blending (`Devices/fr165/compiler.json`).
- Glance: area konten 261x124 px mulai x=110, ikon app 50x50 digambar sistem di kiri (`simulator.json`). Sisi kanan baris atas terpotong lingkaran layar; yang kelihatan cuma ~185 px dari tepi kiri area glance (diukur di simulator: teks yang lebih panjang terpotong).
- Font fr165: xtiny 30 px, tiny 35, small 45, glance 35 (tinggi, `simulator.json`).
- Memori glance 64 KB; hasil akhir terpakai ~10 KB di simulator.

## Riwayat

### Versi 1: teks (14 Des 2026)

Glance `C 9%/78%` (lalu logo + `42%/63%`), app penuh berisi daftar bar + teks Indonesia ("BASI 45m", "5j", "Mg", "1 reset").

### Review ronde 1 (Gemini 4 Neon high + Claude Sonnet 5.5 high)

Dua reviewer independen, kesimpulan mereka hampir sama:

| Masukan | Neon | Sonnet | Diambil? |
|---|---|---|---|
| Teks reset & baris AG pakai abu-abu gelap 0x555555 (kontras ~2,8:1), nyaris nggak kebaca | ya | ya | Ya: 0xAAAAAA untuk teks kedua, 0x2A2A2A/0x333333 untuk jalur bar |
| Oranye 0xFF5500 terlalu mirip merah; header "Claude" oranye terbaca seperti peringatan | ya | ya | Ya: amber 0xFFAA00, nama provider putih (warna merek cukup di logo) |
| Angka basi 95% jadi abu-abu = bahaya hilang | | ya | Ya: data lama diredupkan tapi warnanya tetap menunjukkan tingkat |
| Window yang sudah reset masih tampil persen lama | | ya | Ya: tampil `--` |
| Hierarki terbalik: judul besar, persen kecil | ya | ya | Ya: judul dibuang |
| Footer error pasti terpotong di bawah layar bulat | ya | ya | Ya: teks dipendekkan |
| `h` (hari) bentrok dengan `h` (hours) di "3h4j" | ya | ya | Ya: sekarang `3d`, `2h14m` (Inggris) |
| 404 terbaca sama dengan "belum ada data" | ya | ya | Ya: "Waiting..." (belum pernah ambil) vs "No data" (server kosong) |
| Reset time di glance kalau genting | ya | ya | Ya: slot kanan glance menunjukkan kapan window terpenuh reset saat >= 70% |
| Tebalkan logo Claude | ya | | **Tidak**: aset logo dipakai apa adanya dari sumber resmi |

### Arahan Nopal setelah ronde 1

1. Semua teks UI bahasa Inggris, singkat dan wajar; jangan "basi" atau terjemahan kaku. Data lama cukup umur ("12m ago") atau redup, bukan label kata.
2. Visual-first: app penuh pakai gauge cincin konsentris per provider (luar = 5 jam, dalam = mingguan, logo di tengah, angka kecil); glance = logo kecil + bar progres tipis; warna = tingkat pemakaian (aman/menengah/hampir habis); teks seminimal mungkin.

### Versi 2: visual (varian untuk ronde 2)

Warna tingkat: hijau 0x33DD77 (< 70%), amber 0xFFAA00 (70-89%), merah 0xFF3030 (>= 90%). Data lama (> 30 menit sejak T3 terakhir mengecek provider itu): warna yang sama di setengah kecerahan + umur kecil.

| Varian | File |
|---|---|
| App A: dua gauge berdampingan | `screenshots/varian/app-A-normal.png`, `app-A-kritis.png`, `app-A-data-lama.png` |
| App B: satu gauge besar per provider (UP/DOWN) | `screenshots/varian/app-B-kritis.png` |
| Glance G0: bar saja | `screenshots/varian/glance-G0-tanpa-angka.png` |
| Glance G1: bar + persen sesi | `screenshots/varian/glance-G1-dengan-angka.png` |
| State genting / data lama / kosong / error | `glance-kritis.png`, `glance-data-lama.png`, `glance-kosong.png`, `app-error.png` |

### Review ronde 2 (Gemini 4 Neon high + Claude Sonnet 5.5 high)

| Masukan | Neon | Sonnet | Keputusan |
|---|---|---|---|
| App: Layout A (dua gauge berdampingan) vs B (per halaman) | A | A | **A**: dua provider kebaca sekali lirik tanpa pencet tombol; di B provider yang kritis bisa tersembunyi di halaman lain, dan logo tenggelam di cincin besar |
| Glance: G0 (bar saja) vs G1 (bar + persen) | G1 | G0 | **G1**: bar 72 px terlalu pendek untuk dibaca tanpa angka (Neon). Kekhawatiran Sonnet (slot kanan bisa persen/reset/umur) diatasi: reset diberi ikon, umur abu-abu polos, persen selalu ada tanda `%` |
| Dua gauge bersentuhan (jarak pusat 166 px = 2x radius luar) | ya | ya | Ya: pusat x=105/285, celah ~17 px |
| Cincin luar tebal (5h), dalam tipis (week) | ya | ya | Ya: luar r=74 w=15, dalam r=53 w=10 |
| Angka "93 · 78" setara, susah dipetakan ke cincin | ya | ya | Ya: sesi `FONT_SMALL` putih, mingguan `FONT_XTINY` abu-abu; diwarnai level kalau >= 70% |
| Umur data muncul 3x dan berwarna amber (bentrok dengan arti 70-89%) | ya | ya | Ya: abu-abu, sekali saja (per provider hanya kalau cuma satu yang lama), footer kosong kalau data segar |
| Track 0x2A2A2A hilang di luar ruangan | ya | ya | Ya: 0x383838 |
| Redup bagi-dua RGB terlalu gelap (merah jadi cokelat) | ya | ya | Ya: warna redup ~60% dipilih manual (0x1F8547 / 0x9F6A00 / 0xA02222) |
| Merah 0xFF3030 sedikit lemah | opsional | opsional | Ya: 0xFF4040 |
| Waktu reset bisa salah window (sesi 96% + mingguan 95% -> yang menahan mingguan) | | ya | Ya: kalau ada window >= 90%, ambil yang reset-nya paling lama |
| "resets 1h19m" mepet bezel; footer error terpotong | ya | ya | Ya: ikon reset digambar (bukan kata "resets"), glance pakai versi ringkas "1h"/"3d", footer error "Offline · 45m" |
| Kredit reset Claude & kuota Claude/GPT via AG nggak tampil | ya | ya | Ya: kredit = titik di bawah logo Claude; halaman 2 (DOWN) = gauge kuota AG + jumlah kredit |
| State kosong: tampilkan cincin kosong + logo, hint START tanpa teks | | ya | Ya: busur kecil di tepi layar dekat tombol START |
| Pesan error putih supaya menonjol | ya | | Ya |
| Bar glance beda tebal (5h lebih tebal) | ya | ya | Ya: 8 px / 6 px |

## Desain final

| | Normal | Genting (>= 70%) | Data lama | Kosong / error |
|---|---|---|---|---|
| Glance | `screenshots/glance.png` | `screenshots/glance-kritis.png` | `screenshots/glance-data-lama.png` | `screenshots/glance-kosong.png` |
| App | `screenshots/app.png` | `screenshots/app-kritis.png`, halaman 2: `screenshots/app-halaman2.png` | `screenshots/app-data-lama.png` | `screenshots/app-error.png` |

Varian yang dibandingkan di ronde 2 disimpan di `screenshots/varian/` sebagai arsip.

Ringkasnya:
- **Glance:** logo 28 px + bar sesi (8 px) dan mingguan (6 px). Kanan: persen sesi; kalau ada window >= 70% diganti ikon reset + "1h"/"3d" berwarna level; data lama = bar redup + umur abu-abu "46m".
- **App halaman 1:** dua gauge konsentris (luar = 5h, dalam = week), logo 48 px di tengah, titik kredit reset di bawah logo Claude, persen sesi besar + mingguan kecil, ikon reset + waktu kalau genting. Footer hanya muncul kalau ada error atau semua data lama.
- **App halaman 2 (DOWN):** kuota Claude/GPT via Antigravity + jumlah kredit reset Claude.
- **Warna:** hijau 0x33DD77 / amber 0xFFAA00 / merah 0xFF4040, versi redup untuk data lama, track 0x383838, teks kedua 0xAAAAAA.
- **Teks:** bahasa Inggris, sependek mungkin: `Waiting...`, `No data`, `Offline`, `Timeout`, `No HTTPS`, `Bad data`, `Auth failed`, `Server error`.

Catatan: semua diuji di simulator, belum di jam asli. Kecerahan AMOLED asli dan keterbacaan di bawah matahari perlu dicek langsung.

## Tambahan 14 Des 2026: refresh hampir realtime

Permintaan Nopal: data terasa hampir realtime dan diperbarui saat app dibuka atau tombol ditekan.

- App dibuka: data lama langsung tampil, lalu app minta data baru di foreground. Selama menunggu, muncul spinner kecil abu-abu (busur 270 derajat yang berputar) di posisi footer, tanpa teks. START = ambil lagi. Screenshot (server lokal sengaja dibuat lambat 3 detik): `screenshots/app-loading.png`.
- Glance: minta data sendiri saat tampil, maksimal sekali per 60 detik, tanpa indikator, supaya strip tetap bersih.
- State kosong tetap pakai teks "Updating..." karena belum ada angka untuk ditampilkan.

