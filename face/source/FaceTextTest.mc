import Toybox.Lang;
import Toybox.Test;

(:test)
function test_dow_text(logger as Logger) as Boolean {
    return FaceText.dow(5).equals("THU") && FaceText.dow(1).equals("SUN") && FaceText.dow(7).equals("SAT") && FaceText.dow(0).equals("");
}

(:test)
function test_age_text(logger as Logger) as Boolean {
    return FaceText.age(2700).equals("45M AGO") && FaceText.age(10800).equals("3H AGO") && FaceText.age(172800).equals("2D AGO");
}

(:test)
function test_vital_text(logger as Logger) as Boolean {
    return FaceText.vital(null).equals("--") && FaceText.vital(-1).equals("--") && FaceText.vital(62).equals("62");
}

(:test)
function test_batt_color(logger as Logger) as Boolean {
    return FaceText.battColor(7) == 0xE07B39 && FaceText.battColor(10) == 0xE07B39 && FaceText.battColor(17) == 0xE5A23D
        && FaceText.battColor(20) == 0xE5A23D && FaceText.battColor(21) == -1 && FaceText.battColor(78) == -1;
}
