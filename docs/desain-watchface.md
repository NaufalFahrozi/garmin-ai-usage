# Desain watch face T3 Gauge (`v0.5.0`)

Status: **disetujui untuk dibangun** (17 Des 2026; Nopal: "kalau sudah bagus menurut agent dan reviewer, boleh"). Mockup di bawah pakai angka contoh, bukan data asli.

![Mockup watch face Chronograph: normal, Claude rendah, jarum di atas angka + Gemini habis, data lama, perkiraan setelah reset + tanpa data, always-on](media/watchface-chrono-mockup.png)

## Kenapa

Sekarang untuk melihat kuota harus geser ke glance atau buka app. Nopal mau kuota **langsung kelihatan begitu melirik jam**, tanpa scroll. Glance dan app tetap ada untuk detail; watch face cuma menjawab "masih aman nggak?" dalam sekali lirik.

## Tujuan, bukan tujuan, dan yang harus dihindari

**Tujuan**
- Watch face khusus T3 Gauge: jam 24 jam, tanggal, kuota sesi 5 jam Claude + Gemini, **heart rate** dan **baterai jam** (wajib, keputusan Nopal).
- Tenang dan estetik; nuansa "engineer/coding" yang halus (angka monospace), bukan gimmick.
- Data HR dan baterai **dari Garmin sendiri** (complication bawaan), kita cuma menata tampilannya (keputusan Nopal).
- App T3 Gauge ikut menyiarkan kuota sebagai **complication**, supaya (a) watch face kita membaca data tanpa ambil data sendiri, dan (b) kalau ternyata didukung, watch face bawaan Garmin / Face It juga bisa menampilkannya.
- **Perkiraan reset offline**: begitu waktu reset sebuah window lewat, tampilkan perkiraan `100%` (ditandai perkiraan) alih-alih `--`, di watch face, glance, dan app. Nggak butuh laptop.
- Watch face cuma kuota **5 jam**; mingguan tetap di glance/app + notifikasi.

**Bukan tujuan**
- Langkah (Nopal: sudah ada di glance bawaan Garmin).
- Proyeksi kuota ("habis jam sekian"): **dibatalkan** (Nopal ragu akurat dan nggak kepake).
- Notifikasi agent T3 selesai / butuh persetujuan: sudah ditangani app T3 Connect di HP yang diteruskan ke jam.
- Penanda "jatah wajar" mingguan di watch face (terlalu detail untuk watch face; boleh dipertimbangkan nanti di halaman detail app).
- Polling kuota dari cloud tanpa laptop (butuh token login di server, token dirotasi, endpoint Antigravity tidak resmi).

**Gagal walaupun jalan secara teknis kalau...**
- Tampilan penuh/ramai sampai butuh dibaca baris per baris.
- HR atau baterai jam hilang/salah, atau jam kalah prioritas dengan dekorasi.
- Baterai jam boros karena watch face dan app sama-sama ambil data.
- Angka lama tampil seolah baru (laptop mati tapi kelihatan "aman").

## Batasan (dicek dari SDK 9.2.0 lokal)

- `fr165` punya tipe `watchFace` dengan batas memori 128 KB (`compiler.json`).
- Complication: modul `Toybox.Complications` (API 4.2.0) mendukung Forerunner 165. Device app boleh menerbitkan sampai 4 complication (`ComplicationPublisher`); hanya watch face yang boleh berlangganan (`ComplicationSubscriber`, permission ini ditolak compiler untuk `watch-app`). Akses `private` = hanya app dengan developer key yang sama; `public`/`protected` wajib ikon SVG dan elemen `faceIt` (`Core_Topics/Complications.html`).
- Complication bawaan tersedia untuk `HEART_RATE` (18), `BATTERY` (1) (`Toybox/Complications.html`).
- Watch face digambar ulang tiap 1 menit saat mode hemat daya; mode penuh sebentar setelah pergelangan diangkat. Jadi HR di watch face = per menit, bukan per detik.
- AMOLED always-on: aturan burn-in (sekitar ≤ 10% piksel menyala, piksel nggak boleh menyala statis terlalu lama), dicek lewat `System.getDeviceSettings().requiresBurnInProtection`.
- Font sistem cuma keluarga Roboto. Angka monospace = bitmap font JetBrains Mono (OFL) yang di-subset dengan `watch/tools/make-font.py`.
- **Spike simulator (17 Des 2026):** `Complications.updateComplication()` berhasil dipanggil dari proses background app (`SPIKE BG publish ok`) maupun foreground. Yang belum terbukti: watch face membaca complication `private` dari app lain di jam asli, dan apakah watch face bawaan FR165 / Face It bisa memilih complication app sideload.

