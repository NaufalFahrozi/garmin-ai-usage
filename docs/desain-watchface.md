# Desain watch face T3 Gauge (`v0.5.0`)

Status: **disetujui untuk dibangun** (17 Des 2026; Nopal: "kalau sudah bagus menurut agent dan reviewer, boleh"). Mockup di bawah pakai angka contoh, bukan data asli.

![Mockup watch face: normal, 5h genting, mingguan genting, habis + tanpa data, data lama, always-on](media/watchface-mockup.png)

## Kenapa

Sekarang untuk melihat kuota harus geser ke glance atau buka app. Nopal mau kuota **langsung kelihatan begitu melirik jam**, tanpa scroll. Glance dan app tetap ada untuk detail; watch face cuma menjawab "masih aman nggak?" dalam sekali lirik.

## Tujuan, bukan tujuan, dan yang harus dihindari

**Tujuan**
- Watch face khusus T3 Gauge: jam 24 jam, tanggal, kuota sesi 5 jam Claude + Gemini, **heart rate** dan **baterai jam** (wajib, keputusan Nopal).
- Tenang dan estetik; nuansa "engineer/coding" yang halus (angka monospace), bukan gimmick.
- Data HR dan baterai **dari Garmin sendiri** (complication bawaan), kita cuma menata tampilannya (keputusan Nopal).
- App T3 Gauge ikut menyiarkan kuota sebagai **complication**, supaya (a) watch face kita membaca data tanpa ambil data sendiri, dan (b) kalau ternyata didukung, watch face bawaan Garmin / Face It juga bisa menampilkannya.
- **Perkiraan reset offline**: begitu waktu reset sebuah window lewat, tampilkan perkiraan `100%` (ditandai perkiraan) alih-alih `--`, di watch face, glance, dan app. Nggak butuh laptop.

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

## Desain tampilan: "Hairline instrument" (layar 390×390)

Prinsip dari Nopal (17 Des 2026): **di watch face, estetika di atas segalanya**; fungsi lengkap ada di glance/app. Arah ini dipilih bulat oleh tiga juri independen (Gemini 4 Hydrogen, Gemini 4 Neon, Claude Sonnet 5.5) dari empat arah (Liquid numerals, Chronograph, Dot matrix, Hairline), lalu dipoles dengan gabungan masukan mereka. Riwayat lengkap: `docs/desain.md` Putaran 7.

Kesan yang dikejar: instrumen presisi (Braun/Nomos), hitam lega, jam jadi pahlawan, kuota dibaca secara periferal dari panjang busur. Warna level tetap dari ambang app (hijau > 30%, amber 11–30%, merah ≤ 10%) tapi paletnya lebih kalem: `#35A870` / `#E5A23D` / `#E5484D`; versi redup (data lama / perkiraan) `#1E5E3F` / `#7F5A22` / `#7E2A2D`.

**Normal**
- **Busur bezel**: kiri = Claude, kanan = Gemini. `R=177`, tebal 4, ujung bulat, span 136° (kiri 202°→338°, kanan 158°→22°, 0° = jam 12), terisi dari bawah ke atas. Jalur `#2A2A2A`.
- **Bead** di ujung isi: lingkaran berlubang (isi `#000`, ring 1,8 px warna level), r=4,2; r=3,4 kalau ≤ 10% supaya busur pendek nggak tertelan.
- **Tick kalibrasi** di 0/50/100% tiap sisi, di dalam busur (`R-13`→`R-8`), 1,5 px `#454545`. Satu-satunya "skala", dan fungsional.
- **Tanggal** `THU 17 DEC`: 15 px Medium, huruf besar, tracking 2,5, `#8E8E8E`, baseline y≈108.
- **Jam** `14:27`: JetBrains Mono **Light** 100 px `#F2F2F2`, jam rata kanan di x=184 dan menit rata kiri di x=206, baseline y≈212. Titik dua = dua titik custom r=3 `#6A6A6A` di y≈162/188. **Nol polos**: titik di tengah nol khas JetBrains Mono dibuang (kontur terkecil glyph `zero` dihapus waktu membuat bitmap font), karena di `20:00` tiga titik bersaing dengan titik dua.
- **Kuota**: grup [logo 15 px monokrom 60% opacity + angka 18 px `#A0A0A0` tanpa `%`] di-center pada slot tetap x = 195 ± 64, baseline y≈258. Angka berwarna level hanya kalau ≤ 30%.
- **HR + baterai** baseline y≈318, 16 px `#8E8E8E`: hati solid kecil `#B24A50`; ikon baterai garis 1,3 px `#7A7A7A` dengan terminal dan isi sesuai persen (isi amber/merah kalau baterai jam ≤ 20% / ≤ 10%). Tanpa `%`.

