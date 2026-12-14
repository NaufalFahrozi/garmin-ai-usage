import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

//! Glance: strip sempit (area konten fr165 261x124 px; sisi kanan baris atas terpotong lingkaran
//! layar, yang kelihatan ~185 px). Per provider satu baris: logo 28 px + dua bar tipis
//! (atas 8 px = sesi 5 jam, bawah 6 px = mingguan), warna = tingkat pemakaian. Slot kanan:
//!   normal           -> persen sesi, mis. "42%"
//!   >= 70% (genting) -> ikon reset + kapan window penentu reset, mis. "1h" / "3d"
//!   data lama        -> bar diredupkan + umur data abu-abu, mis. "46m"
//! Keputusan desain (2 ronde review): docs/desain.md.
//! Saat tampil, glance minta data baru sendiri (paling sering tiap Fetch.GLANCE_MIN_SEC); fr165
//! menjaga glance tetap hidup ("liveUpdates": true di simulator.json SDK), jadi hasilnya langsung
//! tergambar. Di luar itu glance cukup membaca Storage hasil background/app.
(:glance)
class AiUsageGlanceView extends WatchUi.GlanceView {
    private var _loading as Boolean = false;
    private var _loadStart as Number = 0;
    // Teks error pakai vector font 22 px (kalau ada) supaya "Server error" muat di sisi kanan yang melengkung.
    private var _smallFont as Graphics.FontType = Graphics.FONT_XTINY;
    private var _logoClaude as WatchUi.BitmapResource;
    private var _logoGemini as WatchUi.BitmapResource;

    function initialize() {
        GlanceView.initialize();
        _logoClaude = WatchUi.loadResource(Rez.Drawables.LogoClaude) as WatchUi.BitmapResource;
        _logoGemini = WatchUi.loadResource(Rez.Drawables.LogoGemini) as WatchUi.BitmapResource;
        if (Graphics has :getVectorFont) {
            var vf = Graphics.getVectorFont({:face => ["RobotoCondensedRegular", "RobotoRegular"], :size => 22});
            if (vf != null) {
                _smallFont = vf;
            }
        }
    }

    function onShow() as Void {
        // Glance tetap hidup di fr165 (liveUpdates), jadi _loading yang nggak pernah dibalas callback
        // dilepas lagi setelah 40 dtk.
        var stuck = _loading && System.getTimer() - _loadStart >= 40000;
        if ((!_loading || stuck) && Fetch.secondsSince("at") >= Fetch.GLANCE_MIN_SEC) {
            _loading = true;
            _loadStart = System.getTimer();
            try {
                Fetch.request(method(:onReceive));
            } catch (e) {
                _loading = false;
            }
        }
    }

    function onReceive(responseCode as Number, data as Dictionary or String or Null) as Void {
        _loading = false;
        Fetch.persist(responseCode, data);
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }

        var snap = Store.snapshot();
        var h = dc.getHeight();
        var y1 = (h * 30) / 100;
        var y2 = (h * 70) / 100;

        if (snap == null) {
            // Belum ada data: logo + bar kosong (bentuk sama dengan normal), plus kata singkat kalau error.
            emptyRow(dc, y1, _logoClaude);
            emptyRow(dc, y2, _logoGemini);
            var err = Store.lastError();
            if (err != null) {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.drawText(_logoClaude.getWidth() + 6 + 62 + 8, h / 2, _smallFont, Store.errorText(err),
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            }
            return;
        }

        drawRow(dc, y1, _logoClaude, snap, Store.provider(snap, "c"));
        drawRow(dc, y2, _logoGemini, snap, Store.provider(snap, "g"));
    }

    private function emptyRow(dc as Graphics.Dc, y as Number, logo as WatchUi.BitmapResource) as Void {
        dc.drawBitmap(0, y - logo.getHeight() / 2, logo);
        var barX = logo.getWidth() + 6;
        bar(dc, barX, y - 6, 62, 8, -1, false);
        bar(dc, barX, y + 7, 62, 6, -1, false);
    }

    private function drawRow(dc as Graphics.Dc, y as Number, logo as WatchUi.BitmapResource, snap as Dictionary, prov as Dictionary?) as Void {
        dc.drawBitmap(0, y - logo.getHeight() / 2, logo);

        var stale = Store.isProviderStale(snap, prov);
        var s = Store.window(prov, "s");
        var w = Store.window(prov, "w");
        var barX = logo.getWidth() + 6;
        var barW = 62;
        bar(dc, barX, y - 6, barW, 8, Store.pct(s), stale);
        bar(dc, barX, y + 7, barW, 6, Store.pct(w), stale);

        var x = barX + barW + 8;
        var vc = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        var full = Store.fullest(prov);
        if (stale) {
            // Ikon jam + umur, supaya beda dari waktu reset.
            Store.drawClockIcon(dc, x + 6, y, Store.COLOR_TEXT2);
            dc.setColor(Store.COLOR_TEXT2, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x + 20, y, Graphics.FONT_XTINY, Store.shortDuration(Store.providerAgeSec(snap, prov)), vc);
        } else if (Store.pct(full) >= 70) {
            var color = Store.levelColor(Store.pct(full), false);
            var rt = Store.resetShort(full);
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            if (rt.length() > 0) {
                resetIcon(dc, x + 7, y, color);
                dc.setColor(color, Graphics.COLOR_TRANSPARENT);
                dc.drawText(x + 21, y, Graphics.FONT_XTINY, rt, vc);
            } else {
                // Waktu reset nggak diketahui: tampilkan persennya saja (berwarna), bukan ikon kosong.
                dc.drawText(x, y, Graphics.FONT_XTINY, Store.pctText(full), vc);
            }
        } else {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y, Graphics.FONT_XTINY, Store.pctText(s), vc);
        }
    }

    //! Bar tipis: jalur gelap + isi sesuai persen.
    private function bar(dc as Graphics.Dc, x as Number, cy as Number, w as Number, hgt as Number, p as Number, stale as Boolean) as Void {
        dc.setColor(Store.COLOR_TRACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x, cy - hgt / 2, w, hgt, hgt / 2);
        if (p > 0) {
            var fill = (w * (p > 100 ? 100 : p)) / 100;
            dc.setColor(Store.levelColor(p, stale), Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(x, cy - hgt / 2, fill < hgt ? hgt : fill, hgt, hgt / 2);
        }
    }

    //! Ikon "reset" kecil: busur hampir penuh + ujung panah (digambar, bukan glyph font).
    private function resetIcon(dc as Graphics.Dc, cx as Number, cy as Number, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawArc(cx, cy, 6, Graphics.ARC_CLOCKWISE, 60, 120);
        dc.setPenWidth(1);
        dc.fillPolygon([[cx + 1, cy - 9], [cx + 6, cy - 6], [cx + 1, cy - 2]]);
    }
}
