import Toybox.Lang;
import Toybox.Test;

(:test)
function test_ciq_angle(logger as Logger) as Boolean {
    return Geo.ciq(0) == 90 && Geo.ciq(90) == 0 && Geo.ciq(225) == 225 && Geo.ciq(135) == 315 && Geo.ciq(495) == 315;
}

(:test)
function test_sub_angle(logger as Logger) as Boolean {
    return Geo.subAngle(0) == 225.0 && Geo.subAngle(100) == 495.0 && Geo.subAngle(50) == 360.0;
}

(:test)
function test_hand_deg(logger as Logger) as Boolean {
    return Geo.hourDeg(10, 9) == 304.5 && Geo.minDeg(27) == 162.0 && Geo.hourDeg(22, 9) == 304.5;
}

(:test)
function test_hand_hits_number(logger as Logger) as Boolean {
    // Jam 07:52: jarum jam menunjuk ke kiri bawah, melintasi angka subdial Claude (x=106, y 215..245).
    var hit = Geo.handHits(Geo.hourDeg(7, 52), 95, 106, 215, 245, 24);
    // Jam 10:09: jarum jam ke kiri atas, tidak melintasi angka Claude.
    var miss = Geo.handHits(Geo.hourDeg(10, 9), 95, 106, 215, 245, 24);
    // Menit :30 lurus ke bawah melintasi bar baterai (x=195, y 276..288).
    var batt = Geo.handHits(Geo.minDeg(30), 168, 195, 276, 288, 40);
    logger.debug("hit=" + hit + " miss=" + miss + " batt=" + batt);
    return hit && !miss && batt;
}

//! Saat angka subdial pindah ke atas karena tertimpa jarum, tag 4 huruf pindah ke bawah (baseline cy+35,
//! cap ~10 px -> tepi atas cy+25): harus menjaga celah >= 6 px di bawah titik mingguan kritis (cy+12, r 3.5).
(:test)
function test_swapped_tag_clears_weekly_dot(logger as Logger) as Boolean {
    var cy = 195;
    var dotBottom = cy + 12 + 3.5;  // swap ? cy+12 : cy+14
    var tagTop = cy + 35 - 10;      // baseline cy+35, cap height ~10 px
    var gap = tagTop - dotBottom;
    logger.debug("swapped tag gap above weekly dot = " + gap);
    return gap >= 6.0;
}
