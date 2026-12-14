import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Notifications;
import Toybox.Time;

//! Request snapshot ke endpoint dan simpan hasilnya. Dipakai background service (tiap 5 menit),
//! glance (saat tampil, dibatasi GLANCE_MIN_SEC) dan app penuh (saat dibuka + tombol START).
//! Glance boleh makeWebRequest: "Most functionality supported in Widget is still supported when
//! running as a Glance, such as accessing application storage and making web requests"
//! (SDK docs Core_Topics/Glances, https://developer.garmin.com/connect-iq/core-topics/glances/),
//! dan Toybox.Communications tercantum untuk konteks Glance di halaman API-nya.
(:background :glance)
module Fetch {
    const ERR_NO_URL = -9001;       // kode lokal: Config.SNAPSHOT_URL kosong
    const ERR_BAD_PAYLOAD = -9002;  // kode lokal: HTTP 200 tapi bukan snapshot (nggak ada "v")
    const GLANCE_MIN_SEC = 60;      // glance request paling sering tiap 60 dtk (dari percobaan terakhir)
    const APP_MIN_SEC = 10;         // app nggak auto-refresh kalau baru sukses < 10 dtk lalu

    //! Detik sejak waktu yang disimpan di key Storage ("at" = percobaan terakhir, "ok" = sukses terakhir).
    //! Kalau jam sempat mundur (selisih negatif), dianggap sudah lama supaya refresh nggak terblokir.
    function secondsSince(key as String) as Number {
        var t = Application.Storage.getValue(key);
        if (!(t instanceof Number)) {
            return 999999;
        }
        var d = Time.now().value() - t;
        return d < 0 ? 999999 : d;
    }

    function request(callback as Method(responseCode as Number, data as Dictionary or String or Null) as Void) as Void {
        try {
            Application.Storage.setValue("at", Time.now().value());
        } catch (e) {
        }
        var url = Config.SNAPSHOT_URL;
        if (url.length() == 0) {
            callback.invoke(ERR_NO_URL, null);
            return;
        }
        // Read token lewat header Authorization (didukung endpoint/README.md), bukan query ?t=,
        // supaya token nggak ikut tercatat di log URL.
        var headers = {"Accept" => "application/json"} as Dictionary<String, String>;
        var token = Config.READ_TOKEN;
        if (token.length() > 0) {
            headers.put("Authorization", "Bearer " + token);
        }
        Communications.makeWebRequest(url, null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => headers,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, callback);
    }

    //! Simpan snapshot kalau sukses. Kalau gagal, snapshot lama DIBIARKAN dan cuma kode error yang dicatat.
    //! Background, glance, dan app bisa request bersamaan, jadi:
    //! - snapshot yang lebih tua (t lebih kecil) nggak menimpa yang lebih baru;
    //! - error nggak dicatat kalau ada request lain yang sukses < 60 dtk lalu (hasil request lambat yang
    //!   telat pulang nggak boleh menutupi data yang baru saja berhasil diambil).
    function persist(responseCode as Number, data as Dictionary or String or Null) as Void {
        try {
            if (responseCode == 200 && data instanceof Dictionary && data.hasKey("v")) {
                var old = Application.Storage.getValue("snap");
                var tNew = data.get("t");
                var tOld = (old instanceof Dictionary) ? old.get("t") : null;
                if (!(tNew instanceof Number && tOld instanceof Number && (tNew as Number) < (tOld as Number))) {
                    Application.Storage.setValue("snap", data as Dictionary<Application.Storage.KeyType, Application.Storage.ValueType>);
                }
                Application.Storage.setValue("ok", Time.now().value());
                if (Application.Storage.getValue("err") != null) {
                    Application.Storage.deleteValue("err");
                }
            } else if (secondsSince("ok") >= 60) {
                var code = responseCode == 200 ? ERR_BAD_PAYLOAD : responseCode;
                var prev = Application.Storage.getValue("err");
                if (!(prev instanceof Number) || prev != code) {
                    Application.Storage.setValue("err", code);
                }
            }
        } catch (e) {
            // Storage penuh/gagal: biarkan data lama.
        }
    }

