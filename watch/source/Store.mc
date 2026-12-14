import Toybox.Application;
import Toybox.Background;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;

//! Simpan/baca snapshot dan helper format. Dipakai glance dan app penuh.
//! Format snapshot (dari pusher): { v, t, c:{k, s:[pct,reset], w:[pct,reset], r}, g:{k, s, w, o:[pct,pct]} }
//! Semua waktu detik Unix UTC; reset 0 = nggak diketahui; pct -1 = nggak ada.
(:glance)
module Store {
    const STALE_SEC = 1800;     // > 30 menit dianggap basi
    const INTERVAL_SEC = 300;   // minimum temporal event Connect IQ

    //! Daftar temporal event sekali saja: mendaftar ulang tiap buka app akan me-reset hitungan mundurnya.
    function ensureTemporalEvent() as Void {
        if (!(Toybox has :Background)) {
            return;
        }
        if (Background.getTemporalEventRegisteredTime() == null) {
            try {
                Background.registerForTemporalEvent(new Time.Duration(INTERVAL_SEC));
            } catch (e instanceof Background.InvalidBackgroundTimeException) {
                // Terlalu dekat dengan event terakhir; dicoba lagi saat app/glance berikutnya dibuka.
            }
        }
    }

    function snapshot() as Dictionary? {
        var s = Application.Storage.getValue("snap");
        return (s instanceof Dictionary) ? s : null;
    }

    function lastError() as Number? {
        var e = Application.Storage.getValue("err");
        return (e instanceof Number) ? e : null;
    }

    //! Umur data (detik). `t` dari pusher = waktu cek T3 terbaru di antara provider (bukan waktu kirim),
    //! jadi kalau T3 mati dan pusher terus mengirim cache lama, umurnya tetap bertambah.
    function ageSec(snap as Dictionary) as Number {
        var t = snap.get("t");
        if (!(t instanceof Number) || (t as Number) <= 0) {
            return 999999;  // waktu cek nggak diketahui: anggap lama
        }
        return Time.now().value() - t;
    }

    function isStale(snap as Dictionary?) as Boolean {
        return snap == null || ageSec(snap) > STALE_SEC;
    }

    //! Umur data satu provider (detik) dari `k`; fallback ke umur snapshot.
    function providerAgeSec(snap as Dictionary, prov as Dictionary?) as Number {
        var k = (prov != null) ? prov.get("k") : null;
        return (k instanceof Number && (k as Number) > 0) ? Time.now().value() - k : ageSec(snap);
    }

    //! Basi per provider dari `k` (waktu T3 terakhir mengecek provider itu); fallback ke `t`.
    function isProviderStale(snap as Dictionary?, prov as Dictionary?) as Boolean {
        if (snap == null) {
            return true;
        }
        var k = (prov != null) ? prov.get("k") : null;
        if (k instanceof Number) {
            return Time.now().value() - k > STALE_SEC;
        }
        return isStale(snap);
    }

    //! Jenis error untuk ikon (tanpa teks): 0 = koneksi (HP/Garmin Connect/timeout),
    //! 1 = akses/setup (token salah, bukan https, URL kosong), 2 = server/data (404, 5xx, payload aneh).
    //! Kode: https://developer.garmin.com/connect-iq/api-docs/Toybox/Communications.html
    function errorKind(code as Number) as Number {
        if (code == 401 || code == 403 || code == -1001 || code == -9001) {
            return 1;
        }
        if (code == 404 || code >= 500 || code == -400 || code == -1002 || code == -9002 || code > 0) {
            return 2;
        }
        return 0;
    }

    //! Kata singkat pendamping ikon error.
    function errorText(code as Number) as String {
        if (code == -300 || code == -3) {
            return "Timeout";
        }
        if (code == -1001) {
            return "No HTTPS";
        }
        if (code == 401 || code == 403) {
            return "Auth failed";
        }
        if (code == 404) {
            return "No data";           // endpoint belum pernah menerima snapshot dari pusher
        }
        if (code == -9001) {
            return "No URL";
        }
        if (code >= 500) {
            return "Server error";
        }
        if (code == -400 || code == -1002 || code == -9002) {
            return "Bad data";
        }
        return errorKind(code) == 0 ? "Offline" : "Error " + code.format("%d");
    }

    //! Ikon jam kecil (~14 px) penanda umur data, supaya "45m" nggak terbaca sebagai waktu reset.
    function drawClockIcon(dc as Graphics.Dc, x as Number, y as Number, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawCircle(x, y, 6);
        dc.drawLine(x, y, x, y - 4);
        dc.drawLine(x, y, x + 3, y);
        dc.setPenWidth(1);
    }

