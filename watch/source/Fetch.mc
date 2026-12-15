import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Notifications;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;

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

    //! src = sumber request untuk diagnostik ("b" background, "g" glance, "a" app); ikut terkirim di
    //! header X-T3G-Diag (Diag.headerValue) pada GET yang sama, tanpa request tambahan.
    function request(src as String, callback as Method(responseCode as Number, data as Dictionary or String or Null) as Void) as Void {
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
        if (shouldSendDiag()) {
            headers.put("X-T3G-Diag", Diag.headerValue(src));
        }
        Communications.makeWebRequest(url, null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => headers,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, callback);
    }

    //! Fallback aman: kalau sebelumnya ditolak karena header (-200 INVALID_HTTP_HEADER_FIELDS) atau
    //! ukuran request (-102 BLE_REQUEST_TOO_LARGE), lewati header X-T3G-Diag selama 24 jam (atau
    //! sampai Reset stats) supaya jam nggak pernah gagal baca snapshot gara-gara telemetri.
    function shouldSendDiag() as Boolean {
        try {
            var err = Application.Storage.getValue("err");
            if (err instanceof Number && ((err as Number) == -200 || (err as Number) == -102)) {
                return false;
            }
            var d = Diag.read();
            var le = d.get("le");
            if (le instanceof Number && ((le as Number) == -200 || (le as Number) == -102)) {
                var letTs = Diag.num(d, "let");
                var age = Time.now().value() - letTs;
                if (letTs > 0 && age >= 0 && age < 86400) {
                    return false;
                }
            }
        } catch (e) {
        }
        return true;
    }

    //! Kode hasil untuk diagnostik: HTTP 200 tapi bukan snapshot (nggak ada "v") = ERR_BAD_PAYLOAD.
    function resultCode(responseCode as Number, data as Dictionary or String or Null) as Number {
        return (responseCode == 200 && !(data instanceof Dictionary && data.hasKey("v"))) ? ERR_BAD_PAYLOAD : responseCode;
    }

    //! Simpan snapshot kalau sukses. Kalau gagal, snapshot lama DIBIARKAN dan cuma kode error yang dicatat.
    //! Mengembalikan true hanya kalau snapshot baru diterima dan ditulis (bukan ditolak karena lebih tua
    //! atau gagal), supaya checkAlerts di background nggak memproses ulang snapshot lama.
    //! Background, glance, dan app bisa request bersamaan, jadi:
    //! - snapshot yang lebih tua (t lebih kecil) nggak menimpa yang lebih baru;
    //! - error nggak dicatat kalau ada request lain yang sukses < 60 dtk lalu (hasil request lambat yang
    //!   telat pulang nggak boleh menutupi data yang baru saja berhasil diambil).
    function persist(responseCode as Number, data as Dictionary or String or Null) as Boolean {
        try {
            if (responseCode == 200 && data instanceof Dictionary && data.hasKey("v")) {
                var old = Application.Storage.getValue("snap");
                var tNew = data.get("t");
                var tOld = (old instanceof Dictionary) ? old.get("t") : null;
                var accepted = !(tNew instanceof Number && tOld instanceof Number && (tNew as Number) < (tOld as Number));
                if (accepted) {
                    Application.Storage.setValue("snap", data as Dictionary<Application.Storage.KeyType, Application.Storage.ValueType>);
                }
                Application.Storage.setValue("ok", Time.now().value());
                if (Application.Storage.getValue("err") != null) {
                    Application.Storage.deleteValue("err");
                }
                return accepted;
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
        return false;
    }

    //! Notifikasi opsional (menu Settings di app; default Config.NOTIFY), dipanggil cuma dari background
    //! setelah snapshot baru tersimpan: sekali saat sesi 5 jam >= ambang (default 90%, bisa 80/95 dari
    //! menu), dan sekali lagi saat sesi itu sudah reset. Nggak ada request
    //! tambahan (numpang job 5 menit yang sudah ada). Notifications.showNotification: API 5.1.0, fr165
    //! didukung, butuh permission "Notifications"; sample resmi SDK "Notifications" memanggilnya dari
    //! background. https://developer.garmin.com/connect-iq/api-docs/Toybox/Notifications.html
    (:background)
    function checkAlerts(data as Dictionary) as Void {
        if (!Prefs.alertsOn() || !(Toybox has :Notifications)) {
            return;
        }
        try {
            var st = Application.Storage.getValue("al");
            var state = (st instanceof Dictionary) ? st : ({} as Dictionary<Application.Storage.KeyType, Application.Storage.ValueType>);
            // Bit 1 = state berubah, bit 2 = notifikasi ditampilkan. Notifikasi kedua di tick yang sama
            // nggak boleh memakai :dismissPrevious, supaya notifikasi Claude nggak langsung dihapus Gemini.
            var at = Prefs.alertAt();
            var r1 = alertFor(state as Dictionary, data, "c", "Claude", true, at);
            var r2 = alertFor(state as Dictionary, data, "g", "Gemini", (r1 & 2) == 0, at);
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
    //!
    //! Tampilan (layout notifikasi fr165 di simulator.json): mode preview = ikon 85x85 + judul (font small),
    //! subTitle nggak tampil; dibuka = ikon 56x56 + judul + body (font tiny, bisa scroll). Jadi judul dibuat
    //! dua baris yang cukup dibaca sekilas, detail lengkap masuk body, dan ikonnya bitmap 85x85 buatan
    //! watch/tools/make-notif-icons.py (logo provider di dalam cincin, sama seperti app).
    (:background)
    function alertFor(state as Dictionary, data as Dictionary, key as String, name as String, dismiss as Boolean, at as Number) as Number {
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
            (prev as Number) == -1 ||
            ((prev as Number) > 0 && (
                (mark == -1 && (prev as Number) > now) ||
                (mark > 0 && ((mark - (prev as Number)).abs() < 600))
            )));
        // Limit mingguan yang waktu reset-nya belum lewat (-1 kalau nggak ada / sudah lewat).
        var w = prov.get("w");
        var pw = -1;
        var wReset = 0;
        if (w instanceof Array && w.size() >= 2 && w[0] instanceof Number) {
            var wr = w[1];
            if (!(wr instanceof Number && (wr as Number) > 0 && (wr as Number) <= now)) {
                pw = w[0] as Number;
                wReset = (wr instanceof Number) ? wr as Number : 0;
            }
        }
        if (p >= at && (reset == 0 || reset > now)) {
            if (!same) {
                // Judul = yang terbaca sekilas di preview; body (cuma tampil saat dibuka, di bawah judul)
                // nggak mengulang judul: jam reset, mingguan, info tambahan, provider satunya.
                var body = (reset > now) ? "Back at " + clockText(reset) : "";
                body = joinLine(body, weekText(pw, wReset, now));
                body = joinLine(body, extraText(prov, key, true));
                body = joinLine(body, otherText(data, key, now));
                showNotif(
                    name + " · " + p.format("%d") + "%\n" + (reset > now ? "5h resets " + shortDuration(reset - now) : "5h limit high"),
                    "5h limit", alertIcon(key, p), body, dismiss);
                Diag.recordNotif(1, p);
                state.put(key, mark);
                return 3;
            }
            // Sebelumnya waktu reset belum diketahui (-1), sekarang sudah ada -> simpan diam-diam supaya
            // notifikasi reset tetap bisa terpicu saat waktunya lewat tanpa spam alert kedua.
            if (prev instanceof Number && (prev as Number) == -1 && mark > 0) {
                state.put(key, mark);
                return 1;
            }
            return 0;
        }
        // Reset: waktu reset yang diperingatkan sudah lewat, atau persen turun jelas (persen -1 = nggak
        // diketahui, bukan tanda reset).
        if (prev instanceof Number && (((prev as Number) > 0 && (prev as Number) <= now) || (p >= 0 && p < 50))) {
            // Jangan bilang "lega" kalau limit mingguan (yang belum lewat waktu reset-nya) masih hampir habis.
            var weekHigh = pw >= 90;
            // Kalau reset terpicu oleh prev <= now tapi snapshot belum di-refresh (reset <= now),
            // jangan tampilkan persen 5h basi di bawah judul "Ready to use".
            var pFresh = (reset > 0 && reset <= now) ? -1 : p;
            var info = (pFresh >= 0) ? "5h " + pFresh.format("%d") + "%" + (reset > now ? " · next " + clockText(reset) : "") : "";
            info = joinLine(info, weekText(pw, wReset, now));
            info = joinLine(info, extraText(prov, key, false));
            if (weekHigh) {
                info = joinLine(info, otherText(data, key, now));
            }
            showNotif(
                name + " 5h reset\n" + (weekHigh ? "7d still " + pw.format("%d") + "%" : "Ready to use"),
                weekHigh ? "7d limit high" : "5h reset", resetIcon(key, weekHigh), info, dismiss);
            Diag.recordNotif(2, pFresh);
            state.remove(key);
            return 3;
        }
        return 0;
    }

    //! Panggil Notifications.showNotification dengan fallback tanpa :icon kalau device/background
    //! menolak resource ikon (supaya notifikasi nggak gagal diam-diam).
    (:background)
    function showNotif(title as String, subTitle as String, icon as ResourceId, body as String, dismiss as Boolean) as Void {
        try {
            Notifications.showNotification(title, subTitle, {:icon => icon, :body => body, :dismissPrevious => dismiss});
        } catch (e) {
            Notifications.showNotification(title, subTitle, {:body => body, :dismissPrevious => dismiss});
        }
    }

    (:background)
    function joinLine(a as String, b as String) as String {
        if (b.length() == 0) {
            return a;
        }
        return a.length() == 0 ? b : a + "\n" + b;
    }

    //! "7d 78% · in 2d 5h" (kosong kalau nggak diketahui).
    (:background)
    function weekText(pw as Number, wReset as Number, now as Number) as String {
        if (pw < 0) {
            return "";
        }
        return "7d " + pw.format("%d") + "%" + (wReset > now ? " · in " + shortDuration(wReset - now) : "");
    }

    //! Reset credit Claude (saat alert juga "0 reset credits": langsung menjawab "bisa pakai credit?"),
    //! atau kuota Claude/GPT via Antigravity.
    (:background)
    function extraText(prov as Dictionary, key as String, alert as Boolean) as String {
        if (key.equals("c")) {
            var r = prov.get("r");
            if (r instanceof Number && ((r as Number) > 0 || (alert && (r as Number) == 0))) {
                return (r as Number).format("%d") + ((r as Number) == 1 ? " reset credit" : " reset credits");
            }
        } else {
            var o = prov.get("o");
            if (o instanceof Array && o.size() >= 2) {
                var a = (o[0] instanceof Number) ? o[0] as Number : -1;
                var b = (o[1] instanceof Number) ? o[1] as Number : -1;
                if (a > 0 || b >= 70) {
                    var t = "Claude/GPT " + (a >= 0 ? a.format("%d") + "%" : "--");
                    if (b >= 70) {
                        t += "/" + b.format("%d") + "%";
                    }
                    return t;
                }
            }
        }
        return "";
    }

    //! Sesi 5 jam provider satunya (yang belum lewat waktu reset-nya), supaya kelihatan cadangannya.
    (:background)
    function otherText(data as Dictionary, key as String, now as Number) as String {
        var other = key.equals("c") ? "g" : "c";
        var prov = data.get(other);
        if (prov instanceof Dictionary) {
            var s = prov.get("s");
            if (s instanceof Array && s.size() >= 1 && s[0] instanceof Number && (s[0] as Number) >= 0) {
                if (s.size() >= 2 && s[1] instanceof Number && (s[1] as Number) > 0 && (s[1] as Number) <= now) {
                    return "";
                }
                return (other.equals("c") ? "Claude" : "Gemini") + " 5h " + (s[0] as Number).format("%d") + "%";
            }
        }
        return "";
    }

    //! Ikon peringatan: amber 82% (< 90%, saat ambang 80%), merah 92% (90-99%), atau penuh (100%).
    (:background)
    function alertIcon(key as String, p as Number) as ResourceId {
        if (key.equals("c")) {
            if (p >= 100) {
                return Rez.Drawables.NotifClaudeFull;
            }
            return p >= 90 ? Rez.Drawables.NotifClaudeCrit : Rez.Drawables.NotifClaudeWarn;
        }
        if (p >= 100) {
            return Rez.Drawables.NotifGeminiFull;
        }
        return p >= 90 ? Rez.Drawables.NotifGeminiCrit : Rez.Drawables.NotifGeminiWarn;
    }

    //! Ikon reset: panah refresh hijau, atau kuning kalau limit mingguan masih >= 90%.
    (:background)
    function resetIcon(key as String, weekHigh as Boolean) as ResourceId {
        if (key.equals("c")) {
            return weekHigh ? Rez.Drawables.NotifClaudeResetW : Rez.Drawables.NotifClaudeReset;
        }
        return weekHigh ? Rez.Drawables.NotifGeminiResetW : Rez.Drawables.NotifGeminiReset;
    }

    //! Jam lokal "14:35" (atau "2:35 PM" kalau jam diset 12 jam).
    (:background)
    function clockText(t as Number) as String {
        var i = Gregorian.info(new Time.Moment(t), Time.FORMAT_SHORT);
        var h = i.hour as Number;
        var m = (i.min as Number).format("%02d");
        if (System.getDeviceSettings().is24Hour) {
            return h.format("%02d") + ":" + m;
        }
        return (h % 12 == 0 ? 12 : h % 12).format("%d") + ":" + m + (h < 12 ? " AM" : " PM");
    }

    //! "45m" / "1h19m" / "3d5h" / "<1m".
    (:background)
    function shortDuration(sec as Number) as String {
        if (sec < 60) {
            return "<1m";
        }
        if (sec < 3600) {
            return (sec / 60).format("%d") + "m";
        }
        if (sec < 86400) {
            var m = (sec % 3600) / 60;
            return (sec / 3600).format("%d") + "h" + (m > 0 ? m.format("%d") + "m" : "");
        }
        var h = (sec % 86400) / 3600;
        return (sec / 86400).format("%d") + "d" + (h > 0 ? h.format("%d") + "h" : "");
    }
}
