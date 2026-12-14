import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

//! Tampilan penuh, layar bulat 390x390 (fr165). Keputusan desain (3 ronde review): docs/desain.md.
//!   Halaman 1: dua gauge cincin konsentris berdampingan (Claude kiri, Gemini kanan):
//!              cincin luar tebal = sesi 5 jam, dalam tipis = mingguan, logo di tengah.
//!              Di bawah tiap gauge: "5h 42% | 7d 63%" (label mini + angka kecil, 5h lebih tegas),
//!              lalu baris reset "↻ 1h19m | 4d" yang selalu tampil (abu-abu < 70%, berwarna >= 70%).
//!   Halaman 2 (DOWN): kuota model Claude/GPT lewat Antigravity + jumlah kredit reset Claude.
//!   Footer: spinner saat mengambil data, ikon + kata singkat kalau error, "45m ago" kalau data lama.
//! Dibuka -> langsung ambil data baru di foreground (data lama tetap tampil).
//! START = ambil data baru lagi, UP/DOWN = ganti halaman.
class AiUsageView extends WatchUi.View {
    private var _loading as Boolean = false;
    private var _loadStart as Number = 0;
    private var _spin as Number = 0;
    private var _timer as Timer.Timer?;
    private var _page as Number = 0;

    private var _logoClaude as WatchUi.BitmapResource;
    private var _logoGemini as WatchUi.BitmapResource;
    private var _logoClaudeSm as WatchUi.BitmapResource;

    // Font: vector font sistem Roboto Condensed (getVectorFont, API 4.2.x, didukung fr165; face dari
    // Devices/fr165/simulator.json), jauh lebih kecil dari FONT_XTINY (30 px). Angka 5 jam pakai Bold
    // supaya tetap tegas di AMOLED. Font custom Barlow sempat diuji (ronde 3) tapi nggak dipakai.
    // Perangkat tanpa vector font jatuh ke FONT_XTINY.
    private var _bigFont as Graphics.FontType = Graphics.FONT_XTINY;  // angka 5 jam, 26 px
    private var _numFont as Graphics.FontType = Graphics.FONT_XTINY;  // angka mingguan, waktu, teks, 22 px
    private var _lblFont as Graphics.FontType = Graphics.FONT_XTINY;  // label mini "5h"/"7d", 18 px

    // Posisi vertikal halaman 1 (hasil review ronde 3): pusat gauge, baris angka, baris reset, footer.
    const GY = 166;
    const ROW_NUM = 270;
    const ROW_RESET = 298;
    const ROW_FOOT = 336;

    function initialize() {
        View.initialize();
        _logoClaude = WatchUi.loadResource(Rez.Drawables.LogoClaudeBig) as WatchUi.BitmapResource;
        _logoGemini = WatchUi.loadResource(Rez.Drawables.LogoGeminiBig) as WatchUi.BitmapResource;
        _logoClaudeSm = WatchUi.loadResource(Rez.Drawables.LogoClaude) as WatchUi.BitmapResource;
        if (Graphics has :getVectorFont) {
            var big = Graphics.getVectorFont({:face => ["RobotoCondensedBold", "RobotoCondensedRegular"], :size => 26});
            var num = Graphics.getVectorFont({:face => ["RobotoCondensedRegular", "RobotoRegular"], :size => 22});
            var lbl = Graphics.getVectorFont({:face => ["RobotoCondensedRegular", "RobotoRegular"], :size => 18});
            if (big != null && num != null && lbl != null) {
                _bigFont = big;
                _numFont = num;
                _lblFont = lbl;
            }
        }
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
        // Callback yang nggak pernah datang (BLE timeout bisa 60-70 dtk): lepas spinner setelah 40 dtk.
        if (System.getTimer() - _loadStart >= 40000) {
            _loading = false;
            stopSpin();
        }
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
        column(dc, 105, claude, Store.isProviderStale(snap, claude), _logoClaude);
        column(dc, 285, gemini, Store.isProviderStale(snap, gemini), _logoGemini);
    }

    //! Satu provider: gauge + baris angka + baris reset.
    private function column(dc as Graphics.Dc, x as Number, prov as Dictionary?, stale as Boolean, logo as WatchUi.BitmapResource) as Void {
        var s = Store.window(prov, "s");
        var w = Store.window(prov, "w");
        gauge(dc, x, GY, Store.pct(s), Store.pct(w), stale, logo);
        numberRow(dc, x, ROW_NUM, Store.pct(s), Store.pct(w), stale);
        resetRow(dc, x, ROW_RESET, s, w, stale);
    }

