import Toybox.Complications;
import Toybox.Lang;
import Toybox.Test;

//! Unit test nilai complication (jalankan: node watch/test.mjs).
(:test)
function test_publish_values(logger as Logger) as Boolean {
    var snap = {
        "t" => 1000,
        "c" => { "s" => [42, 2000], "w" => [63, 9000] },
        "g" => { "s" => [12, 2500] }
    };
    var v = Publish.values(snap, 1500);
    logger.debug("values = " + v);
    var empty = Publish.values(null, 1500);
    return v[0] == 58 && v[1] == 88 && (v[2] as String).equals("2|1000|1000|42|2000|63|9000|1000|12|2500|-1|0")
        && empty[0] == null && empty[1] == null && (empty[2] as String).equals("");
}

//! Basi per provider: Claude dicek barusan (t ikut segar), Gemini terakhir dicek 40 menit lalu -> Gemini
//! null walau t global segar; reset Gemini yang sudah lewat tetap 100 (perkiraan pasti benar).
(:test)
function test_publish_stale_per_provider(logger as Logger) as Boolean {
    var now = 10000;
    var snap = {
        "t" => now - 60,
        "c" => { "k" => now - 60, "s" => [42, now + 3000] },
        "g" => { "k" => now - 2400, "s" => [12, now + 3000] }
    };
    var v = Publish.values(snap, now);
    var reset = {
        "t" => now - 60,
        "c" => { "k" => now - 60, "s" => [42, now + 3000] },
        "g" => { "k" => now - 2400, "s" => [12, now - 5] }
    };
    var r = Publish.values(reset, now);
    logger.debug("values = " + v + " reset = " + r);
    return v[0] == 58 && v[1] == null && r[0] == 58 && r[1] == 100;
}

//! Nilai kosong selalu membawa unit UNIT_INVALID, supaya unit "%" dari update sebelumnya nggak tertinggal.
(:test)
function test_publish_numeric(logger as Logger) as Boolean {
    var none = Publish.numeric(null);
    var some = Publish.numeric(58);
    return "--".equals(none[:value]) && none[:unit] == Complications.UNIT_INVALID
        && some[:value] == 58 && "%".equals(some[:unit]);
}
