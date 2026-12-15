import Toybox.Application;
import Toybox.Lang;
import Toybox.Notifications;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;

//! Notifikasi opsional (menu Settings di app; default Config.NOTIFY), dipanggil cuma dari background
//! setelah snapshot diterima: sekali saat sesi 5 jam >= ambang (default 90%, bisa 80/95 dari menu),
//! dan sekali lagi saat sesi itu sudah reset. Nggak ada request tambahan (numpang job 5 menit yang
//! sudah ada). Notifications.showNotification: API 5.1.0, fr165 didukung, butuh permission
//! "Notifications"; sample resmi SDK "Notifications" memanggilnya dari background.
//! https://developer.garmin.com/connect-iq/api-docs/Toybox/Notifications.html
//!
//! Sengaja (:background) saja, bukan (:background :glance) seperti Fetch, supaya ~3 KB bytecode
//! notifikasi nggak ikut termuat di glance. Helper format waktu di sini juga dipakai app penuh
//! (app memuat semua kode).
//!
//! Isi Storage "al": "c"/"g" = waktu reset window yang sudah diberi peringatan (-1 kalau nggak
//! diketahui), "m" = bit provider yang notifikasinya mungkin masih ada di jam (1 Claude, 2 Gemini),
//! "mt" = waktu notifikasi terakhir.
(:background)
module Alerts {
    //! Notifikasi provider lain yang lebih tua dari ini dianggap sudah basi (window 5 jamnya sudah
    //! lewat), jadi boleh ikut terhapus :dismissPrevious.
    const KEEP_SEC = 18000;

    function check(data as Dictionary) as Void {
        if (!Prefs.alertsOn() || !(Toybox has :Notifications)) {
            return;
        }
        var state = {} as Dictionary;
        try {
            var st = Application.Storage.getValue("al");
            if (st instanceof Dictionary) {
                state = st as Dictionary;
            }
        } catch (e) {
        }
        var at = Prefs.alertAt();
        // Tiap provider dicoba terpisah: exception di satu provider nggak boleh membuat state provider
        // lain (yang notifikasinya sudah tampil) batal disimpan, karena itu memicu notifikasi dobel
        // 5 menit kemudian.
        var changed = false;
        try {
            changed = alertFor(state, data, "c", "Claude", at);
        } catch (e) {
        }
        try {
            changed = alertFor(state, data, "g", "Gemini", at) || changed;
        } catch (e) {
        }
        if (changed) {
            try {
                Application.Storage.setValue("al", state as Dictionary<Application.Storage.KeyType, Application.Storage.ValueType>);
            } catch (e) {
            }
        }
    }

    //! Mengembalikan true kalau state berubah. state[key] hanya ditulis setelah notifikasi benar-benar
    //! tampil, jadi kalau showNotification gagal, alert dicoba lagi di tick berikutnya (bukan hilang,
    //! bukan dobel).
    //! Window dianggap sama kalau waktu reset-nya bergeser < 10 menit (T3 bisa menghitung ulang
    //! beberapa detik); window 5 jam berikutnya pasti berjarak jauh lebih dari itu.
    //!
    //! Tampilan (layout notifikasi fr165 di simulator.json): mode preview = ikon 85x85 + judul (font small),
    //! subTitle nggak tampil; dibuka = ikon 56x56 + judul + body (font tiny, bisa scroll). Jadi judul dibuat
    //! dua baris yang cukup dibaca sekilas, detail lengkap masuk body, dan ikonnya bitmap 85x85 buatan
    //! watch/tools/make-notif-icons.py (logo provider di dalam cincin, sama seperti app).
    function alertFor(state as Dictionary, data as Dictionary, key as String, name as String, at as Number) as Boolean {
        var prov = data.get(key);
        if (!(prov instanceof Dictionary)) {
            return false;
        }
        var s = prov.get("s");
        if (!(s instanceof Array) || s.size() < 2 || !(s[0] instanceof Number) || !(s[1] instanceof Number)) {
            return false;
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
            // Waktu reset nggak diketahui: persen tinggi dari data basi bisa saja sudah reset, jadi
            // peringatan cuma dikirim kalau T3 baru saja mengecek provider ini (<= 30 menit).
            if (reset == 0 && !fresh(prov, data, now)) {
                return false;
            }
            if (!same) {
                // Judul = yang terbaca sekilas di preview; body (cuma tampil saat dibuka, di bawah judul)
                // nggak mengulang judul: jam reset, mingguan, info tambahan, provider satunya.
                var body = (reset > now) ? "Back at " + clockText(reset) : "";
                body = joinLine(body, weekText(pw, wReset, now));
                body = joinLine(body, extraText(prov, key, true));
                body = joinLine(body, otherText(data, key, now));
                if (!show(state, key, now,
                        name + " · " + p.format("%d") + "%\n" + (reset > now ? "5h resets " + shortDuration(reset - now) : "5h limit high"),
                        "5h limit", alertIcon(key, p), body)) {
                    return false;
                }
                state.put(key, mark);
                Diag.recordNotif(1, p);
                return true;
            }
            // Sebelumnya waktu reset belum diketahui (-1), sekarang sudah ada -> simpan diam-diam supaya
            // notifikasi reset tetap bisa terpicu saat waktunya lewat tanpa spam alert kedua.
            if (prev instanceof Number && (prev as Number) == -1 && mark > 0) {
                state.put(key, mark);
                return true;
            }
            return false;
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
            if (!show(state, key, now,
                    name + " 5h reset\n" + (weekHigh ? "7d still " + pw.format("%d") + "%" : "Ready to use"),
                    weekHigh ? "7d limit high" : "5h reset", resetIcon(key, weekHigh), info)) {
                return false;
            }
            state.remove(key);
            Diag.recordNotif(2, pFresh);
            return true;
        }
        return false;
    }

