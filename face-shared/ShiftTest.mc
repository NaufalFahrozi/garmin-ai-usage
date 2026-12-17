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

(:test)
function test_shift_grid_ring(logger as Logger) as Boolean {
    var seen = {} as Dictionary<String, Boolean>;
    var prev = Shift.grid(8, 6);
    for (var m = 0; m < 9; m++) {
        var o = Shift.grid(m, 6);
        if (o[0] < -6 || o[0] > 6 || o[1] < -6 || o[1] > 6) {
            return false;
        }
        // Tiap menit benar-benar pindah, dan 9 menit berturut-turut menempati 9 posisi berbeda.
        if (o[0] == prev[0] && o[1] == prev[1]) {
            return false;
        }
        seen.put(o[0] + "," + o[1], true);
        prev = o;
    }
    var z = Shift.grid(0, 6);
    var r = Shift.grid(1, 6);
    var w = Shift.grid(9 + 1, 6);
    return seen.size() == 9 && z[0] == 0 && z[1] == 0 && r[0] == 6 && r[1] == 0 && w[0] == r[0] && w[1] == r[1];
}
