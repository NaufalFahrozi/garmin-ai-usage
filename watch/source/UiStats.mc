import Toybox.Application;
import Toybox.Lang;

//! Counter pemakaian UI kumulatif untuk telemetri (keputusan UI/UX & fitur ke depan): halaman 1/2/3
//! dilihat, START ditekan untuk refresh, menu Settings & Diagnostics dibuka, dan aksi "Open" dari
//! notifikasi. Sengaja TANPA anotasi (:background/:glance): cuma app penuh yang memuat kode ini, jadi
//! nggak menambah bytecode background/glance. Counter glance tampil ditulis glance sendiri ("gs").
//!
//! Disimpan di key Storage "ui" yang HANYA ditulis app (bukan di "dg"), supaya nggak ada
//! read-modify-write "dg" yang bisa menimpa tulisan background (nk/nt, nf, bs, ok/er, ev).
//! Hemat flash: counter cuma dinaikkan di memori (Diag.uiLive, yang juga dibaca header X-T3G-Diag
//! request app), lalu disimpan sekali saat view disembunyikan atau app berhenti (T3GaugeApp.onStop),
//! dan cuma kalau ada perubahan. Tekan START 12x = nol tulisan tambahan.
module UiStats {
    const PAGE = 0;      // + nomor halaman (0..2)
    const START = 3;
    const SETTINGS = 4;
    const DIAG = 5;
    const OPEN = 6;
    const SIZE = 7;

    var _dirty as Boolean = false;

    //! Counter saat ini (dimuat dari Storage "ui" kalau belum ada di memori).
    function counts() as Array<Number> {
        var c = Diag.uiLive;
        if (c == null) {
            c = [0, 0, 0, 0, 0, 0, 0] as Array<Number>;
            try {
                var v = Application.Storage.getValue("ui");
                if (v instanceof Array) {
                    for (var i = 0; i < SIZE && i < (v as Array).size(); i++) {
                        var n = (v as Array)[i];
                        if (n instanceof Number && (n as Number) > 0) {
                            c[i] = n as Number;
                        }
                    }
                }
            } catch (e) {
            }
            Diag.uiLive = c;
            _dirty = false;
        }
        return c;
    }

    function bump(i as Number) as Void {
        try {
            var c = counts();
            if (i >= 0 && i < SIZE) {
                c[i] = c[i] + 1;
                _dirty = true;
            }
        } catch (e) {
        }
    }

    //! Simpan ke Storage "ui" kalau ada perubahan sejak simpan terakhir.
    function flush() as Void {
        var c = Diag.uiLive;
        if (!_dirty || c == null) {
            return;
        }
        try {
            Application.Storage.setValue("ui", c as Array<Application.Storage.ValueType>);
            _dirty = false;
        } catch (e) {
        }
    }
}
