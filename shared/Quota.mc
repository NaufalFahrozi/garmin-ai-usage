import Toybox.Lang;

//! Logika kuota murni, dipakai app T3 Gauge (menerbitkan complication) dan watch face (membacanya).
//! Tanpa Storage/WatchUi/Time supaya bisa jalan di proses background app dan di watch face, dan
//! gampang dites. Semua persen di payload = TERPAKAI (sama dengan snapshot); dibalik jadi sisa di sini.
//!
//! Payload complication privat (versi 1), dipisah "|":
//!   1|t|c5u|c5r|c7u|c7r|g5u|g5r|g7u|g7r
//! t = waktu cek T3 (detik Unix), xNu = persen terpakai window (-1 = nggak ada), xNr = waktu reset (0 = nggak diketahui).
(:background)
module Quota {
    const STALE_SEC = 1800;  // sama dengan Store.STALE_SEC di app: > 30 menit = basi
    const VERSION = 1;

    //! Snapshot (format v1 pusher) -> payload. "" kalau snapshot nggak ada.
    function encode(snap as Dictionary?) as String {
        if (snap == null) {
            return "";
        }
        var out = VERSION.format("%d") + "|" + numOr(snap.get("t"), 0).format("%d");
        var provs = ["c", "g"];
        var wins = ["s", "w"];
        for (var i = 0; i < 2; i++) {
            var p = snap.get(provs[i]);
            for (var k = 0; k < 2; k++) {
                var w = (p instanceof Dictionary) ? (p as Dictionary).get(wins[k]) : null;
                var used = -1;
                var reset = 0;
                if (w instanceof Array && (w as Array).size() >= 2) {
                    var arr = w as Array<Object?>;
                    used = numOr(arr[0], -1);
                    reset = numOr(arr[1], 0);
                }
                out += "|" + used.format("%d") + "|" + reset.format("%d");
            }
        }
        return out;
    }

    //! Payload -> [t, c5u, c5r, c7u, c7r, g5u, g5r, g7u, g7r]; null kalau kosong, versi lain, atau rusak.
    function decode(s as String?) as Array<Number>? {
        if (s == null || s.length() == 0) {
            return null;
        }
        var out = [] as Array<Number>;
        var rest = s;
        var first = true;
        while (true) {
            var i = rest.find("|");
            var part = (i == null) ? rest : rest.substring(0, i);
            if (part == null || part.length() == 0) {
                return null;
            }
            var v = part.toNumber();
            if (v == null) {
                return null;
            }
            if (first) {
                if (v != VERSION) {
                    return null;
                }
                first = false;
            } else {
                out.add(v);
            }
            if (i == null) {
                break;
            }
            rest = rest.substring(i + 1, rest.length());
            if (rest == null) {
                return null;
            }
        }
        return out.size() == 9 ? out : null;
    }

    //! Sisa sesi 5 jam yang ditampilkan: [sisa 0..100 atau -1, 1 kalau perkiraan setelah reset].
    //! Window yang waktu reset-nya sudah lewat dianggap penuh lagi (perkiraan); reset 0 = nggak diketahui.
    function left5(used as Number, reset as Number, now as Number) as Array<Number> {
        if (used < 0) {
            return [-1, 0];
        }
        if (reset > 0 && reset <= now) {
            return [100, 1];
        }
        return [clampLeft(used), 0];
    }

    //! Umur data (detik): 0 kalau t sedikit di depan jam tangan, 999999 kalau nggak diketahui.
    function age(t as Number, now as Number) as Number {
        if (t <= 0) {
            return 999999;
        }
        var d = now - t;
        return d < 0 ? 0 : d;
    }

    //! Nilai complication publik (cuma angka, nggak bisa ditandai "perkiraan" atau "basi"):
    //! 100 kalau reset sudah lewat, null kalau nggak ada data atau data basi, selain itu sisa.
    function publicValue(used as Number, reset as Number, t as Number, now as Number) as Number? {
        if (used < 0) {
            return null;
        }
        if (reset > 0 && reset <= now) {
            return 100;
        }
        if (age(t, now) > STALE_SEC) {
            return null;
        }
        return clampLeft(used);
    }

    function clampLeft(used as Number) as Number {
        return used >= 100 ? 0 : (used <= 0 ? 100 : 100 - used);
    }

    //! Angka dari JSON (Number/Long/Float) -> Number; selain itu fallback.
    function numOr(o as Object?, fallback as Number) as Number {
        if (o instanceof Number) {
            return o as Number;
        }
        if (o instanceof Long || o instanceof Float || o instanceof Double) {
            return (o as Long or Float or Double).toNumber();
        }
        return fallback;
    }
}
