import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

//! Tampilan penuh, layar bulat 390x390 (fr165). Visual-first, teks seminimal mungkin (Inggris).
//!   Halaman 1: dua gauge cincin konsentris berdampingan (Claude kiri, Gemini kanan):
//!              cincin luar tebal = sesi 5 jam, dalam tipis = mingguan, logo di tengah,
//!              titik di bawah logo Claude = sisa kredit reset. Di bawah: persen sesi (besar)
//!              + mingguan (kecil), dan ikon reset + waktu kalau ada window >= 70%.
//!   Halaman 2 (DOWN): kuota Claude/GPT lewat Antigravity + jumlah kredit reset Claude.
//! Warna = tingkat pemakaian; data lama diredupkan + umur abu-abu (sekali saja).
//! Dibuka -> langsung ambil data baru di foreground (data lama tetap tampil + spinner kecil di bawah).
//! START = ambil data baru lagi, UP/DOWN = ganti halaman. Keputusan desain: docs/desain.md.
class AiUsageView extends WatchUi.View {
    private var _loading as Boolean = false;
    private var _loadStart as Number = 0;
    private var _spin as Number = 0;
    private var _timer as Timer.Timer?;
    private var _page as Number = 0;
    private var _logoClaude as WatchUi.BitmapResource;
    private var _logoGemini as WatchUi.BitmapResource;

    function initialize() {
        View.initialize();
        _logoClaude = WatchUi.loadResource(Rez.Drawables.LogoClaudeBig) as WatchUi.BitmapResource;
        _logoGemini = WatchUi.loadResource(Rez.Drawables.LogoGeminiBig) as WatchUi.BitmapResource;
    }

    //! Tiap app dibuka: ambil data baru, kecuali baru saja sukses (mis. glance barusan mengambil).
    function onShow() as Void {
        if (_loading) {
            startSpin();
        } else if (Fetch.secondsSince("ok") >= Fetch.APP_MIN_SEC) {
            refresh();
        }
    }

    function onHide() as Void {
        stopSpin();
    }

    //! Request foreground. Kalau callback nggak pernah datang (mestinya selalu datang, minimal
    //! dengan kode timeout), setelah 40 dtk tombol START boleh mencoba lagi.
    function refresh() as Void {
        if (_loading && System.getTimer() - _loadStart < 40000) {
            return;
        }
        _loading = true;
        _loadStart = System.getTimer();
        startSpin();
        WatchUi.requestUpdate();
        Fetch.request(method(:onReceive));
    }

    function onReceive(responseCode as Number, data as Dictionary or String or Null) as Void {
        _loading = false;
        stopSpin();
        Fetch.persist(responseCode, data);
        WatchUi.requestUpdate();
    }

    //! Spinner cuma berputar selama request (biasanya 1-3 dtk), lalu timer dimatikan.
    private function startSpin() as Void {
        if (_timer == null) {
            _timer = new Timer.Timer();
            (_timer as Timer.Timer).start(method(:onSpin), 100, true);
        }
    }

    private function stopSpin() as Void {
        if (_timer != null) {
            (_timer as Timer.Timer).stop();
            _timer = null;
        }
    }

    function onSpin() as Void {
        _spin = (_spin + 1) % 12;
        WatchUi.requestUpdate();
    }

    function flip(step as Number) as Boolean {
        _page = (_page + step + 2) % 2;
        WatchUi.requestUpdate();
        return true;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        var snap = Store.snapshot();
        var err = Store.lastError();

        if (snap == null) {
            drawEmpty(dc, err);
            return;
        }
        if (_page == 0) {
            drawMain(dc, snap);
        } else {
            drawExtra(dc, snap);
        }
        pageDots(dc);
        drawFooter(dc, snap, err);
    }

    // ---------- halaman ----------

