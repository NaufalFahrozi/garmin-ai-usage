import Toybox.Application;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.Time;

//! Menerbitkan kuota sebagai complication supaya watch face T3 Gauge (dan watch face lain yang
//! mendukung complication Connect IQ) bisa menampilkannya tanpa ambil data sendiri.
//! id 0/1 publik (angka sisa 5 jam Claude/Gemini), id 2 privat (payload lengkap untuk watch face kita).
//! Dipanggil di akhir tiap temporal event background (termasuk saat HP nggak tersambung, supaya
//! perkiraan reset ikut maju) dan setelah fetch foreground di app. Docs: SDK Core_Topics/Complications.
(:background)
module Publish {
    const ID_CLAUDE = 0;
    const ID_GEMINI = 1;
    const ID_DATA = 2;

    //! [sisa Claude 5h atau null, sisa Gemini 5h atau null, payload privat].
    function values(snap as Dictionary?, now as Number) as Array {
        if (snap == null) {
            return [null, null, ""];
        }
        var d = Quota.decode(Quota.encode(snap));
        if (d == null) {
            return [null, null, ""];
        }
        return [
            Quota.publicValue(d[1], d[2], d[0], now),
            Quota.publicValue(d[5], d[6], d[0], now),
            Quota.encode(snap)
        ];
    }

    function update() as Void {
        if (!(Toybox has :Complications)) {
            return;
        }
        try {
            var s = Application.Storage.getValue("snap");
            var v = values((s instanceof Dictionary) ? s as Dictionary : null, Time.now().value());
            Complications.updateComplication(ID_CLAUDE, numeric(v[0] as Number?));
            Complications.updateComplication(ID_GEMINI, numeric(v[1] as Number?));
            var payload = v[2] as String;
            Complications.updateComplication(ID_DATA, {:value => payload});
        } catch (e) {
            // Complication bukan fitur inti: gagal terbit nggak boleh mengganggu fetch/notifikasi.
        }
    }

    //! Angka sisa + "%", atau "--" kalau nggak ada data / basi (tipe Complications.Value nggak menerima null).
    //! :unit selalu dikirim: field yang nggak dikirim mempertahankan nilai update sebelumnya (SDK docs
    //! Complications.updateComplication), jadi tanpa UNIT_INVALID "--" bisa tampil sebagai "--%".
    function numeric(v as Number?) as Complications.Data {
        if (v == null) {
            return {:value => "--", :unit => Complications.UNIT_INVALID};
        }
        return {:value => v as Number, :unit => "%"};
    }
}
