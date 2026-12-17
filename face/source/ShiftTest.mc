import Toybox.Lang;
import Toybox.Test;

(:test)
function test_shift_pattern(logger as Logger) as Boolean {
    var a = Shift.offset(0);
    var b = Shift.offset(1);
    var c = Shift.offset(6);
    var d = Shift.offset(59);
    var e = Shift.offset(4);
    return a[0] == 0 && a[1] == 0 && b[0] == 4 && b[1] == 0 && c[0] == 4 && c[1] == 4
        && d[0] == 0 && d[1] == 4 && e[0] == 0 && e[1] == 0;
}