    private function drawMain(dc as Graphics.Dc, snap as Dictionary) as Void {
        var claude = Store.provider(snap, "c");
        var gemini = Store.provider(snap, "g");
        var cStale = Store.isProviderStale(snap, claude);
        var gStale = Store.isProviderStale(snap, gemini);
        // Umur per provider cuma kalau satu saja yang lama; kalau dua-duanya, sekali di footer.
        var onlyOne = cStale != gStale;

        gauge(dc, 105, 160, Store.pct(Store.window(claude, "s")), Store.pct(Store.window(claude, "w")), cStale, _logoClaude);
        gauge(dc, 285, 160, Store.pct(Store.window(gemini, "s")), Store.pct(Store.window(gemini, "w")), gStale, _logoGemini);

        // Kredit reset Claude: satu titik per kredit di bawah logo.
        var credits = (claude != null) ? claude.get("r") : null;
        if (credits instanceof Number && credits > 0) {
            var n = credits > 3 ? 3 : credits;
            dc.setColor(cStale ? Store.COLOR_LABEL : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            for (var i = 0; i < n; i++) {
                dc.fillCircle(105 - (n - 1) * 6 + i * 12, 196, 3);
            }
        }

        caption(dc, 105, snap, claude, cStale, onlyOne);
        caption(dc, 285, snap, gemini, gStale, onlyOne);
    }

    //! Halaman 2: kuota Claude/GPT via Antigravity (o) + kredit reset Claude (r).
    private function drawExtra(dc as Graphics.Dc, snap as Dictionary) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var gemini = Store.provider(snap, "g");
        var gStale = Store.isProviderStale(snap, gemini);
        var other = (gemini != null) ? gemini.get("o") : null;
        var a = -1;
        var b = -1;
        if (other instanceof Array && other.size() >= 2) {
            a = (other[0] instanceof Number) ? other[0] as Number : -1;
            b = (other[1] instanceof Number) ? other[1] as Number : -1;
        }
        gauge(dc, 195, 150, a, b, gStale, _logoGemini);
        dc.setColor(Store.COLOR_TEXT2, Graphics.COLOR_TRANSPARENT);
        dc.drawText(195, 252, Graphics.FONT_XTINY, "Claude/GPT via AG", center);
        pctPair(dc, 195, 284, a, b, gStale);

        var claude = Store.provider(snap, "c");
        var credits = (claude != null) ? claude.get("r") : null;
        if (credits instanceof Number) {
            dc.setColor(Store.COLOR_TEXT2, Graphics.COLOR_TRANSPARENT);
            dc.drawText(195, 316, Graphics.FONT_XTINY,
                credits.format("%d") + (credits == 1 ? " Claude reset" : " Claude resets"), center);
        }
    }

