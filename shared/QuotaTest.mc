import Toybox.Lang;
import Toybox.Test;

//! Unit test Run No Evil untuk Quota. Jalankan: node watch/test.mjs (simulator dibuka otomatis).

function sameArray(a as Array?, b as Array?) as Boolean {
    if (a == null || b == null) {
        return a == null && b == null;
    }
    if (a.size() != b.size()) {
        return false;
    }
    for (var i = 0; i < a.size(); i++) {
        if (a[i] != b[i]) {
            return false;
        }
    }
    return true;
}

//! Claude punya k sendiri; Gemini tanpa k (fallback ke t), mingguan Gemini nggak ada.
function sampleSnap() as Dictionary {
    return {
        "t" => 1000,
        "c" => { "k" => 990, "s" => [42, 2000], "w" => [63, 9000] },
        "g" => { "s" => [12, 2500] }
    };
}

(:test)
function test_encode_decode_roundtrip(logger as Logger) as Boolean {
    var s = Quota.encode(sampleSnap());
    logger.debug("payload = " + s);
    return s.equals("2|1000|990|42|2000|63|9000|1000|12|2500|-1|0")
        && sameArray(Quota.decode(s), [1000, 990, 42, 2000, 63, 9000, 1000, 12, 2500, -1, 0])
        && Quota.encode(null).equals("");
}

//! Provider hilang: k = t, window -1|0; k 0 di payload (app/encoder lain) juga jatuh ke t.
(:test)
function test_encode_missing_provider(logger as Logger) as Boolean {
    var s = Quota.encode({ "t" => 500, "c" => { "k" => 0, "s" => [10, 0] } });
    return s.equals("2|500|500|10|0|-1|0|500|-1|0|-1|0")
        && sameArray(Quota.decode("2|500|0|10|0|-1|0|-3|-1|0|-1|0"), [500, 500, 10, 0, -1, 0, 500, -1, 0, -1, 0]);
}

//! Payload v1 (app v0.5.0) tetap terbaca: k kedua provider = t, supaya face baru + app lama nggak blank.
(:test)
function test_decode_accepts_v1(logger as Logger) as Boolean {
    return sameArray(Quota.decode("1|1000|42|2000|63|9000|12|2500|-1|0"), [1000, 1000, 42, 2000, 63, 9000, 1000, 12, 2500, -1, 0]);
}

(:test)
function test_decode_rejects_garbage(logger as Logger) as Boolean {
    return Quota.decode(null) == null
        && Quota.decode("") == null
        && Quota.decode("3|1|2|3|4|5|6|7|8|9|10|11") == null
        && Quota.decode("1|1|2") == null
        && Quota.decode("1|a|2|3|4|5|6|7|8|9") == null
        && Quota.decode("1||2|3|4|5|6|7|8|9") == null
        && Quota.decode("1|1|2|3|4|5|6|7|8|9|10") == null
        && Quota.decode("2|1|2|3|4|5|6|7|8|9") == null
        && Quota.decode("2|1|2|3|4|5|6|7|8|9|10|11|12") == null
        && Quota.decode("2|1|2|3|4|5|6|7|8|9|10|") == null;
}

(:test)
function test_left5_reset_boundaries(logger as Logger) as Boolean {
    return sameArray(Quota.left5(42, 1000, 1000), [100, 1])
        && sameArray(Quota.left5(42, 0, 1000), [58, 0])
        && sameArray(Quota.left5(42, 2000, 1000), [58, 0])
        && sameArray(Quota.left5(-1, 0, 1000), [-1, 0])
        && sameArray(Quota.left5(-1, 500, 1000), [-1, 0])
        && sameArray(Quota.left5(120, 2000, 1000), [0, 0]);
}

(:test)
function test_age_future_is_zero(logger as Logger) as Boolean {
    return Quota.age(1100, 1000) == 0
        && Quota.age(0, 1000) == 999999
        && Quota.age(400, 1000) == 600;
}

(:test)
function test_public_value(logger as Logger) as Boolean {
    return Quota.publicValue(42, 2000, 1000, 1500) == 58
        && Quota.publicValue(42, 1200, 1000, 1500) == 100
        && Quota.publicValue(42, 9000, 1000, 1000 + 1801) == null
        && Quota.publicValue(-1, 0, 1000, 1000) == null
        && Quota.publicValue(120, 9000, 1000, 1000) == 0;
}