    //! Notifikasi opsional (Config.NOTIFY), dipanggil cuma dari background setelah snapshot baru tersimpan:
    //! sekali saat sesi 5 jam >= 90%, dan sekali lagi saat sesi itu sudah reset. Nggak ada request
    //! tambahan (numpang job 5 menit yang sudah ada). Notifications.showNotification: API 5.1.0, fr165
    //! didukung, butuh permission "Notifications"; sample resmi SDK "Notifications" memanggilnya dari
    //! background. https://developer.garmin.com/connect-iq/api-docs/Toybox/Notifications.html
    (:background)
    function checkAlerts(data as Dictionary) as Void {
        if (!Config.NOTIFY || !(Toybox has :Notifications)) {
            return;
        }
        try {
            var st = Application.Storage.getValue("al");
            var state = (st instanceof Dictionary) ? st : ({} as Dictionary<Application.Storage.KeyType, Application.Storage.ValueType>);
            // Bit 1 = state berubah, bit 2 = notifikasi ditampilkan. Notifikasi kedua di tick yang sama
            // nggak boleh memakai :dismissPrevious, supaya notifikasi Claude nggak langsung dihapus Gemini.
            var r1 = alertFor(state as Dictionary, data, "c", "Claude", true);
            var r2 = alertFor(state as Dictionary, data, "g", "Gemini", (r1 & 2) == 0);
            if (((r1 | r2) & 1) != 0) {
                Application.Storage.setValue("al", state as Dictionary<Application.Storage.KeyType, Application.Storage.ValueType>);
            }
        } catch (e) {
            // Notifikasi cuma bonus; jangan sampai menggagalkan background.
        }
    }

    //! state[key] = waktu reset window yang sudah diberi peringatan (-1 kalau waktu reset nggak diketahui).
    //! Window dianggap sama kalau waktu reset-nya bergeser < 10 menit (T3 bisa menghitung ulang
    //! beberapa detik); window 5 jam berikutnya pasti berjarak jauh lebih dari itu.
    (:background)
    function alertFor(state as Dictionary, data as Dictionary, key as String, name as String, dismiss as Boolean) as Number {
        var prov = data.get(key);
        if (!(prov instanceof Dictionary)) {
            return 0;
        }
        var s = prov.get("s");
        if (!(s instanceof Array) || s.size() < 2 || !(s[0] instanceof Number) || !(s[1] instanceof Number)) {
            return 0;
        }
        var p = s[0] as Number;
        var reset = s[1] as Number;
        var now = Time.now().value();
        var mark = (reset > 0) ? reset : -1;
        var prev = state.get(key);
        var same = (prev instanceof Number) && (
            ((prev as Number) == -1 && mark == -1) ||
            ((prev as Number) > 0 && mark > 0 && ((mark - (prev as Number)).abs() < 600)));
        // Judul dua baris memuat waktu reset: di layar notifikasi fr165 (simulator) cuma judul yang langsung
        // terlihat, subTitle nggak. "\n" dirender sebagai baris baru di simulator; belum dicek di jam asli.
        if (p >= 90 && (reset == 0 || reset > now) && !same) {
            Notifications.showNotification(
                reset > now ? name + " 5h " + p.format("%d") + "%\nresets in " + shortDuration(reset - now) : name + " 5h " + p.format("%d") + "%",
                "5-hour limit", {:dismissPrevious => dismiss});
            state.put(key, mark);
            return 3;
        }
        // Reset: waktu reset yang diperingatkan sudah lewat, atau persen turun jelas (persen -1 = nggak
        // diketahui, bukan tanda reset).
        if (prev instanceof Number && (((prev as Number) > 0 && (prev as Number) <= now) || (p >= 0 && p < 50))) {
            // Jangan bilang "lega" kalau limit mingguan (yang belum lewat waktu reset-nya) masih hampir habis.
            var w = prov.get("w");
            var pw = -1;
            if (w instanceof Array && w.size() >= 2 && w[0] instanceof Number) {
                var wr = w[1];
                if (!(wr instanceof Number && (wr as Number) > 0 && (wr as Number) <= now)) {
                    pw = w[0] as Number;
                }
            }
            Notifications.showNotification(
                pw >= 90 ? name + " 5h reset\nweek still " + pw.format("%d") + "%" : name + " 5h reset\nlimit is back",
                pw >= 90 ? "Weekly limit still high" : "Session limit is back", {:dismissPrevious => dismiss});
            state.remove(key);
            return 3;
        }
        return 0;
    }

    //! "45m" / "1h19m" / "<1m" (menit dibuang mulai 10 jam supaya tetap pendek).
    (:background)
    function shortDuration(sec as Number) as String {
        if (sec < 60) {
            return "<1m";
        }
        if (sec < 3600) {
            return (sec / 60).format("%d") + "m";
        }
        var h = sec / 3600;
        var m = (sec % 3600) / 60;
        return h.format("%d") + "h" + (m > 0 && h < 10 ? m.format("%d") + "m" : "");
    }
}