    //! Belum ada data: cincin kosong + logo, pesan singkat, busur kecil dekat tombol START.
    private function drawEmpty(dc as Graphics.Dc, err as Number?) as Void {
        gauge(dc, 105, 160, -1, -1, false, _logoClaude);
        gauge(dc, 285, 160, -1, -1, false, _logoGemini);
        var msg = _loading ? "Updating..." : (err == null ? "Waiting..." : Store.errorText(err));
        dc.setColor((err == null || _loading) ? Store.COLOR_TEXT2 : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(195, 280, Graphics.FONT_TINY, msg, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        if (!_loading) {
            // Petunjuk "tekan START" tanpa teks: busur di tepi layar dekat tombol START (kanan atas).
            dc.setColor(Store.COLOR_TEXT2, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(4);
            dc.drawArc(195, 195, 188, Graphics.ARC_CLOCKWISE, 40, 20);
            dc.setPenWidth(1);
        }
    }

    // ---------- komponen ----------

    //! Gauge konsentris: cincin luar (tebal) = sesi 5 jam, dalam (tipis) = mingguan, logo di tengah.
    private function gauge(dc as Graphics.Dc, x as Number, y as Number, ps as Number, pw as Number,
            stale as Boolean, logo as WatchUi.BitmapResource) as Void {
        ring(dc, x, y, 74, 15, ps, stale);
        ring(dc, x, y, 53, 10, pw, stale);
        dc.drawBitmap(x - logo.getWidth() / 2, y - logo.getHeight() / 2, logo);
    }

    //! Jalur gelap penuh + busur searah jarum jam dari jam 12. Persen tak diketahui (-1) = jalur saja.
    private function ring(dc as Graphics.Dc, x as Number, y as Number, r as Number, w as Number, p as Number, stale as Boolean) as Void {
        dc.setPenWidth(w);
        dc.setColor(Store.COLOR_TRACK, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(x, y, r);
        if (p > 0) {
            dc.setColor(Store.levelColor(p, stale), Graphics.COLOR_TRANSPARENT);
            if (p >= 100) {
                dc.drawCircle(x, y, r);
            } else {
                var end = 90 - (p * 360) / 100;
                dc.drawArc(x, y, r, Graphics.ARC_CLOCKWISE, 90, end < 0 ? end + 360 : end);
            }
        }
        dc.setPenWidth(1);
    }

    //! Di bawah gauge: persen sesi (besar) + mingguan (kecil); lalu ikon reset + waktu kalau genting,
    //! atau umur data kalau cuma provider ini yang datanya lama.
    private function caption(dc as Graphics.Dc, x as Number, snap as Dictionary, prov as Dictionary?, stale as Boolean, showAge as Boolean) as Void {
        pctPair(dc, x, 258, Store.pct(Store.window(prov, "s")), Store.pct(Store.window(prov, "w")), stale);
        var vc = Graphics.TEXT_JUSTIFY_VCENTER;
        if (stale) {
            if (showAge) {
                dc.setColor(Store.COLOR_TEXT2, Graphics.COLOR_TRANSPARENT);
                dc.drawText(x, 290, Graphics.FONT_XTINY, Store.durationText(Store.providerAgeSec(snap, prov)),
                    Graphics.TEXT_JUSTIFY_CENTER | vc);
            }
            return;
        }
        var full = Store.fullest(prov);
        if (Store.pct(full) >= 70) {
            var color = Store.levelColor(Store.pct(full), false);
            var text = Store.resetText(full);
            var tw = dc.getTextWidthInPixels(text, Graphics.FONT_XTINY);
            var left = x - (tw + 20) / 2;
            resetIcon(dc, left + 7, 290, color);
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.drawText(left + 20, 290, Graphics.FONT_XTINY, text, Graphics.TEXT_JUSTIFY_LEFT | vc);
        }
    }

    //! "93%" (FONT_SMALL) + " 78%" (FONT_XTINY), berdua di tengah. Putih kalau < 70%, warna level kalau >= 70%.
    private function pctPair(dc as Graphics.Dc, x as Number, y as Number, ps as Number, pw as Number, stale as Boolean) as Void {
        var a = Store.pctText([ps, 0]);
        var b = "  " + Store.pctText([pw, 0]);
        var wa = dc.getTextWidthInPixels(a, Graphics.FONT_SMALL);
        var wb = dc.getTextWidthInPixels(b, Graphics.FONT_XTINY);
        var left = x - (wa + wb) / 2;
        var vc = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(textColor(ps, stale, Graphics.COLOR_WHITE), Graphics.COLOR_TRANSPARENT);
        dc.drawText(left, y, Graphics.FONT_SMALL, a, vc);
        dc.setColor(textColor(pw, stale, Store.COLOR_TEXT2), Graphics.COLOR_TRANSPARENT);
        dc.drawText(left + wa, y + 3, Graphics.FONT_XTINY, b, vc);
    }

    private function textColor(p as Number, stale as Boolean, normal as Number) as Number {
        if (stale || p < 0) {
            return Store.COLOR_LABEL;
        }
        return p >= 70 ? Store.levelColor(p, false) : normal;
    }

    //! Footer: kosong kalau data segar. Error -> "Offline · 45m" (putih); dua provider lama -> "45m" (abu-abu).
    private function drawFooter(dc as Graphics.Dc, snap as Dictionary, err as Number?) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var age = Store.ageSec(snap);
        var text = "";
        var color = Store.COLOR_TEXT2;
        if (_loading) {
            spinner(dc, 195, 330);
            return;
        } else if (err != null) {
            text = Store.errorText(err) + (Store.isStale(snap) ? " · " + Store.durationText(age) : "");
            color = Graphics.COLOR_WHITE;
        } else if (_page == 0 && Store.isProviderStale(snap, Store.provider(snap, "c")) && Store.isProviderStale(snap, Store.provider(snap, "g"))) {
            text = Store.durationText(age);
        }
        if (text.length() > 0) {
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.drawText(195, 330, Graphics.FONT_XTINY, text, center);
        }
    }

    //! Busur 270 derajat yang berputar: tanda sedang mengambil data, tanpa teks.
    private function spinner(dc as Graphics.Dc, x as Number, y as Number) as Void {
        var start = 90 - _spin * 30;
        if (start < 0) {
            start += 360;
        }
        var end = start - 270;
        dc.setColor(Store.COLOR_TEXT2, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(3);
        dc.drawArc(x, y, 8, Graphics.ARC_CLOCKWISE, start, end < 0 ? end + 360 : end);
        dc.setPenWidth(1);
    }

    private function pageDots(dc as Graphics.Dc) as Void {
        for (var i = 0; i < 2; i++) {
            dc.setColor(i == _page ? Graphics.COLOR_WHITE : Store.COLOR_TRACK, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(189 + i * 12, 362, 3);
        }
    }

    private function resetIcon(dc as Graphics.Dc, cx as Number, cy as Number, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawArc(cx, cy, 6, Graphics.ARC_CLOCKWISE, 60, 120);
        dc.setPenWidth(1);
        dc.fillPolygon([[cx + 1, cy - 9], [cx + 6, cy - 6], [cx + 1, cy - 2]]);
    }
}

class AiUsageDelegate extends WatchUi.BehaviorDelegate {
    private var _view as AiUsageView;

    function initialize(view as AiUsageView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onSelect() as Boolean {
        _view.refresh();
        return true;
    }

    function onNextPage() as Boolean {
        return _view.flip(1);
    }

    function onPreviousPage() as Boolean {
        return _view.flip(-1);
    }
}
