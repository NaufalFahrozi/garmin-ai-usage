import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

//! Diagnostik ringan: counter fetch, latency, peak RAM per proses, baterai, error terakhir,
//! notifikasi terakhir, skip BLE, dan ring buffer 16 event terakhir. Semuanya di satu key Storage
//! "dg" (Dictionary kecil, < 2 KB, cuma Number/String/Array/Dictionary supaya persistable). Ikut ke
//! background & glance (64 KB), jadi kodenya sengaja hemat. Semua fungsi dibungkus try/catch:
//! diagnostik nggak boleh pernah menggagalkan fetch, notifikasi, atau tampilan.
//!
//! Isi "dg":
//!   ok/er      total fetch sukses (HTTP 200 + snapshot valid) / gagal
//!   bg/gl/ap   jumlah fetch per sumber (background / glance / app)
//!   nf         jumlah notifikasi yang ditampilkan
//!   nk/nt      notifikasi terakhir: "<provider c/g><jenis a/r/w><persen>" (mis. "ca93") / waktunya.
//!              Jenis: a = peringatan ambang 5h, r = reset 5h ("Ready to use"), w = reset 5h tapi 7d
//!              masih >= 90%. Persen dihilangkan kalau nggak diketahui (-1).
//!   bs         jumlah background yang melewati request karena HP terputus (BLE skip)
//!   ms/mx      latency fetch terakhir / maksimum (ms, dibatasi 0..119999)
//!   mb/mg/ma   peak System.getSystemStats().usedMemory (byte) di background / glance / app
//!   bt         baterai terakhir (0..100)
//!   le/let     kode error terakhir / waktunya (detik Unix), cuma ada kalau pernah error
//!   ec         {"<kode>" => jumlah}, maks 10 kode unik (kode baru setelah penuh nggak dicatat)
//!   ev         [[ts, src, code, ms(, prov)], ...] maks 16, TERBARU DI BELAKANG. src "b"/"g"/"a" =
//!              fetch, "n" = notifikasi (code 1 = peringatan, 2 = reset, 3 = reset tapi 7d tinggi;
//!              ms = persen; elemen ke-5 = provider "c"/"g", sejak 0.3.3)
//!
//!   ui         [hal1, hal2, hal3, START, Settings, Diagnostics, Open]: counter UI app penuh. Dihitung
//!              di memori oleh UiStats (app saja) lewat uiLive, lalu IKUT tulisan recordFetch yang memang
//!              terjadi tiap request, jadi tekan START beruntun nggak menambah tulis flash.
//! Jumlah glance tampil ada di key kecil terpisah "gs" (ditulis glance, maks sekali per tampil).
//!
//! System.println ditulis ke GARMIN/APPS/LOGS/T3GAUGE.TXT (nama PRG saat app pertama dipasang)
//! kalau file itu sudah dibuat (SDK docs Core_Topics/Debugging; `node watch/logs.mjs --enable`).
(:background :glance)
module Diag {
    const APP_VERSION = "0.3.3";
    const MAX_EV = 16;
    const MAX_EC = 10;
    //! Anggaran header X-T3G-Diag (server menolak > 256 byte; sisa 16 byte untuk jaga-jaga).
    const MAX_HDR = 240;

    //! Counter UI terkini milik app penuh (UiStats); null di background & glance.
    var uiLive as Array<Number>? = null;
    //! true kalau uiLive berubah sejak terakhir tersimpan di "dg".
    var uiDirty as Boolean = false;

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

