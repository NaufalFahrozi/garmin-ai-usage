import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! Glance: dua baris ringkas, "<logo Claude> 42%/63%" dan "<logo Gemini> 12%/5%" (sesi 5 jam / mingguan).
//! Kalau snapshot lebih tua dari 30 menit, angka jadi abu-abu dan ada tanda "!" merah setelah logo.
(:glance)
class AiUsageGlanceView extends WatchUi.GlanceView {
    private var _logoClaude as WatchUi.BitmapResource;
    private var _logoGemini as WatchUi.BitmapResource;

    function initialize() {
        GlanceView.initialize();
        // Logo 28x28 (scope="glance" di drawables.xml), dimuat sekali.
        _logoClaude = WatchUi.loadResource(Rez.Drawables.LogoClaude) as WatchUi.BitmapResource;
        _logoGemini = WatchUi.loadResource(Rez.Drawables.LogoGemini) as WatchUi.BitmapResource;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        var snap = Store.snapshot();
        var h = dc.getHeight();
        var font = Graphics.FONT_GLANCE;
        var just = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;

        if (snap == null) {
            dc.drawText(0, h / 4, font, "AI USAGE", just);
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            var err = Store.lastError();
            dc.drawText(0, (h * 3) / 4, font, err == null ? "menunggu data" : Store.errorText(err), just);
            return;
        }

        // Logo provider (bukan teks) supaya "100%/100%" pun muat di baris atas yang paling sempit.
        // Data basi: tanda "!" merah setelah logo, angka abu-abu.
        var claude = Store.provider(snap, "c");
        var gemini = Store.provider(snap, "g");
        drawRow(dc, h / 4, _logoClaude, claude, Store.isProviderStale(snap, claude));
        drawRow(dc, (h * 3) / 4, _logoGemini, gemini, Store.isProviderStale(snap, gemini));
    }

    //! "<logo> 42%/63%" (sesi 5 jam / mingguan): semua rata kiri dan rapat. dc.getWidth() glance lebih lebar dari area
    //! yang kelihatan di layar bulat (dicek di simulator fr165), jadi jangan rata kanan.
    private function drawRow(dc as Graphics.Dc, y as Number, logo as WatchUi.BitmapResource, prov as Dictionary?, stale as Boolean) as Void {
        var font = Graphics.FONT_GLANCE;
        var just = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.drawBitmap(0, y - logo.getHeight() / 2, logo);
        var x = logo.getWidth() + 8;
        if (stale) {
            dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y, font, "!", just);
            x += dc.getTextWidthInPixels("! ", font);
        }

        var s = Store.window(prov, "s");
        var w = Store.window(prov, "w");
        var sText = Store.pctText(s);
        dc.setColor(Store.pctColor(Store.pct(s), stale), Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, sText, just);
        x += dc.getTextWidthInPixels(sText, font);

        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, "/", just);
        x += dc.getTextWidthInPixels("/", font);

        dc.setColor(Store.pctColor(Store.pct(w), stale), Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, Store.pctText(w), just);
    }
}
