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