    //! Ikon error ~20 px, digambar dengan primitif (tanpa bitmap): HP dicoret, gembok, segitiga "!".
    function drawErrorIcon(dc as Graphics.Dc, x as Number, y as Number, code as Number, color as Number) as Void {
        var kind = errorKind(code);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        if (kind == 0) {
            dc.drawRoundedRectangle(x - 6, y - 10, 12, 20, 3);
            dc.drawLine(x - 10, y + 9, x + 10, y - 9);
        } else if (kind == 1) {
            dc.drawArc(x, y - 3, 5, Graphics.ARC_COUNTER_CLOCKWISE, 0, 180);
            dc.drawLine(x - 5, y - 3, x - 5, y);
            dc.drawLine(x + 5, y - 3, x + 5, y);
            dc.fillRoundedRectangle(x - 8, y, 16, 11, 2);
        } else {
            dc.fillPolygon([[x, y - 10], [x + 11, y + 9], [x - 11, y + 9]]);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x - 1, y - 3, 3, 7);
            dc.fillRectangle(x - 1, y + 5, 3, 2);
        }
        dc.setPenWidth(1);
    }

    //! Umur data, mis. "now", "12m ago", "2h ago".
    function agoText(sec as Number) as String {
        return sec < 60 ? "now" : durationText(sec) + " ago";
    }

    function provider(snap as Dictionary?, key as String) as Dictionary? {
        if (snap == null) {
            return null;
        }
        var p = snap.get(key);
        return (p instanceof Dictionary) ? p : null;
    }

    //! [pct, reset] dari window "s" (sesi 5 jam) atau "w" (mingguan).
    function window(prov as Dictionary?, key as String) as Array? {
        if (prov == null) {
            return null;
        }
        var w = prov.get(key);
        return (w instanceof Array && w.size() >= 2) ? w : null;
    }

    //! Warna (fr165: AMOLED 16-bit tanpa palet tetap, jadi hex bebas). Lihat docs/desain.md.
    //! Tingkat pemakaian: aman (< 70%) hijau, menengah (70-89%) amber, hampir habis (>= 90%) merah.
    const COLOR_OK = 0x33DD77;
    const COLOR_WARN = 0xFFAA00;
    const COLOR_CRIT = 0xFF4040;
    // Versi redup (~60%) untuk data lama; dipilih manual karena bagi-dua RGB terlalu gelap di AMOLED.
    const COLOR_OK_DIM = 0x1F8547;
    const COLOR_WARN_DIM = 0x9F6A00;
    const COLOR_CRIT_DIM = 0xA02222;
    const COLOR_TEXT2 = 0xAAAAAA;  // teks kedua, umur data
    const COLOR_LABEL = 0x888888;  // label redup
    const COLOR_DIVIDER = 0x555555; // garis pemisah tipis antar angka
    const COLOR_TRACK = 0x383838;  // jalur gauge/bar kosong (masih kelihatan di luar ruangan)

    //! Warna sesuai tingkat pemakaian; data lama = warna yang sama tapi diredupkan
    //! (tingkatnya tetap kebaca, tapi jelas bukan angka terbaru). -1 = abu-abu.
    function levelColor(p as Number, stale as Boolean) as Number {
        if (p < 0) {
            return COLOR_LABEL;
        }
        if (p >= 90) {
            return stale ? COLOR_CRIT_DIM : COLOR_CRIT;
        }
        if (p >= 70) {
            return stale ? COLOR_WARN_DIM : COLOR_WARN;
        }
        return stale ? COLOR_OK_DIM : COLOR_OK;
    }

    //! Window yang menentukan "kapan bisa pakai lagi": kalau ada yang >= 90%, yang reset-nya
    //! paling lama di antara itu (mis. sesi 96% + mingguan 95% -> tunggu mingguan); kalau tidak,
    //! window yang paling penuh.
    function fullest(prov as Dictionary?) as Array? {
        var s = window(prov, "s");
        var w = window(prov, "w");
        if (pct(s) >= 90 && pct(w) >= 90) {
            return resetAt(w) > resetAt(s) ? w : s;
        }
        return pct(w) > pct(s) ? w : s;
    }

    function resetAt(w as Array?) as Number {
        return (w != null && w[1] instanceof Number) ? w[1] as Number : 0;
    }

    //! Sisa waktu reset versi ringkas untuk glance: "45m", "4h", "3d".
    function resetShort(w as Array?) as String {
        var left = resetAt(w) - Time.now().value();
        if (resetAt(w) <= 0 || left <= 0) {
            return "";
        }
        return shortDuration(left);
    }

    //! Satu satuan saja, untuk slot sempit glance: "<1m", "45m", "4h", "3d".
    function shortDuration(sec as Number) as String {
        if (sec < 60) {
            return "<1m";
        }
        if (sec < 3600) {
            return (sec / 60).format("%d") + "m";
        }
        return sec < 86400 ? (sec / 3600).format("%d") + "h" : (sec / 86400).format("%d") + "d";
    }

    //! true kalau waktu reset window sudah lewat (angka lama nggak berlaku lagi).
    function isReset(w as Array?) as Boolean {
        if (w == null) {
            return false;
        }
        var r = w[1];
        if (!(r instanceof Number)) {
            return false;
        }
        var reset = r as Number;
        return reset > 0 && reset <= Time.now().value();
    }

    //! Persen terpakai; -1 kalau nggak ada atau window sudah reset sejak data diambil.
    function pct(w as Array?) as Number {
        if (w == null || !(w[0] instanceof Number) || isReset(w)) {
            return -1;
        }
        return w[0] as Number;
    }

    function pctText(w as Array?) as String {
        var p = pct(w);
        return p < 0 ? "--" : p.format("%d") + "%";
    }

    //! Sisa waktu sampai reset, ringkas: "45m", "4h38m", "3d".
    function resetText(w as Array?) as String {
        if (w == null || !(w[1] instanceof Number) || (w[1] as Number) <= 0) {
            return "";
        }
        var left = (w[1] as Number) - Time.now().value();
        return left <= 0 ? "" : durationText(left);
    }

    //! "<1m", "45m", "2h14m", "14h" (menit dibuang mulai 10 jam supaya muat di layar bulat), "3d".
    function durationText(sec as Number) as String {
        if (sec < 60) {
            return "<1m";
        }
        if (sec < 3600) {
            return (sec / 60).format("%d") + "m";
        }
        if (sec < 86400) {
            var h = sec / 3600;
            var m = (sec % 3600) / 60;
            return h.format("%d") + "h" + (m > 0 && h < 10 ? m.format("%d") + "m" : "");
        }
        return (sec / 86400).format("%d") + "d";
    }

    function now() as Number {
        return Time.now().value();
    }

    //! Jam reset absolut, waktu lokal: "16:40" kalau hari ini, "Fri 09:00" kalau dalam seminggu,
    //! selebihnya "Dec 20". Nama hari/bulan dari Gregorian.info FORMAT_MEDIUM (ikut bahasa jam).
    function whenText(t as Number) as String {
        var i = Gregorian.info(new Time.Moment(t), Time.FORMAT_MEDIUM);
        var today = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var clock = Fetch.clockText(t);
        if (i.day == today.day && i.month.equals(today.month) && t - now() < 86400) {
            return clock;
        }
        if (t - now() < 6 * 86400) {
            return (i.day_of_week as String) + " " + clock;
        }
        return dateText(t);
    }

    //! Tanggal pendek "Dec 20".
    function dateText(t as Number) as String {
        var i = Gregorian.info(new Time.Moment(t), Time.FORMAT_MEDIUM);
        return (i.month as String) + " " + (i.day as Number).format("%d");
    }

    //! Kenapa data lama, dari dua jam berbeda di snapshot:
    //! - `rx` (waktu server menerima snapshot) sudah > 15 menit padahal pusher mengirim heartbeat tiap
    //!   10 menit -> laptop mati/tidur atau pusher nggak jalan ("Laptop off");
    //! - `rx` masih baru tapi `t` (waktu T3 terakhir mengecek) lama -> pusher jalan, T3-nya yang nggak
    //!   mengecek ("T3 closed").
    //! Cuma dipakai kalau jam sendiri baru berhasil mengambil data (< 10 menit), supaya data lama di jam
    //! karena HP putus nggak salah dituduhkan ke laptop. "" = nggak bisa dipastikan.
    function staleReason(snap as Dictionary) as String {
        var rx = snap.get("rx");
        if (!(rx instanceof Number) || (rx as Number) <= 0 || Fetch.secondsSince("ok") > 600) {
            return "";
        }
        if (now() - (rx as Number) > 900) {
            return "Laptop off";
        }
        // `t` = cek terbaru di antara provider; kalau cuma satu provider yang lama (mis. probe
        // Antigravity dibatasi T3), T3-nya tetap jalan.
        return isStale(snap) ? "T3 closed" : "";
    }

}