    //! Halaman 2: kuota model pihak ketiga (Claude/GPT) di Antigravity + kredit reset Claude.
    //! Field `o` cuma berisi persen (T3 nggak memberi waktu reset untuk window ini).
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
        dc.setColor(Store.COLOR_TEXT2, Graphics.COLOR_TRANSPARENT);
        dc.drawText(195, 62, _numFont, "Claude · GPT", center);
        var gy = 160;
        gauge(dc, 195, gy, a, b, gStale, _logoGemini);
        numberRow(dc, 195, gy + 104, a, b, gStale);

        var claude = Store.provider(snap, "c");
        var credits = (claude != null) ? claude.get("r") : null;
        if (credits instanceof Number) {
            var t = credits.format("%d") + (credits == 1 ? " reset credit" : " reset credits");
            var tw = dc.getTextWidthInPixels(t, _numFont);
            var lw = _logoClaudeSm.getWidth();
            var left = 195 - (lw + 6 + tw) / 2;
            // Info terpisah dari kuota Antigravity di atasnya: garis tipis + jarak.
            dc.setColor(Store.COLOR_DIVIDER, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(165, gy + 128, 225, gy + 128);
            var y = gy + 152;
            dc.drawBitmap(left, y - _logoClaudeSm.getHeight() / 2, _logoClaudeSm);
            dc.setColor(Store.COLOR_TEXT2, Graphics.COLOR_TRANSPARENT);
            dc.drawText(left + lw + 6, y, _numFont, t, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    //! Belum ada data: cincin kosong + logo; spinner, atau ikon + kata singkat kalau error.
    //! Busur dekat tombol START = petunjuk "tekan START untuk ambil data" (juga saat error, untuk retry).
    private function drawEmpty(dc as Graphics.Dc, err as Number?) as Void {
        gauge(dc, 105, GY, -1, -1, false, _logoClaude);
        gauge(dc, 285, GY, -1, -1, false, _logoGemini);
        if (_loading) {
            spinner(dc, 195, ROW_NUM + 14);
            return;
        }
        if (err != null) {
            iconText(dc, 195, ROW_NUM + 14, err, Store.errorText(err), Graphics.COLOR_WHITE);
        }
        startHint(dc);
    }

    //! Busur di tepi layar dekat tombol START: petunjuk "tekan START untuk ambil data / coba lagi".
    private function startHint(dc as Graphics.Dc) as Void {
        dc.setColor(Store.COLOR_TEXT2, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(4);
        dc.drawArc(195, 195, 188, Graphics.ARC_CLOCKWISE, 40, 20);
        dc.setPenWidth(1);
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

    //! "5h 42% | 7d 63%", rata baseline. Label mini menjelaskan cincin sejak pertama pakai (urutan sama
    //! dengan cincin: luar dulu). Hierarki dinamis: 5h tegas; mingguan redup kalau < 50%, abu-abu
    //! 50-69%, berwarna level kalau >= 70% (saat itulah dia penting).
    private function numberRow(dc as Graphics.Dc, x as Number, y as Number, ps as Number, pw as Number, stale as Boolean) as Void {
        var a = Store.pctText([ps, 0]);
        var b = Store.pctText([pw, 0]);
        var gapL = 3;
        var gapD = 7;
        var wl1 = dc.getTextWidthInPixels("5h", _lblFont);
        var wl2 = dc.getTextWidthInPixels("7d", _lblFont);
        var wa = dc.getTextWidthInPixels(a, _bigFont);
        var wb = dc.getTextWidthInPixels(b, _numFont);
        var total = wl1 + gapL + wa + gapD * 2 + 1 + wl2 + gapL + wb;
        var cx = x - total / 2;
        var base = y + 9;  // baseline bersama

        cx = drawBase(dc, cx, base, _lblFont, "5h", Store.COLOR_TEXT2) + gapL;
        cx = drawBase(dc, cx, base, _bigFont, a, sessionColor(ps, stale)) + gapD;
        dc.setColor(Store.COLOR_DIVIDER, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(cx, base - 15, cx, base);
        cx += 1 + gapD;
        cx = drawBase(dc, cx, base, _lblFont, "7d", Store.COLOR_TEXT2) + gapL;
        drawBase(dc, cx, base, _numFont, b, weekColor(pw, stale));
    }

    //! Waktu reset 5 jam | mingguan, selalu tampil (juga saat data lama: waktunya absolut, tetap berlaku).
    private function resetRow(dc as Graphics.Dc, x as Number, y as Number, s as Array?, w as Array?, stale as Boolean) as Void {
        var ts = Store.resetText(s);
        var tw = Store.resetText(w);
        if (ts.length() == 0 && tw.length() == 0) {
            return;
        }
        var cs = resetColor(Store.pct(s), stale);
        var cw = resetColor(Store.pct(w), stale);
        var sep = (ts.length() > 0 && tw.length() > 0) ? " | " : "";
        var w1 = dc.getTextWidthInPixels(ts, _numFont);
        var w2 = dc.getTextWidthInPixels(sep, _numFont);
        var w3 = dc.getTextWidthInPixels(tw, _numFont);
        var left = x - (16 + 5 + w1 + w2 + w3) / 2;
        // Ikon ikut warna waktu di sebelahnya (5 jam), supaya warnanya nggak menempel ke angka yang salah.
        resetIcon(dc, left + 7, y, ts.length() > 0 ? cs : cw);
        var vc = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        var cx = left + 21;
        dc.setColor(cs, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, _numFont, ts, vc);
        cx += w1;
        dc.setColor(Store.COLOR_DIVIDER, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, _numFont, sep, vc);
        cx += w2;
        dc.setColor(cw, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, _numFont, tw, vc);
    }

    private function drawBase(dc as Graphics.Dc, x as Number, base as Number, font as Graphics.FontType, s as String, color as Number) as Number {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, base - Graphics.getFontAscent(font), font, s, Graphics.TEXT_JUSTIFY_LEFT);
        return x + dc.getTextWidthInPixels(s, font);
    }

    private function sessionColor(p as Number, stale as Boolean) as Number {
        if (p < 0) {
            return Store.COLOR_LABEL;
        }
        if (p >= 70) {
            return Store.levelColor(p, stale);
        }
        return stale ? Store.COLOR_TEXT2 : Graphics.COLOR_WHITE;
    }

    private function weekColor(p as Number, stale as Boolean) as Number {
        if (p >= 70) {
            return Store.levelColor(p, stale);
        }
        return (p >= 50 && !stale) ? Store.COLOR_TEXT2 : Store.COLOR_LABEL;
    }

    private function resetColor(p as Number, stale as Boolean) as Number {
        return p >= 70 ? Store.levelColor(p, stale) : Store.COLOR_TEXT2;
    }

    //! Footer: spinner saat loading; error = ikon + kata singkat + umur; data lama = jam + "45m ago".
    private function drawFooter(dc as Graphics.Dc, snap as Dictionary, err as Number?) as Void {
        if (_loading) {
            spinner(dc, 195, ROW_FOOT);
            return;
        }
        var age = staleAge(snap);
        if (err != null) {
            // 404 saat data lama masih tampil: endpoint kosong, bukan "nggak ada data" di jam.
            var text = (err == 404) ? "No update" : Store.errorText(err);
            var ageAll = Store.ageSec(snap);
            iconText(dc, 195, ROW_FOOT, err, ageAll >= 60 ? text + " · " + Store.agoText(ageAll) : text, Graphics.COLOR_WHITE);
            startHint(dc);
        } else if (age >= 0) {
            var t = Store.agoText(age);
            var tw = dc.getTextWidthInPixels(t, _numFont);
            var left = 195 - (14 + 6 + tw) / 2;
            Store.drawClockIcon(dc, left + 7, ROW_FOOT, Store.COLOR_TEXT2);
            dc.setColor(Store.COLOR_TEXT2, Graphics.COLOR_TRANSPARENT);
            dc.drawText(left + 20, ROW_FOOT, _numFont, t, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    //! Umur provider lama yang tampil di halaman ini (yang paling tua), -1 kalau semuanya segar.
    private function staleAge(snap as Dictionary) as Number {
        // Halaman 2 juga memakai data Claude (kredit reset), jadi dua-duanya dicek.
        var keys = ["c", "g"];
        var age = -1;
        for (var i = 0; i < keys.size(); i++) {
            var p = Store.provider(snap, keys[i] as String);
            if (Store.isProviderStale(snap, p)) {
                var a = Store.providerAgeSec(snap, p);
                if (a > age) {
                    age = a;
                }
            }
        }
        return age;
    }

    //! Ikon error + teks pendek, berdua di tengah x.
    private function iconText(dc as Graphics.Dc, x as Number, y as Number, err as Number, text as String, color as Number) as Void {
        var tw = dc.getTextWidthInPixels(text, _numFont);
        var left = x - (tw + 30) / 2;
        Store.drawErrorIcon(dc, left + 11, y, err, color);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(left + 30, y, _numFont, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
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
            dc.fillCircle(189 + i * 12, 364, 3);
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