    //! true kalau T3 mengecek provider ini <= 30 menit lalu (`k`, fallback `t` snapshot).
    function fresh(prov as Dictionary, data as Dictionary, now as Number) as Boolean {
        var k = prov.get("k");
        if (!(k instanceof Number) || (k as Number) <= 0) {
            k = data.get("t");
        }
        return k instanceof Number && (k as Number) > 0 && now - (k as Number) <= 1800;
    }

    //! :dismissPrevious menghapus SEMUA notifikasi app ini yang masih ada (dan default-nya true kalau
    //! nggak diisi; SDK docs Toybox/Notifications showNotification). Jadi true cuma dipakai kalau
    //! notifikasi yang mungkin masih ada hanya milik provider yang sama (alert lamanya memang basi);
    //! kalau ada notifikasi provider lain yang belum lewat KEEP_SEC, dipakai false supaya nggak ikut
    //! terhapus sebelum dibaca.
    function show(state as Dictionary, key as String, now as Number, title as String, subTitle as String,
            icon as ResourceId, body as String) as Boolean {
        var bit = key.equals("c") ? 1 : 2;
        var m = state.get("m");
        var mt = state.get("mt");
        var mask = (m instanceof Number) ? m as Number : 0;
        if (!(mt instanceof Number) || now - (mt as Number) > KEEP_SEC || now < (mt as Number)) {
            mask = 0;
        }
        var dismiss = (mask & (3 - bit)) == 0;
        if (!post(title, subTitle, icon, body, dismiss)) {
            return false;
        }
        state.put("m", dismiss ? bit : (mask | bit));
        state.put("mt", now);
        return true;
    }

    //! Notifications.showNotification dengan fallback tanpa :icon kalau device/background menolak
    //! resource ikon. false kalau dua-duanya gagal (exception nggak pernah keluar dari sini).
    function post(title as String, subTitle as String, icon as ResourceId, body as String, dismiss as Boolean) as Boolean {
        try {
            Notifications.showNotification(title, subTitle, {:icon => icon, :body => body, :dismissPrevious => dismiss});
            return true;
        } catch (e) {
        }
        try {
            Notifications.showNotification(title, subTitle, {:body => body, :dismissPrevious => dismiss});
            return true;
        } catch (e) {
        }
        return false;
    }

    function joinLine(a as String, b as String) as String {
        if (b.length() == 0) {
            return a;
        }
        return a.length() == 0 ? b : a + "\n" + b;
    }

    //! "7d 78% · in 2d 5h" (kosong kalau nggak diketahui).
    function weekText(pw as Number, wReset as Number, now as Number) as String {
        if (pw < 0) {
            return "";
        }
        return "7d " + pw.format("%d") + "%" + (wReset > now ? " · in " + shortDuration(wReset - now) : "");
    }

    //! Reset credit Claude (saat alert juga "0 reset credits": langsung menjawab "bisa pakai credit?"),
    //! atau kuota Claude/GPT via Antigravity.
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
    function resetIcon(key as String, weekHigh as Boolean) as ResourceId {
        if (key.equals("c")) {
            return weekHigh ? Rez.Drawables.NotifClaudeResetW : Rez.Drawables.NotifClaudeReset;
        }
        return weekHigh ? Rez.Drawables.NotifGeminiResetW : Rez.Drawables.NotifGeminiReset;
    }

    //! Jam lokal "14:35" (atau "2:35 PM" kalau jam diset 12 jam). Dipakai juga app penuh (Fmt.whenText).
    function clockText(t as Number) as String {
        var i = Gregorian.info(new Time.Moment(t), Time.FORMAT_SHORT);
        var h = i.hour as Number;
        var m = (i.min as Number).format("%02d");
        if (System.getDeviceSettings().is24Hour) {
            return h.format("%02d") + ":" + m;
        }
        return (h % 12 == 0 ? 12 : h % 12).format("%d") + ":" + m + (h < 12 ? " AM" : " PM");
    }

    //! "45m" / "1h19m" / "3d5h" / "<1m". Dipakai juga app penuh (halaman detail, menu Diagnostics).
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
