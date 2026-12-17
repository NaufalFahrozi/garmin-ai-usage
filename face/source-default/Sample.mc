import Toybox.Lang;

//! Data contoh untuk simulator & screenshot. Versi repo kosong (watch face asli membaca complication app);
//! node watch/build.mjs --face --sample <state> menggantinya dengan face/source-sample/Sample.mc.
module Sample {
    const PAYLOAD = "";
    const HR = -1;
    const BATT = -1;
    //! Jam tetap HHMM untuk screenshot (-1 = jam asli) dan detik jarum detik (-1 = tanpa jarum detik).
    const CLOCK = -1;
    const SEC = -1;
    //! true hanya di build --sample: data contoh menimpa complication supaya screenshot selalu sama.
    const FORCE = false;
}