    //! Hapus semua statistik (dipanggil menu Reset stats), termasuk counter UI di memori.
    function reset() as Void {
        uiLive = null;
        uiDirty = false;
        try {
            Application.Storage.deleteValue("dg");
            Application.Storage.deleteValue("gs");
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

    //! Background melewati request karena HP terputus. Ditulis tiap skip (tiap 5 menit selama putus),
    //! sama seringnya dengan recordFetch saat HP tersambung, jadi beban flash nggak bertambah.
    function recordSkip() as Void {
        try {
            var d = read();
            bump(d, "bs");
            store(d);
        } catch (e) {
        }
    }

    //! prov "c"/"g"; kind 1 = peringatan ambang 5h, 2 = reset 5h, 3 = reset 5h tapi 7d >= 90%;
    //! pct = persen 5h (-1 = nggak diketahui).
    function recordNotif(prov as String, kind as Number, pct as Number) as Void {
        try {
            var d = read();
            var now = Time.now().value();
            bump(d, "nf");
            d.put("nk", prov + (kind == 1 ? "a" : (kind == 2 ? "r" : "w")) + (pct >= 0 ? pct.toString() : ""));
            d.put("nt", now);
            save(d, [now, "n", kind, pct, prov]);
            System.println("[T3G " + now + "] n " + prov + kind + " " + pct + "%");
        } catch (e) {
        }
    }

    //! Nilai header X-T3G-Diag (ASCII, <= MAX_HDR byte), numpang request GET yang memang sudah ada.
    //! Pasangan key=val disusun dari prioritas tertinggi ke terendah; kalau anggaran habis, pasangan
    //! yang nggak muat dibuang UTUH (nggak pernah dipotong di tengah), jadi yang hilang duluan selalu
    //! yang prioritasnya paling rendah. Field latency/peak memory/counter opsional hanya dikirim kalau
    //! > 0 supaya nggak mengotori agregasi server; baterai dan jam jam tangan dibaca live.
    //! Urutan: identitas & counter fetch, jam (wt), error terakhir, baterai/RAM, notifikasi terakhir,
    //! latency, peak RAM, jumlah notifikasi, setelan alert, skip BLE, counter UI, histogram error,
    //! firmware. Firmware jarang berubah, jadi cuma "naik kelas" (sebelum counter UI) tiap request ke-12
    //! dan saat app dibuka; selebihnya ikut kalau masih ada sisa anggaran.
    function headerValue(src as String) as String {
        var s = "v=1;src=" + src;
        try {
            var d = read();
            var st = System.getSystemStats();
            var ok = num(d, "ok");
            var er = num(d, "er");
            s = addPart(s, ";ver=" + APP_VERSION);
            s = addPart(s, ";ok=" + ok + ";er=" + er);
            s = addPart(s, ";wt=" + Time.now().value());
            if (d.get("le") instanceof Number) {
                s = addPart(s, ";le=" + num(d, "le") + ";let=" + num(d, "let"));
            }
            s = addPart(s, ";bat=" + clampBat(st.battery));
            if (st.usedMemory > 0) { s = addPart(s, ";mem=" + st.usedMemory); }
            var nk = d.get("nk");
            if (nk instanceof String) {
                s = addPart(s, ";nk=" + nk + ";nt=" + num(d, "nt"));
            }
            s = addNum(s, d, "ms");
            s = addNum(s, d, "mx");
            s = addNum(s, d, "mb");
            s = addNum(s, d, "mg");
            s = addNum(s, d, "ma");
            s = addPart(s, ";nf=" + num(d, "nf"));
            s = addPart(s, ";al=" + (alertsOn() ? 1 : 0) + ";at=" + alertAt());
            s = addNum(s, d, "bs");
            var fw = firmware();
            var fwFirst = src.equals("a") || (ok + er) % 12 == 0;
            if (fwFirst) {
                s = addPart(s, fw);
            }
            s = addPart(s, uiParts(d));
            s = addPart(s, topErrors(d));
            if (!fwFirst) {
                s = addPart(s, fw);
            }
        } catch (e) {
        }
        return s;
    }

    //! ";fw=<major>.<minor 2 digit>;cq=<versi Connect IQ>" dari System.DeviceSettings.firmwareVersion
    //! ([major, minor]) dan monkeyVersion ([major, minor, micro]), API 1.2.0 (SDK docs
    //! Toybox/System/DeviceSettings).
    function firmware() as String {
        var ds = System.getDeviceSettings();
        var fw = ds.firmwareVersion;
        var mv = ds.monkeyVersion;
        if (fw.size() >= 2 && mv.size() >= 3) {
            return ";fw=" + fw[0] + "." + (fw[1] as Number).format("%02d") + ";cq=" + mv[0] + "." + mv[1] + "." + mv[2];
        }
        return "";
    }

    //! ";pv=<hal1>.<hal2>.<hal3>;ux=<START>.<Settings>.<Diagnostics>.<Open>.<glance>", atau "" kalau
    //! semuanya masih 0. Counter app dari uiLive (request app: nilai terkini) atau "dg" (background/
    //! glance: nilai tersimpan terakhir); glance tampil dari Storage "gs".
    function uiParts(d as Dictionary) as String {
        var ui = uiLive != null ? uiLive : d.get("ui");
        var gs = Application.Storage.getValue("gs");
        var g = (gs instanceof Number) ? gs as Number : 0;
        var a = (ui instanceof Array && ui.size() >= 7) ? ui as Array<Number> : null;
        if (a == null && g == 0) {
            return "";
        }
        var p = "";
        if (a != null) {
            p = ";pv=" + a[0] + "." + a[1] + "." + a[2] + ";ux=" + a[3] + "." + a[4] + "." + a[5] + "." + a[6] + "." + g;
        } else {
            p = ";ux=0.0.0.0." + g;
        }
        return p;
    }

    //! ";ec=<kode>x<jumlah>,..." untuk maksimal 3 kode error terbanyak (urut menurun), atau "".
    function topErrors(d as Dictionary) as String {
        var ec = d.get("ec");
        if (!(ec instanceof Dictionary) || (ec as Dictionary).size() == 0) {
            return "";
        }
        var keys = (ec as Dictionary).keys();
        var out = "";
        var used = [] as Array<String>;
        for (var n = 0; n < 3; n++) {
            var best = "";
            var bestN = 0;
            for (var i = 0; i < keys.size(); i++) {
                var k = keys[i];
                var c = (ec as Dictionary).get(k);
                if (k instanceof String && c instanceof Number && (c as Number) > bestN && used.indexOf(k) < 0) {
                    best = k as String;
                    bestN = c as Number;
                }
            }
            if (bestN == 0) {
                break;
            }
            used.add(best);
            out = out + (n == 0 ? ";ec=" : ",") + best + "x" + bestN;
        }
        return out;
    }

    //! Setelan notifikasi aktif (sama dengan Prefs.alertsOn/alertAt, yang cuma dimuat di background;
    //! dibaca langsung di sini supaya glance nggak perlu memuat Prefs).
    function alertsOn() as Boolean {
        var v = Application.Storage.getValue("nOn");
        return (v instanceof Boolean) ? v as Boolean : Config.NOTIFY;
    }

    function alertAt() as Number {
        var v = Application.Storage.getValue("nAt");
        return (v instanceof Number && (v as Number) >= 50 && (v as Number) <= 100) ? v as Number : 90;
    }

    function addNum(base as String, d as Dictionary, k as String) as String {
        var n = num(d, k);
        return n > 0 ? addPart(base, ";" + k + "=" + n) : base;
    }

    function addPart(base as String, part as String) as String {
        return base.length() + part.length() <= MAX_HDR ? base + part : base;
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
        store(d);
    }

    //! Simpan "dg", sekalian counter UI app kalau ada (satu tulisan flash, bukan dua).
    function store(d as Dictionary) as Void {
        if (uiLive != null) {
            d.put("ui", uiLive);
        }
        Application.Storage.setValue("dg", d as Dictionary<Application.Storage.KeyType, Application.Storage.ValueType>);
        uiDirty = false;
    }
}
