import Toybox.Application;
import Toybox.Background;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;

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
        if (!(t instanceof Number)) {
            return 999999;
        }
        return Time.now().value() - t;
    }

    function isStale(snap as Dictionary?) as Boolean {
        return snap == null || ageSec(snap) > STALE_SEC;
    }

    //! Umur data satu provider (detik) dari `k`; fallback ke umur snapshot.
    function providerAgeSec(snap as Dictionary, prov as Dictionary?) as Number {
        var k = (prov != null) ? prov.get("k") : null;
        return (k instanceof Number) ? Time.now().value() - k : ageSec(snap);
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

    //! Label singkat untuk kode error terakhir (kode Communications atau HTTP dari endpoint).
    //! Teks UI di jam: bahasa Inggris, sependek mungkin (keputusan Nopal, lihat docs/desain.md).
    function errorText(code as Number) as String {
        if (code == -104 || code == -2 || code == -1004 || code == -1) {
            return "Offline";           // HP/Garmin Connect nggak tersambung
        }
        if (code == -300 || code == -3) {
            return "Timeout";
        }
        if (code == -1001) {
            return "No HTTPS";
        }
        if (code == -400 || code == -1002 || code == -9002) {
            return "Bad data";
        }
        if (code == 401 || code == 403) {
            return "Auth failed";
        }
        if (code == 404) {
            return "No data";           // endpoint belum pernah menerima snapshot dari pusher
        }
        if (code >= 500) {
            return "Server error";
        }
        if (code == -9001) {
            return "No URL";
        }
        return "Error " + code.format("%d");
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
        if (left < 3600) {
            return (left / 60).format("%d") + "m";
        }
        return left < 86400 ? (left / 3600).format("%d") + "h" : (left / 86400).format("%d") + "d";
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

    function durationText(sec as Number) as String {
        if (sec < 3600) {
            return (sec / 60).format("%d") + "m";
        }
        if (sec < 86400) {
            var h = sec / 3600;
            var m = (sec % 3600) / 60;
            return h.format("%d") + "h" + (m > 0 ? m.format("%d") + "m" : "");
        }
        return (sec / 86400).format("%d") + "d";
    }

}