## Pendekatan yang dipertimbangkan

| Pendekatan | Untung | Rugi |
|---|---|---|
| 1. Complication saja (pakai watch face bawaan) | Paling murah | Belum pasti watch face bawaan FR165 menampilkan complication pihak ketiga; tampilannya cuma ikon + angka gaya Garmin, tanpa gauge |
| 2. Watch face sendiri yang ambil data sendiri | Tampilan bebas | Dua proses background (app + watch face) ambil data yang sama: boros baterai dan request |
| **3. Watch face sendiri + app menerbitkan complication (dipilih)** | Tampilan bebas, satu sumber data, bonus bisa tampil di watch face lain | Butuh verifikasi langganan complication di jam asli; ada fallback |

Pendekatan 3 dipilih agent (Nopal menyerahkan caranya). **Fallback** kalau di jam asli watch face nggak bisa membaca complication app: watch face ambil data sendiri lewat background (endpoint + token sama, dikompilasi), dan background app tetap jalan karena notifikasi ada di sana. Kalau fallback ini ternyata dibutuhkan, agent **lapor dulu ke Nopal** sebelum membangunnya, karena berarti dua proses ambil data (bertentangan dengan salah satu "gagal kalau" di atas); pilihan yang akan dibawa: terima dobel fetch, atau watch face jadi satu-satunya pengambil data saat aktif. Hasil tes dicatat di `AGENTS.md`.

## Desain tampilan: "Chronograph" bi-compax (layar 390×390)

**Keputusan Nopal (17 Des 2026):** dari tiga finalis dia paling suka Chronograph ("keren banget"), jadi itu yang dibangun dulu; Hairline instrument disimpan sebagai watch face kedua nanti (lihat bagian di bawah). Watch face **cuma menampilkan kuota 5 jam**; indikator mingguan (7 ruas) dibuang karena detail mingguan sudah ada di glance/app (notifikasi mingguan dari app tetap jalan).

Varian dipilih bulat tiga juri (Gemini 4 Hydrogen, Gemini 4 Neon, Claude Sonnet 5.5) dari tiga varian (C1 bi-compax, C2 tri-compax dengan subdial baterai, C3 field 24 jam), lalu digabung semua masukan dan dicek akhir Sonnet ("siap dibangun"). Riwayat: `docs/desain.md` Putaran 7.

Kesan yang dikejar: jam instrumen mahal (rhodium, faset, indeks timbul), sedikit elemen sangat terang dan sisanya diam, satu aksen terakota (warna Claude) sebagai tanda T3. Merah hanya berarti "kuota kritis".

**Palet**: rhodium `#F2F2EE`, baja `#6C7076`, terakota `#D97757`; level `#2EA066` / `#E5A23D` / `#E5484D`, redup `#1D6642` / `#8C6120` / `#A83236`.

**Dial**
- Rehaut ring r=193, 1 px `#222`. Minute track: tick 1,3 px `#565656` dari r=184 ke 190 (kecuali tiap 5 menit).
- Indeks baton bersegi (dua poligon memanjang: kiri `#EAEAE5`, kanan `#8A8E94`), meruncing 5,5 px (luar, r=183) ke 4 px (dalam, r=163). Jam 12 ganda (±2,3°, r=157–183) + pip terakota r=1,8 di r=188. Jam 6 pendek (r=172–183). Tanpa indeks di jam 3 dan 9 (tempat subdial).
- Signature: `T3` Roboto Condensed SemiBold 24 px `#D0D0D0` baseline y=100; `GAUGE` 10 px tracking 5 `#6E6E6E` y=117. **Kalau data basi (> 30 menit), `GAUGE` diganti umur data `45M AGO` amber `#B5853A`.**
- Microprint `LOCAL ▮ HOST` 7 px `#4A4A4A` mengapit indeks 6 (y=370), plesetan "SWISS MADE".

