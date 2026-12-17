# Desain watch face T3 Gauge (`v0.5.0`)

Status: **disetujui untuk dibangun** (17 Des 2026; Nopal: "kalau sudah bagus menurut agent dan reviewer, boleh"). Mockup di bawah pakai angka contoh, bukan data asli.

![Mockup watch face Chronograph: normal, Claude rendah, jarum di atas angka + Gemini habis, data lama, perkiraan setelah reset + tanpa data, always-on](media/watchface-chrono-mockup.png)

## Kenapa

Sekarang untuk melihat kuota harus geser ke glance atau buka app. Nopal mau kuota **langsung kelihatan begitu melirik jam**, tanpa scroll. Glance dan app tetap ada untuk detail; watch face cuma menjawab "masih aman nggak?" dalam sekali lirik.

## Tujuan, bukan tujuan, dan yang harus dihindari

**Tujuan**
- Watch face khusus T3 Gauge: jam, kuota sesi 5 jam Claude + Gemini, **heart rate**, **baterai jam**, serta **hari dan tanggal** (semuanya wajib, keputusan Nopal; hari + tanggal ditegaskan 17 Des 2026: "wajib ada day and date, jangan dihapus").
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

## Desain tampilan: "Chronograph" tri-compax (layar 390×390)

**Keputusan Nopal (17 Des 2026):** Chronograph yang dibangun dulu ("keren banget"); Hairline disimpan untuk watch face kedua. Tulisan `T3 GAUGE` di dial **dibuang** ("nggak penting"). Jarum gaya jam mekanik (dauphine) **ditolak** ("out of place di layar digital"). Suka ide **subdial baterai di jam 6**. Watch face cuma kuota 5 jam; detail mingguan di glance/app.

Dipilih bulat tiga juri (Gemini 4 Hydrogen, Gemini 4 Neon, Claude Sonnet 5.5): tata letak **tri-compax** (L2) mengalahkan bi-compax tanpa signature (atas dial jadi kosong); jarum **H3 "blok"** menang 2–1 atas pil (Sonnet) dan hairline. Setelah Nopal menolak ikon baterai dan cluster `THU [17] ♡62`, tanggal + HR jadi **teks melengkung** (menang 2–1 atas subdial HR "quad" pilihan Sonnet). Riwayat: `docs/desain.md` Putaran 7.

**Palet**: rhodium `#F2F2EE`, terakota `#D97757` (satu-satunya aksen: pip jam 12, ujung jarum menit, jarum detik), jarum subdial `#A8ACB2`; level `#2EA066` / `#E5A23D` / `#E5484D`, redup `#1D6642` / `#8C6120` / `#A83236`.

**Dial**: rehaut r=193 1 px `#222`; minute track 1,3 px `#565656` r=184–190; indeks **datar** 3,5 px `#D8D8D4` r=166–183 (jam 6: r=172–183; tanpa jam 3/9), jam 12 ganda 3 px (±2,2°, r=160–183) + pip terakota r=2 di r=188.

**Tanggal & HR (teks melengkung)**: `THU 17` di kiri atas (busur -50°→-18°) dan `62 BPM` di kanan atas (18°→50°), baseline r=142, Roboto Condensed Medium 16 px tracking 1,4 `#C4C8CE`, lewat `Dc.drawRadialText` (vector font; didukung Forerunner 165 menurut `Toybox/Graphics/Dc.html`). Tengah atas dibiarkan kosong untuk jarum. Teks nggak digeser saat jarum menit lewat (sekitar menit :51–:09), jarum ber-halo hitam di atasnya.

**Subdial kuota** (Claude x=104, Gemini x=286, y=195, r=60): isi `#0B0C0E`, bingkai 1,5 px `#36393F`, 4 cincin snailing `#15171A`; skala 270° dari 225° (0%) ke 135° (100%); jalur r=55 tebal 3 `#202226` + redline permanen 0–10% `#4A1719` + isi warna level (redup saat basi/perkiraan); tick tiap 10% (panjang di 0/50/100 `#9A9A9A`, lainnya `#4A4A4A`, tick 10% `#6E2427`). Urutan gambar: logo monokrom 18 px (opacity 0,8; 0,25 kalau jarum jam/menit melintas di atasnya) → jarum subdial (ujung r-16, pemberat 9, `#A8ACB2`; warna level ≤ 30%; `#7A7E84` saat basi/perkiraan) → hub r=3,4 → angka 24 px Medium (`#EDEDEA`, warna level ≤ 30%) di cy+43. **Tukar angka/logo** (angka ke cy-14, logo ke cy+22) kalau jarum jam/menit melintasi kotak angka. **Titik merah r=2,6 di kanan atas angka kalau sisa mingguan provider itu ≤ 10%** (supaya 5 jam hijau nggak "bohong" saat minggu hampir habis; masukan Sonnet). Habis: jalur `#3A1214`, angka merah. Tanpa data: `--` `#555`, tanpa jarum. Perkiraan: `100` + tilde 14 px, abu `#7A7A76`.

