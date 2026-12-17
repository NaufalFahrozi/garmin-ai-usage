import Toybox.Lang;

//! Geser anti burn-in untuk always-on: (0,0) -> (4,0) -> (4,4) -> (0,4), ganti tiap menit.
module Shift {
    function offset(minute as Number) as [Number, Number] {
        var k = minute % 4;
        if (k < 0) {
            k += 4;
        }
        return [(k == 1 || k == 2) ? 4 : 0, k >= 2 ? 4 : 0];
    }
}