**Subdial kuota** (Claude x=106, Gemini x=284, y=195, r=60)
- Isi `#0B0C0E`, bingkai 1,5 px `#36393F`, 4 cincin "snailing" `#15171A` (r 14–35).
- Skala 270° dari 225° (0%) searah jarum jam ke 135° (100%), celah di bawah untuk angka. Jalur status di dalam bingkai: r=55, tebal 3, `#202226`; redline permanen 0–10% `#4A1719`; isi warna level (redup saat basi/perkiraan). Tick tiap 10% dari r=43/47 ke 51 (panjang di 0/50/100 `#9A9A9A`, lainnya `#4A4A4A`, tick 10% `#6E2427`).
- Angka sisa 24 px Medium (JetBrains Mono nol polos) `#EDEDEA` di baseline cy+43; warna level kalau ≤ 30%. Logo monokrom 18 px opacity 0,8 di cy-37 dengan backplate r=12 `#0B0C0E`, digambar setelah jarum subdial.
- **Anti-tabrakan**: kalau jarum jam/menit melintasi kotak angka (±24 px horizontal, cy+20..cy+50), posisi angka dan logo ditukar (angka ke cy-14, logo ke cy+22).
- Jarum subdial pendek (ujung di r-16, pemberat 9 px), rhodium; warna level kalau ≤ 30%; abu `#8A8A86` saat basi/perkiraan. Hub r=3,4 rhodium + titik hitam.
- **Habis (0%)**: seluruh jalur `#3A1214`, angka `0` merah. **Tanpa data**: `--` `#555`, tanpa jarum, redline & tick 10% ikut abu, logo 40%.
- **Perkiraan setelah reset**: `100` + tilde 14 px di kiri, abu `#7A7A76`, jalur redup.

**Trio jam 6** (baseline angka y=294)
- `BPM` (label 11 px tracking 2 `#7C7C7C` di y=272) + HR 20 px `#A0A0A0` di x=138.
- Aperture tanggal 52×34 di (169, 268), isi `#0D0E10`, bevel 2 px (atas-kiri `#777`, bawah-kanan `#2D2D2D`), hari `THU` 11 px di atasnya, angka tanggal 22 px Medium rhodium.
- `PWR` + baterai 20 px di x=252, bar 22×3 px di y=299 (`#6A6A6A`); angka dan bar amber kalau ≤ 20%, merah kalau ≤ 10%.

**Jarum** (dauphine bersegi, dua poligon rhodium/baja, outline hitam 2,2 px)
- Jam: panjang 112, lebar 15, ekor 18. Menit: panjang 183 (menyentuh minute track), lebar 11, ekor 22.
- Detik (cuma di mode aktif, beberapa detik setelah pergelangan diangkat): garis 1,5 px terakota dari ekor 40 ke r=184, pemberat **kursor blok terminal** 6×14 px di r=30.
- Pusat: r=8 `#D8D8D4`, r=5,5 `#4E5156`, titik r=2,5 terakota saat detik aktif, `#D8D8D4` saat tidak.

**Always-on (burn-in protection)**: tanpa minute track, signature, subdial, tanggal, dan logo. 12 tick 1,5 px `#585854` (r=174–182, ganda di 12); jarum kerangka (outline 1,5 px `#989892`, tanpa isi, mulai r=22) + cincin pusat r=6; busur kuota 1,5 px warna redup di r=55 (hilang saat basi) + angka 18 px `#787874` (`~100` saat perkiraan, `--` tanpa data, merah redup saat 0, `#4A4A47` saat basi); HR (hati garis) dan baterai (+ `%` kecil) 17 px `#5E5E5A` di posisi yang sama dengan mode aktif (baterai ≤ 20% `#8C6120`). Semua digeser pola 4 langkah (0,0) → (4,0) → (4,4) → (0,4) tiap menit.

**Interaksi**: tekan/tap watch face membuka app T3 Gauge (`Complications.exitTo` ke complication app).

Mockup: `media/watchface-chrono-mockup.png` (angka contoh).

## Watch face kedua (nanti): "Hairline instrument"

