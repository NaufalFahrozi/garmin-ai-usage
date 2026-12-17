import Toybox.Lang;
import Toybox.Test;

function sameNums(a as Array<Number>, b as Array<Number>) as Boolean {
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

(:test)
function test_dial_no_data(logger as Logger) as Boolean {
    return sameNums(Dial.quota(null, 1000), [-1, 0, -1, 0, -1, 0, -1, 0, 0]);
}

//! Claude segar, Gemini dicek 45 menit lalu: cuma subdial Gemini yang basi, label = umur Gemini.
(:test)
function test_dial_stale_per_provider(logger as Logger) as Boolean {
    var now = 100000;
    var p = "2|" + (now - 60) + "|" + (now - 60) + "|42|" + (now + 3000) + "|63|" + (now + 90000)
        + "|" + (now - 2700) + "|12|" + (now + 3000) + "|95|" + (now + 90000);
    var q = Dial.quota(Quota.decode(p), now);
    logger.debug("q = " + q);
    return sameNums(q, [58, 0, 37, 0, 88, 0, 5, 1, 2700]);
}

//! Dua-duanya basi: label = yang paling tua. Perkiraan reset tetap per window walau basi.
(:test)
function test_dial_both_stale_oldest_age(logger as Logger) as Boolean {
    var now = 100000;
    var p = "2|" + (now - 3000) + "|" + (now - 3000) + "|42|" + (now - 10) + "|-1|0"
        + "|" + (now - 7200) + "|12|" + (now + 3000) + "|-1|0";
    var q = Dial.quota(Quota.decode(p), now);
    logger.debug("q = " + q);
    return sameNums(q, [100, 1, -1, 1, 88, 0, -1, 1, 7200]);
}

//! Provider tanpa data 5h ("--") nggak menyalakan label umur; payload v1 dinilai pakai t untuk keduanya.
(:test)
function test_dial_none_and_v1(logger as Logger) as Boolean {
    var now = 100000;
    var none = "2|" + (now - 60) + "|" + (now - 60) + "|42|0|-1|0|" + (now - 9000) + "|-1|0|-1|0";
    var v1 = "1|" + (now - 2000) + "|42|0|-1|0|12|0|-1|0";
    var a = Dial.quota(Quota.decode(none), now);
    var b = Dial.quota(Quota.decode(v1), now);
    logger.debug("none = " + a + " v1 = " + b);
    return sameNums(a, [58, 0, -1, 0, -1, 0, -1, 0, 0]) && sameNums(b, [58, 0, -1, 1, 88, 0, -1, 1, 2000]);
}

(:test)
function test_dial_level(logger as Logger) as Boolean {
    return Dial.level(100) == 0 && Dial.level(31) == 0 && Dial.level(30) == 1 && Dial.level(11) == 1
        && Dial.level(10) == 2 && Dial.level(0) == 2;
}