**Subdial baterai** (x=195, y=288, r=46): gaya sama, tick tiap 25%, isi abu `#8A8E94` (amber ≤ 20%, merah ≤ 10%), **tanpa ikon dan tanpa label** (keputusan Nopal + 2 dari 3 juri): angka 18 px (16 px saat 100) + `%` 13 px `#8A8E94`, lebar gabungan di-center dinamis di cy+28; jarum (ujung r-19); tukar posisi angka kalau tertimpa jarum utama.

**Data basi** (> 30 menit): busur & jarum subdial redup, angka `#7A7A76`, dan `45M AGO` (Roboto Condensed 11 px tracking 3 amber `#B5853A`) di antara subdial baterai dan indeks 6 (y=352).

**Jarum H3 "blok"**: batang lurus ujung persegi rhodium dengan halo hitam 2 px. Jam: panjang 95, lebar 6,5, ekor 12. Menit: panjang 168, lebar 4, ekor 15, **ujung 10 px terakota** (kursor). Poros bulat r=6,5 rhodium, titik pusat r=2,5 (terakota saat detik aktif, hitam saat tidak). Detik: garis 1,4 px terakota (ekor 24, ke r=184), cuma beberapa detik setelah pergelangan diangkat.

**Always-on**: 12 tick 1,5 px `#585854` (ganda di 12); jarum kerangka (outline 1,5 px `#989892`, mulai r=14) + cincin pusat r=6; busur kuota 1,5 px redup (hilang saat basi) + angka 18 px `#787874` (`~100` perkiraan, `--` tanpa data, merah redup saat 0, `#4A4A47` basi); busur baterai `#4E5156` + angka; angka tanggal dan HR melengkung di posisi yang sama (r=142, sekitar ±34°) `#6C7076`, tanpa `THU`/`BPM`. Digeser (0,0) → (4,0) → (4,4) → (0,4) tiap menit.

**Interaksi**: tap watch face membuka app T3 Gauge (`Complications.exitTo`).

**Catatan jujur**: seperti jam analog mana pun, jarum menit sesekali menutupi teks tanggal/HR (sekitar menit :51–:09). Angka kuota dan baterai punya logika tukar posisi; tanggal/HR tidak (diterima, sama seperti jam sungguhan).

Mockup: `media/watchface-chrono-mockup.png`, sumber koordinat `media/watchface-chrono-mockup.html` (angka contoh).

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
- **Nopal (lanjutan 2)**: bangun Chronograph dulu, simpan Hairline untuk nanti; watch face cuma kuota 5 jam; buang tulisan T3 GAUGE; jarum jangan gaya jam mekanik; suka subdial baterai di jam 6 (keputusan akhir tata letak diserahkan ke agent + juri).
- **Agent**: pendekatan 3 + fallback (lapor dulu kalau dipakai); tri-compax + jarum blok (keputusan juri); titik merah mingguan ≤ 10%; tukar angka/logo saat ketutup jarum; HR + baterai di always-on; JetBrains Mono (angka) + Roboto Condensed (signature/label); complication id 0/1 publik + 2 privat dan aturan nilainya; `~100` untuk perkiraan, per window, notifikasi tidak ikut; HR + baterai tetap ada di always-on.

## Diserahkan ke builder

- Struktur proyek watch face (folder terpisah di repo, build + install ikut skrip yang ada). **UUID sudah ditetapkan: `6268872c3680446395e5e7f244ba65e0`, nama PRG `T3GaugeFace.prg`** (dipakai juga oleh watch face spike yang sudah dipasang di jam, supaya versi asli menimpanya).
- Format string complication privat, ikon SVG complication publik.
- Ukuran persis subset font dan cara gambar busur (anti-alias) di Monkey C.
- Pola geser anti burn-in.
- Tes: build bersih, simulator semua state di atas (pakai `pusher/sample-snapshot.mjs`), screenshot untuk README; review desain + review kode oleh reviewer lain sebelum rilis; verifikasi di jam asli (langganan complication, HR/baterai, always-on, tap ke app).