Arah yang dipilih bulat juri di ronde sebelumnya dan disukai Nopal juga ("simpan, siapa tahu mau ganti sesuai mood"). Belum dibangun. Ringkasan spec: busur bezel tipis kiri Claude / kanan Gemini (R=177, tebal 4, span 136°, bead berlubang, tick 0/50/100), jam digital JetBrains Mono Light 100 px dengan titik dua custom, tanggal kapital bertracking, grup logo monokrom + angka 18 px, HR + baterai; data lama = umur amber di baris tanggal; always-on = jam abu + angka, geser ±6 px. Mockup: `media/watchface-hairline-mockup.png`. Kalau dibangun, pakai modul data yang sama (`shared/Quota.mc`) dan UUID baru.

## Data

App T3 Gauge (sudah ada) menerbitkan complication setiap kali snapshot disimpan (background `Fetch.persist` dan request foreground), plus setiap temporal event walaupun nggak ada jaringan, supaya perkiraan reset ikut maju:

| id | Akses | Isi | Untuk |
|---|---|---|---|
| 0 | `public` | Claude 5h sisa, angka + unit `%` | watch face bawaan / Face It (kalau didukung) |
| 1 | `public` | Gemini 5h sisa, angka + unit `%` | idem |

| 2 | `private` | String ringkas berisi semua yang dibutuhkan watch face: waktu data (`t`), Claude 5h/7d sisa + waktu reset, Gemini 5h/7d sisa + waktu reset. Format persisnya ditentukan builder (kecil, berversi, gampang di-parse di 128 KB). | watch face T3 Gauge |

Nilai complication publik nggak bisa menampilkan "perkiraan" atau "redup", jadi aturannya: kalau reset sudah lewat, kirim `100` (perkiraan yang hampir pasti benar); kalau data lama (> 30 menit) dan belum lewat reset, kirim `null` (tampil kosong) daripada angka lama yang kelihatan terkini; selain itu angka sisa. Ini keputusan agent.

Watch face menghitung sendiri yang bergantung waktu (umur data, sudah lewat reset atau belum, hitung mundur) dari angka mentah itu, jadi tetap benar walau app nggak jalan.

## Yang diputuskan Nopal vs agent

- **Nopal**: watch face khusus T3 Gauge; wajib HR + baterai dari Garmin; langkah nggak perlu; tenang/estetik, detail di glance/app; proyeksi kuota batal; perkiraan reset offline oke; complication cukup "berfungsi", watch face harus bagus; wajib ada reviewer desain.
- **Nopal (lanjutan)**: estetika di atas segalanya untuk watch face; 5 jam penuh nggak berarti kalau mingguan tinggal sedikit; reviewer secukupnya biar desain nggak bias.
- **Nopal (lanjutan 2)**: bangun Chronograph dulu, simpan Hairline untuk nanti; watch face cuma kuota 5 jam, tanpa indikator mingguan.
- **Agent**: pendekatan 3 + fallback (lapor dulu kalau dipakai); varian C1 bi-compax + gabungan masukan 3 juri; tukar angka/logo saat ketutup jarum; HR + baterai di always-on; JetBrains Mono (angka) + Roboto Condensed (signature/label); complication id 0/1 publik + 2 privat dan aturan nilainya; `~100` untuk perkiraan, per window, notifikasi tidak ikut; HR + baterai tetap ada di always-on.

## Diserahkan ke builder

- Struktur proyek watch face (folder terpisah di repo, build + install ikut skrip yang ada). **UUID sudah ditetapkan: `6268872c3680446395e5e7f244ba65e0`, nama PRG `T3GaugeFace.prg`** (dipakai juga oleh watch face spike yang sudah dipasang di jam, supaya versi asli menimpanya).
- Format string complication privat, ikon SVG complication publik.
- Ukuran persis subset font dan cara gambar busur (anti-alias) di Monkey C.
- Pola geser anti burn-in.
- Tes: build bersih, simulator semua state di atas (pakai `pusher/sample-snapshot.mjs`), screenshot untuk README; review desain + review kode oleh reviewer lain sebelum rilis; verifikasi di jam asli (langganan complication, HR/baterai, always-on, tap ke app).