**Nilai per provider (aturan mingguan)**: angka dan busur menunjukkan sisa **5 jam**, kecuali kalau sisa mingguan ≤ 30% **dan** lebih kecil dari sisa 5 jam: maka yang tampil sisa **mingguan** (Nopal: 5 jam penuh nggak ada artinya kalau mingguan tinggal sedikit). Mode mingguan ditandai busur yang terbagi **7 ruas** (7 hari; jalur ruas `#383838`, celah 3,4% span) dan tag `7D` 12 px Medium tracking 1,5 `#7A7A7A` berjarak 8 px dari angka (abu supaya `6 7D` nggak kebaca `67D`; warna sinyal cukup di angka). Saat mingguan 0%, jalur ruas ikut merah redup.

**Habis (0%)**: jalur busur merah redup `#4A1C1E`, bead merah di titik 0, angka `0` merah.

**Tanpa data provider**: jalur kosong tanpa bead, teks `--` `#555`, logo 35% opacity.

**Data lama (> 30 menit, ambang yang sama dengan app)**: busur dan bead pakai warna redup, angka `#6A6A6A`; jam tetap terang (yang basi cuma data kuota). Baris tanggal jadi `MON 21 DEC · 45M`: tanggal `#6E6E6E`, umur data amber redup `#B5853A`.

**Perkiraan setelah reset**: kalau waktu reset sebuah window sudah lewat, window itu dianggap sisa 100% **perkiraan**: angka `~100`, busur penuh warna redup. Hilang begitu data baru datang. Tiap window dihitung sendiri-sendiri, jadi aturan mingguan di atas tetap berlaku (5 jam yang baru reset tetap kalah oleh mingguan yang tinggal sedikit). Perkiraan ini juga menggantikan `--` di glance dan angka/cincin app (halaman detail boleh tetap menulis bahwa reset sudah lewat dan menunggu data). **Notifikasi tidak berubah** (tetap menghindari "Ready to use" palsu, lihat `v0.3.2`).

**Always-on (mode hemat daya dengan burn-in protection)**: tanpa busur. Tata letak sama dengan mode aktif (jam terbelah + titik dua custom), semuanya abu: jam `#7A7A7A`, titik dua `#4A4A4A`, logo monokrom 35%, angka kuota 16 px `#5E5E5E`, hati + baterai garis `#4A4A4A` dengan angka `#555` (HR dan baterai wajib, ikon abu jadi label supaya nggak terbaca empat angka acak). Kalau data lama, angka kuota diganti umur data. Seluruh isi digeser ±6 px tiap menit (pola siklik, mis. `minute % 5`), cukup untuk stroke font Light 100 px.

**Interaksi**: tekan/tap area kuota membuka app T3 Gauge (`Complications.exitTo` ke complication app), jalan cepat ke detail.

Mockup akhir: `media/watchface-mockup.png` (angka contoh).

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
- **Agent**: pendekatan 3 + fallback (lapor dulu kalau dipakai); arah Hairline instrument (setelah 4 ronde review, final bulat 3 juri); aturan nilai mingguan + 7 ruas; JetBrains Mono Light; complication id 0/1 publik + 2 privat dan aturan nilainya; `~100` untuk perkiraan, per window, notifikasi tidak ikut; HR + baterai tetap ada di always-on.

## Diserahkan ke builder

- Struktur proyek watch face (folder terpisah di repo, build + install ikut skrip yang ada). **UUID sudah ditetapkan: `6268872c3680446395e5e7f244ba65e0`, nama PRG `T3GaugeFace.prg`** (dipakai juga oleh watch face spike yang sudah dipasang di jam, supaya versi asli menimpanya).
- Format string complication privat, ikon SVG complication publik.
- Ukuran persis subset font dan cara gambar busur (anti-alias) di Monkey C.
- Pola geser anti burn-in.
- Tes: build bersih, simulator semua state di atas (pakai `pusher/sample-snapshot.mjs`), screenshot untuk README; review desain + review kode oleh reviewer lain sebelum rilis; verifikasi di jam asli (langganan complication, HR/baterai, always-on, tap ke app).
