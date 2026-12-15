import Toybox.Lang;

//! Counter pemakaian UI kumulatif untuk telemetri (keputusan UI/UX & fitur ke depan): halaman 1/2/3
//! dilihat, START ditekan untuk refresh, menu Settings & Diagnostics dibuka, dan aksi "Open" dari
//! notifikasi. Sengaja TANPA anotasi (:background/:glance): cuma app penuh yang memuat kode ini, jadi
//! nggak menambah bytecode background/glance. Counter glance tampil ditulis glance sendiri ("gs").
//!
//! Hemat flash: counter cuma dinaikkan di memori (Diag.uiLive). Request app membawa nilai terkini di
//! header X-T3G-Diag, lalu nilainya ikut tersimpan di tulisan "dg" yang memang dilakukan
//! Diag.recordFetch setelah tiap request. Jadi tekan START 12x = 12 tulisan "dg" yang memang sudah ada,
//! nol tulisan tambahan. Sisa perubahan tanpa request (pindah halaman, buka menu) disimpan sekali saat
//! view disembunyikan (flush), dan cuma kalau ada yang berubah.
module UiStats {
    const PAGE = 0;      // + nomor halaman (0..2)
    const START = 3;
    const SETTINGS = 4;
    const DIAG = 5;
    const OPEN = 6;
    const SIZE = 7;

    //! Counter saat ini (dimuat dari "dg" kalau belum ada di memori).
    function counts() as Array<Number> {
        var c = Diag.uiLive;
        if (c == null) {
            c = [0, 0, 0, 0, 0, 0, 0] as Array<Number>;
            try {
                var v = Diag.read().get("ui");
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
        }
        return c;
    }

    function bump(i as Number) as Void {
        try {
            var c = counts();
            if (i >= 0 && i < SIZE) {
                c[i] = c[i] + 1;
                Diag.uiDirty = true;
            }
        } catch (e) {
        }
    }

    //! Simpan counter yang belum ikut tersimpan (dipanggil saat view disembunyikan).
    function flush() as Void {
        if (!Diag.uiDirty || Diag.uiLive == null) {
            return;
        }
        try {
            Diag.store(Diag.read());
        } catch (e) {
        }
    }
}
