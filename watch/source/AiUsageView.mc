import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! Tampilan penuh (dibuka dari glance): bar per window + sisa waktu reset + umur data.
//! Tekan START/SELECT untuk ambil snapshot baru langsung.
class AiUsageView extends WatchUi.View {
    private var _loading as Boolean = false;
    private var _logoClaude as WatchUi.BitmapResource;
    private var _logoGemini as WatchUi.BitmapResource;

    function initialize() {
        View.initialize();
        _logoClaude = WatchUi.loadResource(Rez.Drawables.LogoClaude) as WatchUi.BitmapResource;
        _logoGemini = WatchUi.loadResource(Rez.Drawables.LogoGemini) as WatchUi.BitmapResource;
    }

    function onShow() as Void {
        refresh();
    }

    function refresh() as Void {
        if (_loading) {
            return;
        }
        _loading = true;
        WatchUi.requestUpdate();
        Fetch.request(method(:onReceive));
    }

    function onReceive(responseCode as Number, data as Dictionary or String or Null) as Void {
        _loading = false;
        Fetch.persist(responseCode, data);
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var cx = w / 2;
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var snap = Store.snapshot();
        var stale = Store.isStale(snap);

        dc.drawText(cx, 42, Graphics.FONT_XTINY, "AI USAGE", center);

        if (snap == null) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            var err = Store.lastError();
            dc.drawText(cx, w / 2, Graphics.FONT_SMALL,
                _loading ? "memuat..." : (err == null ? "belum ada data" : Store.errorText(err)), center);
            return;
        }

        var claude = Store.provider(snap, "c");
        var gemini = Store.provider(snap, "g");

        drawHeader(dc, 92, "Claude", _logoClaude, claude, Graphics.COLOR_ORANGE);
        var cStale = Store.isProviderStale(snap, claude);
        drawBar(dc, 128, "5j", Store.window(claude, "s"), cStale);
        drawBar(dc, 162, "Mg", Store.window(claude, "w"), cStale);

        drawHeader(dc, 204, "Gemini", _logoGemini, gemini, Graphics.COLOR_BLUE);
        var gStale = Store.isProviderStale(snap, gemini);
        drawBar(dc, 240, "5j", Store.window(gemini, "s"), gStale);
        drawBar(dc, 274, "Mg", Store.window(gemini, "w"), gStale);

        // Kuota Claude/GPT lewat Antigravity, kalau ada.
        var other = (gemini != null) ? gemini.get("o") : null;
        if (other instanceof Array && other.size() >= 2) {
            dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, 306, Graphics.FONT_XTINY,
                "AG Claude/GPT " + Store.pctText([other[0], 0]) + " / " + Store.pctText([other[1], 0]), center);
        }

        // Footer: umur data atau peringatan basi.
        var age = Store.ageSec(snap);
        var footer;
        if (_loading) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            footer = "memuat...";
        } else if (stale) {
            dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
            footer = "BASI " + Store.durationText(age);
        } else {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            footer = age < 60 ? "baru saja" : Store.durationText(age) + " lalu";
        }
        // Gagal ambil data terakhir? Tampilkan alasannya; angka yang tampil tetap data lama.
        var lastErr = Store.lastError();
        if (!_loading && lastErr != null) {
            footer += " · " + Store.errorText(lastErr);
        }
        dc.drawText(cx, 340, Graphics.FONT_XTINY, footer, center);
    }

    //! Logo + nama provider, berdua di tengah layar.
    private function drawHeader(dc as Graphics.Dc, y as Number, name as String, logo as WatchUi.BitmapResource, prov as Dictionary?, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        var cx = dc.getWidth() / 2;
        var text = name;
        if (prov != null) {
            var credits = prov.get("r");
            if (credits instanceof Number && credits > 0) {
                text += "  ·  " + credits.format("%d") + " reset";
            }
        } else {
            text += "  --";
        }
        var gap = 8;
        var total = logo.getWidth() + gap + dc.getTextWidthInPixels(text, Graphics.FONT_TINY);
        var x = cx - total / 2;
        dc.drawBitmap(x, y - logo.getHeight() / 2, logo);
        dc.drawText(x + logo.getWidth() + gap, y, Graphics.FONT_TINY, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    //! Baris: label | bar | persen | sisa waktu reset.
    private function drawBar(dc as Graphics.Dc, y as Number, label as String, win as Array?, stale as Boolean) as Void {
        var vcenter = Graphics.TEXT_JUSTIFY_VCENTER;
        var p = Store.pct(win);
        var barX = 78;
        var barW = 112;
        var barH = 10;

        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(barX - 10, y, Graphics.FONT_XTINY, label, Graphics.TEXT_JUSTIFY_RIGHT | vcenter);

        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(barX, y - barH / 2, barW, barH, barH / 2);
        if (p > 0) {
            var fill = (barW * (p > 100 ? 100 : p)) / 100;
            if (fill < barH) {
                fill = barH;
            }
            dc.setColor(Store.pctColor(p, stale), Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(barX, y - barH / 2, fill, barH, barH / 2);
        }

        dc.setColor(Store.pctColor(p, stale), Graphics.COLOR_TRANSPARENT);
        dc.drawText(barX + barW + 10, y, Graphics.FONT_XTINY, Store.pctText(win), Graphics.TEXT_JUSTIFY_LEFT | vcenter);

        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(barX + barW + 84, y, Graphics.FONT_XTINY, Store.resetText(win), Graphics.TEXT_JUSTIFY_LEFT | vcenter);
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
}
