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
    return v[0] == 58 && v[1] == 88 && (v[2] as String).equals("1|1000|42|2000|63|9000|12|2500|-1|0")
        && empty[0] == null && empty[1] == null && (empty[2] as String).equals("");
}

//! Nilai kosong selalu membawa unit UNIT_INVALID, supaya unit "%" dari update sebelumnya nggak tertinggal.
(:test)
function test_publish_numeric(logger as Logger) as Boolean {
    var none = Publish.numeric(null);
    var some = Publish.numeric(58);
    return "--".equals(none[:value]) && none[:unit] == Complications.UNIT_INVALID
        && some[:value] == 58 && "%".equals(some[:unit]);
}
