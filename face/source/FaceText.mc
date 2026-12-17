import Toybox.Lang;

//! Teks kecil watch face. Nama hari dari array sendiri (bukan locale perangkat) supaya selalu Inggris kapital.
module FaceText {
    const DAYS = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"];

    //! dow 1 = Minggu (Gregorian.Info.day_of_week dengan FORMAT_SHORT).
    function dow(d as Number) as String {
        return (d >= 1 && d <= 7) ? DAYS[d - 1] : "";
    }

    //! Umur data untuk label basi: "45M AGO", "3H AGO", "2D AGO".
    function age(sec as Number) as String {
        if (sec < 3600) {
            return (sec / 60).format("%d") + "M AGO";
        }
        if (sec < 86400) {
            return (sec / 3600).format("%d") + "H AGO";
        }
        return (sec / 86400).format("%d") + "D AGO";
    }

    //! Angka vital: "--" kalau nggak ada (null / negatif).
    function vital(v as Number?) as String {
        return (v == null || v < 0) ? "--" : v.format("%d");
    }

    //! Warna baterai yang menimpa warna normal: oranye <= 10%, amber <= 20%, -1 = pakai warna normal.
    //! Sengaja bukan merah: merah di watch face cuma berarti kuota kritis.
    function battColor(p as Number) as Number {
        return p <= 10 ? 0xE07B39 : (p <= 20 ? 0xE5A23D : -1);
    }
}
