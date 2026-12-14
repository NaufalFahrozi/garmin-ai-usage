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
    function errorText(code as Number) as String {
        if (code == -104 || code == -2 || code == -1004) {
            return "HP putus";
        }
        if (code == -1001) {
            return "perlu https";
        }
        if (code == 401) {
            return "token salah";
        }
        if (code == 404) {
            return "belum ada data";
        }
        if (code == -9001) {
            return "URL kosong";
        }
        return "err " + code.format("%d");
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

    function pct(w as Array?) as Number {
        if (w == null || !(w[0] instanceof Number)) {
            return -1;
        }
        return w[0] as Number;
    }

    function pctText(w as Array?) as String {
        var p = pct(w);
        return p < 0 ? "--" : p.format("%d") + "%";
    }

    //! Sisa waktu sampai reset, ringkas: "45m", "4j38m", "3h".
    function resetText(w as Array?) as String {
        if (w == null || !(w[1] instanceof Number) || (w[1] as Number) <= 0) {
            return "";
        }
        var left = (w[1] as Number) - Time.now().value();
        if (left <= 0) {
            return "reset";
        }
        return durationText(left);
    }

    function durationText(sec as Number) as String {
        if (sec < 3600) {
            return (sec / 60).format("%d") + "m";
        }
        if (sec < 86400) {
            var h = sec / 3600;
            var m = (sec % 3600) / 60;
            return h.format("%d") + "j" + (m > 0 ? m.format("%d") + "m" : "");
        }
        var d = sec / 86400;
        var hh = (sec % 86400) / 3600;
        return d.format("%d") + "h" + (hh > 0 ? hh.format("%d") + "j" : "");
    }

    function pctColor(p as Number, stale as Boolean) as Number {
        if (stale || p < 0) {
            return Graphics.COLOR_LT_GRAY;
        }
        if (p >= 90) {
            return Graphics.COLOR_RED;
        }
        if (p >= 70) {
            return Graphics.COLOR_ORANGE;
        }
        return Graphics.COLOR_WHITE;
    }
}
