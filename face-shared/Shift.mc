import Toybox.Lang;

//! Geser anti burn-in always-on, ganti tiap menit.
module Shift {
    //! Cermin: (0,0) -> (4,0) -> (4,4) -> (0,4).
    function offset(minute as Number) as [Number, Number] {
        var k = minute % 4;
        if (k < 0) {
            k += 4;
        }
        return [(k == 1 || k == 2) ? 4 : 0, k >= 2 ? 4 : 0];
    }

    //! Hairline: putaran 9 posisi di kisi 3x3 {-step, 0, +step}^2 (geser ±step px): tengah, lalu
    //! keliling searah jarum jam mulai kanan. Tiap langkah pindah tepat step px (kecuali kembali dari
    //! pojok kanan atas ke tengah, diagonal), jadi garis setebal < step px nggak pernah menyala di
    //! piksel yang sama dua menit berturut-turut.
    const RING = [0, 0, 1, 0, 1, 1, 0, 1, -1, 1, -1, 0, -1, -1, 0, -1, 1, -1];
    function grid(minute as Number, step as Number) as [Number, Number] {
        var k = minute % 9;
        if (k < 0) {
            k += 9;
        }
        return [RING[k * 2] * step, RING[k * 2 + 1] * step];
    }
}
