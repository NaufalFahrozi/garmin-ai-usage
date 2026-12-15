import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

//! Diagnostik ringan: counter fetch, latency, peak RAM per proses, baterai, error terakhir, dan
//! ring buffer 16 event terakhir. Semuanya di satu key Storage "dg" (Dictionary kecil, < 2 KB,
//! cuma Number/String/Array/Dictionary supaya persistable). Ikut ke background & glance (64 KB),
//! jadi kodenya sengaja hemat. Semua fungsi dibungkus try/catch: diagnostik nggak boleh pernah
//! menggagalkan fetch, notifikasi, atau tampilan.
//!
//! Isi "dg":
//!   ok/er      total fetch sukses (HTTP 200 + snapshot valid) / gagal
//!   bg/gl/ap   jumlah fetch per sumber (background / glance / app)
//!   nf         jumlah notifikasi yang ditampilkan
//!   ms/mx      latency fetch terakhir / maksimum (ms, dibatasi 0..119999)
//!   mb/mg/ma   peak System.getSystemStats().usedMemory (byte) di background / glance / app
//!   bt         baterai terakhir (0..100)
//!   le/let     kode error terakhir / waktunya (detik Unix), cuma ada kalau pernah error
//!   ec         {"<kode>" => jumlah}, maks 10 kode unik (kode baru setelah penuh nggak dicatat)
//!   ev         [[ts, src, code, ms], ...] maks 16, TERBARU DI BELAKANG. src "b"/"g"/"a" = fetch,
//!              "n" = notifikasi (code 1 = peringatan, 2 = reset; ms = persen)
//!
//! System.println ditulis ke GARMIN/APPS/LOGS/T3GAUGE.TXT di jam asli kalau file itu sudah dibuat
//! (SDK docs Core_Topics/Debugging; `node watch/logs.mjs --enable`).
(:background :glance)
module Diag {
    const APP_VERSION = "0.3.2";
    const MAX_EV = 16;
    const MAX_EC = 10;

    //! Isi Storage "dg", atau {} kalau kosong/rusak.
    function read() as Dictionary {
        try {
            var d = Application.Storage.getValue("dg");
            if (d instanceof Dictionary) {
                return d as Dictionary;
            }
        } catch (e) {
        }
        return {};
    }

    function reset() as Void {
        try {
            Application.Storage.deleteValue("dg");
        } catch (e) {
        }
    }

    //! Nilai Number di d[k], atau 0.
    function num(d as Dictionary, k as String) as Number {
        var v = d.get(k);
        return (v instanceof Number) ? v as Number : 0;
    }

    function recordFetch(src as String, code as Number, durationMs as Number) as Void {
        try {
            var d = read();
            var ms = durationMs < 0 ? 0 : (durationMs >= 120000 ? 119999 : durationMs);
            var now = Time.now().value();
            var st = System.getSystemStats();
            var used = st.usedMemory;
            var bat = clampBat(st.battery);
            var ok = code == 200;
            bump(d, ok ? "ok" : "er");
            bump(d, src.equals("b") ? "bg" : (src.equals("g") ? "gl" : "ap"));
            d.put("ms", ms);
            if (ms > num(d, "mx")) {
                d.put("mx", ms);
            }
            var mk = src.equals("b") ? "mb" : (src.equals("g") ? "mg" : "ma");
            if (used > num(d, mk)) {
                d.put(mk, used);
            }
            d.put("bt", bat);
            if (!ok) {
                d.put("le", code);
                d.put("let", now);
                var ec = d.get("ec");
                if (!(ec instanceof Dictionary)) {
                    ec = {};
                }
                var k = code.toString();
                if ((ec as Dictionary).hasKey(k) || (ec as Dictionary).size() < MAX_EC) {
                    (ec as Dictionary).put(k, num(ec as Dictionary, k) + 1);
                }
                d.put("ec", ec);
            }
            save(d, [now, src, code, ms]);
            System.println("[T3G " + now + "] " + src + " " + code + " " + ms + "ms mem=" + used + "/" + st.totalMemory + " bat=" + bat + "%");
        } catch (e) {
        }
    }

    //! kind 1 = notifikasi peringatan, 2 = notifikasi reset; pct = persen sesi (-1 = nggak diketahui).
    function recordNotif(kind as Number, pct as Number) as Void {
        try {
            var d = read();
            var now = Time.now().value();
            bump(d, "nf");
            save(d, [now, "n", kind, pct]);
            System.println("[T3G " + now + "] n " + kind + " " + pct + "%");
        } catch (e) {
        }
    }

    //! Nilai header X-T3G-Diag (ASCII, <= 200 byte), numpang request GET yang memang sudah ada.
    //! Field latency/peak memory hanya dikirim kalau > 0 supaya nggak mengotori agregasi server;
    //! baterai dibaca live dari System.getSystemStats(); pemotongan dilakukan per pasangan key=val.
    function headerValue(src as String) as String {
        var s = "v=1;src=" + src;
        try {
            var d = read();
            var st = System.getSystemStats();
            s = addPart(s, ";ok=" + num(d, "ok"));
            s = addPart(s, ";er=" + num(d, "er"));
            var ms = num(d, "ms");
            if (ms > 0) { s = addPart(s, ";ms=" + ms); }
            var mx = num(d, "mx");
            if (mx > 0) { s = addPart(s, ";mx=" + mx); }
            if (st.usedMemory > 0) { s = addPart(s, ";mem=" + st.usedMemory); }
            var mb = num(d, "mb");
            if (mb > 0) { s = addPart(s, ";mb=" + mb); }
            var mg = num(d, "mg");
            if (mg > 0) { s = addPart(s, ";mg=" + mg); }
            var ma = num(d, "ma");
            if (ma > 0) { s = addPart(s, ";ma=" + ma); }
            s = addPart(s, ";bat=" + clampBat(st.battery));
            s = addPart(s, ";nf=" + num(d, "nf"));
            s = addPart(s, ";ver=" + APP_VERSION);
            if (d.get("le") instanceof Number) {
                var lePart = ";le=" + num(d, "le") + ";let=" + num(d, "let");
                s = addPart(s, lePart);
            }
        } catch (e) {
        }
        return s;
    }

    function addPart(base as String, part as String) as String {
        return base.length() + part.length() <= 200 ? base + part : base;
    }

    function clampBat(raw as Float) as Number {
        var b = (raw + 0.5).toNumber();
        return b < 0 ? 0 : (b > 100 ? 100 : b);
    }

    function bump(d as Dictionary, k as String) as Void {
        d.put(k, num(d, k) + 1);
    }

    //! Tambah event ke ring buffer (terbaru di belakang, buang yang paling lama) lalu simpan.
    function save(d as Dictionary, ev as Array) as Void {
        var list = d.get("ev");
        var a = (list instanceof Array) ? list as Array : [];
        if (a.size() >= MAX_EV) {
            a = a.slice(a.size() - MAX_EV + 1, null);
        }
        a.add(ev);
        d.put("ev", a);
        Application.Storage.setValue("dg", d as Dictionary<Application.Storage.KeyType, Application.Storage.ValueType>);
    }
}
