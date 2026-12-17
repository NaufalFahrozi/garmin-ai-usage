# Desain watch face T3 Gauge (`v0.5.0`)

Status: **draf, menunggu persetujuan Nopal** (17 Des 2026). Mockup di bawah pakai angka contoh, bukan data asli.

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

## Desain tampilan (layar 390×390)

Arah visual: bahasa cincin yang sama dengan app (busur = sisa, makin habis makin pendek; hijau > 30%, amber 11–30%, merah ≤ 10%), dengan dua ronde review desain (Gemini 4 Hydrogen lalu Gemini 4 Neon). Detail masukan dan yang ditolak ada di `docs/desain.md` bagian Putaran 7.

**Normal**
- Busur bezel kiri = Claude 5h, kanan = Gemini 5h. `R=180`, tebal 10, span 136° (kiri 202°→338°, kanan 158°→22°, 0° = jam 12), terisi dari bawah ke atas. Jalur `#383838`.
- **Reserve notch**: celah hitam 3 px memotong busur tepat di titik 30% sisa (batas zona amber). Satu-satunya "hiasan", dan fungsional.
- Tanggal `thu 17 dec` (huruf kecil, JetBrains Mono 18 px, `#8E8E8E`) di y≈97, center.
- Jam `14:27` JetBrains Mono 80 px, putih, titik dua `#555555`, baseline y≈186.
- Blok provider di x = 195 ± 66, baseline y≈248: logo 24 px + persen 24 px Medium putih; center per grup dihitung dari lebar teks (supaya `100%` tetap seimbang). Persen diwarnai level kalau ≤ 30%.
- Baris HR + baterai di y≈326, 18 px `#B8B8B8`: ikon hati `#C4565A` (diredam supaya nggak bentrok dengan merah kritis), ikon baterai `#808080` (amber/merah kalau baterai jam ≤ 20% / ≤ 10%).

**Sub-baris kondisional (y≈276, 18 px, di bawah persen provider)**: kosong kalau aman. Kalau 5h ≤ 30%: `↻1h12` (warna level 5h). Kalau 7d ≤ 30%: `7d 22%` (warna level 7d). Kalau dua-duanya: tampilkan yang lebih kecil sisanya (`7d` kalau `7d ≤ 5h`, selain itu `↻`).

**Mingguan**: busur tipis di dalam (`R=165`, tebal 4, jalur `#262626`) **hanya muncul kalau 7d ≤ 30%**. Normalnya tidak ada (keputusan Nopal: watch face nggak usah terlalu detail; agent memilih 5h saja + mingguan muncul saat genting).

**Habis (0%)**: jalur busur merah redup `#A02222` tanpa isi, angka `0%` dan `↻` merah `#FF4040` (sama seperti app `v0.4.0`).

**Tanpa data provider (-1)**: jalur kosong, teks `--` `#666666`, logo 50% opacity.

**Data lama (> 30 menit, ambang yang sama dengan app)**: busur dan angka pakai warna redup (`#1F8547` / `#9F6A00` / `#A02222`), baris tanggal jadi `thu 17 · ◷45m` (tanggal tetap ada).

**Perkiraan setelah reset**: kalau waktu reset sebuah window sudah lewat, window itu dianggap `100%` sisa **perkiraan**: angka `~100%` warna redup, busur penuh redup. Hilang begitu data baru datang. Tiap window dihitung sendiri-sendiri: kalau 5h sudah reset tapi 7d tinggal ≤ 30%, busur mingguan dan sub-baris `7d 22%` tetap muncul, jadi `~100%` nggak terbaca "aman". Ini menggantikan `--` di watch face, glance, dan angka/cincin app (halaman detail boleh tetap menulis bahwa reset sudah lewat dan menunggu data). **Notifikasi tidak berubah** (tetap menghindari "Ready to use" palsu, lihat `v0.3.2`).

**Always-on (mode hemat daya dengan burn-in protection)**: tanpa busur dan logo. Jam 78 px Light `#787878`, baris `c 58 · g 88` 18 px `#5E5E5E` (warna level redup hanya kalau ≤ 30%), lalu baris HR + baterai 18 px `#5E5E5E` tanpa ikon berwarna (HR dan baterai wajib, jadi tetap ada). Kalau data lama, baris kuota diganti `◷45m` supaya angka lama nggak terlihat terkini. Seluruh isi digeser beberapa piksel tiap menit (pola siklik, mis. `minute % 5`).

**Interaksi**: tekan/tap area kuota di watch face membuka app T3 Gauge (`Complications.exitTo` ke complication app). Ini cara cepat ke detail.

## Data

App T3 Gauge (sudah ada) menerbitkan complication setiap kali snapshot disimpan (background `Fetch.persist` dan request foreground), plus setiap temporal event walaupun nggak ada jaringan, supaya perkiraan reset ikut maju:

| id | Akses | Isi | Untuk |
|---|---|---|---|
| 0 | `public` | Claude 5h sisa, angka + unit `%` | watch face bawaan / Face It (kalau didukung) |
| 1 | `public` | Gemini 5h sisa, angka + unit `%` | idem |

Nilai complication publik nggak bisa menampilkan "perkiraan" atau "redup", jadi aturannya: kalau reset sudah lewat, kirim `100` (perkiraan yang hampir pasti benar); kalau data lama (> 30 menit) dan belum lewat reset, kirim `null` (tampil kosong) daripada angka lama yang kelihatan terkini; selain itu angka sisa. Ini keputusan agent.
| 2 | `private` | String ringkas berisi semua yang dibutuhkan watch face: waktu data (`t`), Claude 5h/7d sisa + waktu reset, Gemini 5h/7d sisa + waktu reset. Format persisnya ditentukan builder (kecil, berversi, gampang di-parse di 128 KB). | watch face T3 Gauge |

Watch face menghitung sendiri yang bergantung waktu (umur data, sudah lewat reset atau belum, hitung mundur) dari angka mentah itu, jadi tetap benar walau app nggak jalan.

## Yang diputuskan Nopal vs agent

- **Nopal**: watch face khusus T3 Gauge; wajib HR + baterai dari Garmin; langkah nggak perlu; tenang/estetik, detail di glance/app; proyeksi kuota batal; perkiraan reset offline oke; complication cukup "berfungsi", watch face harus bagus; wajib ada reviewer desain.
- **Agent**: pendekatan 3 + fallback (lapor dulu kalau dipakai); 5h saja dengan mingguan muncul saat ≤ 30%; reserve notch 30%; JetBrains Mono; tata letak dan warna di atas (setelah 2 ronde review); complication id 0/1 publik + 2 privat dan aturan nilainya; `~100%` untuk perkiraan, per window, notifikasi tidak ikut; HR + baterai tetap ada di always-on.

## Diserahkan ke builder

- Struktur proyek watch face (folder terpisah di repo, UUID baru, build + install ikut skrip yang ada).
- Format string complication privat, ikon SVG complication publik.
- Ukuran persis subset font dan cara gambar busur (anti-alias) di Monkey C.
- Pola geser anti burn-in.
- Tes: build bersih, simulator semua state di atas (pakai `pusher/sample-snapshot.mjs`), screenshot untuk README; review desain + review kode oleh reviewer lain sebelum rilis; verifikasi di jam asli (langganan complication, HR/baterai, always-on, tap ke app).
