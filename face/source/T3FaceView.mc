import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

//! Watch face "Cermin" (docs/desain-watchface.md, bagian "Desain tampilan"). Koordinat yang nggak
//! tertulis di spec diambil dari docs/media/watchface-chrono-mockup.html (dialBase, subdial, barsMeter,
//! topBlock, bottomBlock, _bar/handsH3, AOD2). Sudut "desain": 0 = jam 12, searah jarum jam.
//!
//! Data: kuota dari complication privat app T3 Gauge ("T3 Gauge data", payload shared/Quota.mc),
//! HR + baterai dari complication bawaan Garmin. Build --sample menyuntik data contoh (Sample.mc).
class T3FaceView extends WatchUi.WatchFace {
    const C = 195;
    const LABEL = "T3 Gauge data";

    // Palet (spec "Palet").
    const RH = 0xF2F2EE;    // rhodium
    const TC = 0xD97757;    // terakota
    const HC = 0xA8ACB2;    // jarum subdial
    const LV = [0x2EA066, 0xE5A23D, 0xE5484D];   // level ok / warn / crit
    const DIM = [0x1D6642, 0x8C6120, 0xA83236];  // level redup (basi / perkiraan)
    const DA = [0x1F6B45, 0x7F5A22, 0x7E2A2D];   // busur always-on
    const ECG = [0x502C22, 0x8A4A38, 0xD97757, 0xF2C4B4];      // gelombang jantung: ekor, tengah, kepala, titik
    const ECG_DIM = [0x321A15, 0x522C22, 0x7A4232, 0x9E7668];  // saat jarum menit melintas

    var _qId as Complications.Id?;
    var _payload as String?;
    var _hr as Number?;
    var _batt as Number?;
    var _cb as Boolean = false;
    var _hrSub as Boolean = false;
    var _battSub as Boolean = false;
    var _awake as Boolean = true;

    // Sudut jarum frame ini (untuk cek jarum menimpa angka/logo/bar).
    var _hDeg as Float = 0.0;
    var _mDeg as Float = 0.0;

    var _fDate as WatchUi.FontResource;
    var _fLbl as WatchUi.FontResource;
    var _fQuota as WatchUi.FontResource;
    var _fQuota3 as WatchUi.FontResource;
    var _fTilde as WatchUi.FontResource;
    var _fHr as WatchUi.FontResource;
    var _fBatt as WatchUi.FontResource;
    var _fAod as WatchUi.FontResource;
    var _fAodHr as WatchUi.FontResource;
    var _logo as Array<WatchUi.BitmapResource>;

    function initialize() {
        WatchFace.initialize();
        // Roboto Condensed Medium bitmap (fr165 cuma punya vektor Bold/Regular): 15 px hari+tanggal, 12 px label.
        _fDate = WatchUi.loadResource(Rez.Fonts.Date) as WatchUi.FontResource;
        _fLbl = WatchUi.loadResource(Rez.Fonts.Label) as WatchUi.FontResource;
        _fQuota = WatchUi.loadResource(Rez.Fonts.Quota) as WatchUi.FontResource;
        _fQuota3 = WatchUi.loadResource(Rez.Fonts.Quota3) as WatchUi.FontResource;
        _fTilde = WatchUi.loadResource(Rez.Fonts.Tilde) as WatchUi.FontResource;
        _fHr = WatchUi.loadResource(Rez.Fonts.Hr) as WatchUi.FontResource;
        _fBatt = WatchUi.loadResource(Rez.Fonts.Batt) as WatchUi.FontResource;
        _fAod = WatchUi.loadResource(Rez.Fonts.Aod) as WatchUi.FontResource;
        _fAodHr = WatchUi.loadResource(Rez.Fonts.AodHr) as WatchUi.FontResource;
        _logo = [
            WatchUi.loadResource(Rez.Drawables.LogoClaude) as WatchUi.BitmapResource,
            WatchUi.loadResource(Rez.Drawables.LogoClaudeDim) as WatchUi.BitmapResource,
            WatchUi.loadResource(Rez.Drawables.LogoGemini) as WatchUi.BitmapResource,
            WatchUi.loadResource(Rez.Drawables.LogoGeminiDim) as WatchUi.BitmapResource
        ];
    }

    // ---------------------------------------------------------------- data (complication)

    //! Complication bukan syarat menggambar: tanpa itu watch face tetap jalan dengan "--". Tiap langkah
    //! punya try sendiri supaya HR yang gagal nggak ikut mematikan baterai atau kuota; yang gagal dicoba
    //! lagi saat tampil berikutnya.
    function onShow() as Void {
        if (!(Toybox has :Complications)) {
            return;
        }
        if (!_cb) {
            try {
                Complications.registerComplicationChangeCallback(method(:onComplication));
                _cb = true;
            } catch (e) {
            }
        }
        if (!_hrSub) {
            _hrSub = subscribe(Complications.COMPLICATION_TYPE_HEART_RATE);
        }
        if (!_battSub) {
            _battSub = subscribe(Complications.COMPLICATION_TYPE_BATTERY);
        }
        findQuota();
    }

    function subscribe(type as Complications.Type) as Boolean {
        try {
            var id = new Complications.Id(type);
            Complications.subscribeToUpdates(id);
            take(Complications.getComplication(id));
            return true;
        } catch (e) {
            return false;
        }
    }

    //! Cari complication privat app T3 Gauge lalu berlangganan. Diulang saat tampil/bangun selama
    //! belum ketemu (app bisa dipasang setelah watch face).
    function findQuota() as Void {
        if (_qId != null || !(Toybox has :Complications)) {
            return;
        }
        try {
            var it = Complications.getComplications();
            var c = it.next();
            while (c != null) {
                var lbl = c.longLabel;
                var id = c.complicationId;
                if (id != null && c.getType() == Complications.COMPLICATION_TYPE_INVALID && lbl instanceof String && LABEL.equals(lbl)) {
                    // _qId baru diisi setelah langganan berhasil, supaya yang gagal dicari ulang nanti.
                    Complications.subscribeToUpdates(id);
                    _qId = id;
                    take(c);
                    return;
                }
                c = it.next();
            }
        } catch (e) {
        }
    }

    //! Nggak memanggil WatchUi.requestUpdate: watch face sudah digambar ulang tiap detik saat bangun dan
    //! tiap menit saat tidur, jadi nilai baru ikut terbawa di gambar berikutnya.
    function onComplication(id as Complications.Id) as Void {
        try {
            take(Complications.getComplication(id));
        } catch (e) {
            // Publisher di-uninstall (ComplicationNotFoundException): cuma complication app yang bisa hilang.
            if (id.equals(_qId)) {
                _qId = null;
                _payload = null;
            }
        }
    }

    function take(c as Complications.Complication) as Void {
        var t = c.getType();
        var v = c.value;
        if (t == Complications.COMPLICATION_TYPE_HEART_RATE) {
            _hr = num(v);
        } else if (t == Complications.COMPLICATION_TYPE_BATTERY) {
            _batt = num(v);
        } else if (t == Complications.COMPLICATION_TYPE_INVALID) {
            var lbl = c.longLabel;
            if (lbl instanceof String && LABEL.equals(lbl)) {
                _payload = (v instanceof String) ? v as String : null;
            }
        }
    }

    function num(v as Object?) as Number? {
        if (v instanceof Number) {
            return v as Number;
        }
        if (v instanceof Float || v instanceof Double || v instanceof Long) {
            return (v as Float or Double or Long).toNumber();
        }
        return null;
    }

    //! Tahan lama di watch face: buka app penerbit complication kuota (WatchFaceDelegate.onPress).
    function openApp() as Boolean {
        findQuota();
        if (_qId == null) {
            return false;
        }
        try {
            Complications.exitTo(_qId as Complications.Id);
            return true;
        } catch (e) {
            return false;  // AppNotInstalledException dll.
        }
    }

    function onExitSleep() as Void {
        _awake = true;
        findQuota();
        WatchUi.requestUpdate();
    }

    function onEnterSleep() as Void {
        _awake = false;
        WatchUi.requestUpdate();
    }

    // ---------------------------------------------------------------- gambar

    function onUpdate(dc as Graphics.Dc) as Void {
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        var clock = System.getClockTime();
        var h = clock.hour;
        var m = clock.min;
        var s = clock.sec;
        if (Sample.CLOCK >= 0) {
            h = Sample.CLOCK / 100;
            m = Sample.CLOCK % 100;
            s = Sample.SEC;
        }
        if (!_awake) {
            s = -1;
        }
        _hDeg = Geo.hourDeg(h, m);
        _mDeg = Geo.minDeg(m);

        var nowM = Time.now();
        var now = nowM.value();
        var info = Gregorian.info(nowM, Time.FORMAT_SHORT);
        var dow = FaceText.dow(info.day_of_week as Number);
        var day = (info.day as Number).format("%d");

        var payload = _payload;
        if (Sample.FORCE || ((payload == null || payload.length() == 0) && Sample.PAYLOAD.length() > 0)) {
            payload = Sample.PAYLOAD;
        }
        // Kuota per provider (Dial.quota): [sisa 5h, perkiraan, sisa 7d, basi] x Claude, Gemini + umur label.
        var q = Dial.quota(Quota.decode(payload), now);

        var hr = _hr;
        var batt = _batt;
        if (Sample.FORCE) {
            hr = Sample.HR >= 0 ? Sample.HR : null;
            batt = Sample.BATT >= 0 ? Sample.BATT : null;
        } else {
            if (hr == null && Sample.HR >= 0) {
                hr = Sample.HR;
            }
            if (batt == null && Sample.BATT >= 0) {
                batt = Sample.BATT;
            }
        }
        if (hr != null && hr <= 0) {
            hr = null;
        }
        if (batt == null) {
            batt = System.getSystemStats().battery.toNumber();
        }
        batt = batt < 0 ? 0 : (batt > 100 ? 100 : batt);

        if (!_awake && System.getDeviceSettings().requiresBurnInProtection) {
            drawAod(dc, m, q, dow, day, hr, batt);
            return;
        }

        drawDial(dc);
        drawSub(dc, 106, q[0], q[1] == 1, q[2], q[3] == 1, 0);
        drawSub(dc, 284, q[4], q[5] == 1, q[6], q[7] == 1, 2);
        drawTop(dc, dow, day, hr);
        drawBottom(dc, batt, q[8]);
        drawHands(dc, s);
    }

    function drawDial(dc as Graphics.Dc) as Void {
        dc.setPenWidth(1);
        dc.setColor(0x222222, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(C, C, 193);
        dc.setColor(0x686868, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 60; i++) {
            if (i % 5 != 0) {
                line(dc, C, C, i * 6, 184, 190);
            }
        }
        dc.setColor(0xD8D8D4, Graphics.COLOR_TRANSPARENT);
        for (var hh = 1; hh < 12; hh++) {
            if (hh != 3 && hh != 9) {
                dc.fillPolygon(rect(C, C, hh * 30, hh == 6 ? 172 : 166, 183, 1.75));
            }
        }
        dc.fillPolygon(rect(C, C, -2.2, 160, 183, 1.5));
        dc.fillPolygon(rect(C, C, 2.2, 160, 183, 1.5));
        dc.setColor(TC, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(C, C - 188, 2);
    }

    //! Subdial kuota 5 jam. v = sisa 0..100 atau -1 (nggak ada data), week = sisa mingguan,
    //! logo = indeks _logo (0 Claude, 2 Gemini).
    function drawSub(dc as Graphics.Dc, cx as Number, v as Number, est as Boolean, week as Number, stale as Boolean, logo as Number) as Void {
        var cy = C;
        var r = 60;
        var none = v < 0;
        var lv = none ? 0 : level(v);
        var dim = stale || est;

        dc.setColor(0x0B0C0E, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, r);
        dc.setPenWidth(2);
        dc.setColor(0x282B30, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, r);
        dc.setPenWidth(1);
        dc.setColor(0x15171A, Graphics.COLOR_TRANSPARENT);
        for (var k = 0; k < 4; k++) {
            dc.drawCircle(cx, cy, 14 + k * 7);
        }

        arc(dc, cx, cy, r - 5, 0, 100, (!none && v <= 0) ? 0x3A1214 : 0x202226, 3);
        if (!none) {
            arc(dc, cx, cy, r - 5, 0, 10, v <= 0 ? 0x3A1214 : 0x4A1719, 3);
            if (v > 0) {
                arc(dc, cx, cy, r - 5, 0, v, dim ? DIM[lv] : LV[lv], 3);
            }
        }
        dc.setPenWidth(1);
        for (var i = 0; i <= 10; i++) {
            var big = i % 5 == 0;
            var a = Geo.subAngle(i * 10);
            dc.setColor((i == 1 && !none) ? 0x6E2427 : (big ? 0x808080 : 0x4A4A4A), Graphics.COLOR_TRANSPARENT);
            if (big) {
                // Poligon 1,6 px (mockup) lebih tipis daripada drawLine 2 px.
                dc.fillPolygon(rect(cx, cy, a, r - 17, r - 9, 0.8));
            } else {
                line(dc, cx, cy, a, r - 13, r - 9);
            }
        }

        // Angka pindah ke atas hub (dan logo ke bawah) kalau jarum jam/menit menimpa kotak angka.
        var swap = hits(cx, cy + 20, cy + 50, 24);
        var numY = swap ? cy - 14 : cy + 43;
        var logoY = swap ? cy + 22 : cy - 37;
        var logoHit = hits(cx, logoY, logoY + 18, 12);
        // Logo yang sudah pindah ke bawah dan masih tertimpa jarum disembunyikan (tepi alpha-nya
        // membentuk halo di sekitar jarum).
        if (!(swap && logoHit)) {
            dc.drawBitmap(cx - 9, logoY, _logo[logo + ((none || stale || logoHit) ? 1 : 0)]);
        }

        if (!none) {
            var nc = dim ? 0x7A7E84 : (v <= 30 ? LV[lv] : HC);
            dc.setColor(nc, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(needle(cx, cy, Geo.subAngle(v), r - 16, 9, 2.2));
        }
        dc.setColor(HC, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, 3);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, 1);

        var txt = none ? "--" : v.format("%d");
        var font = txt.length() >= 3 ? _fQuota3 : _fQuota;
        dc.setColor(none ? 0x555555 : (dim ? 0x7A7A76 : (v <= 30 ? LV[lv] : 0xEDEDEA)), Graphics.COLOR_TRANSPARENT);
        textB(dc, cx, numY, font, txt, Graphics.TEXT_JUSTIFY_CENTER);
        var w = dc.getTextWidthInPixels(txt, font);
        if (est) {
            dc.setColor(0x8A8A8A, Graphics.COLOR_TRANSPARENT);
            textB(dc, cx - w / 2 - 3, numY - 11, _fTilde, "~", Graphics.TEXT_JUSTIFY_RIGHT);
        }
        // Titik mingguan kritis di sumbu tengah subdial, tepat di bawah poros jarum (keputusan Nopal
        // 18 Des 2026: simetris, bukan di kanan atas angka). Normal: di tengah celah poros (cy+3) dan
        // puncak angka (~cy+25). Saat angka pindah ke atas, titik tetap di bawah poros, di atas logo (cy+22).
        if (!none && week >= 0 && week <= 10) {
            var dy = cy + (swap ? 12 : 14);
            dc.setColor(0x0B0C0E, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(cx, dy, 4.5);
            dc.setColor(LV[2], Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(cx, dy, 3.5);
        }
    }

    //! Blok atas: hari + tanggal, HR + BPM, gelombang jantung.
    function drawTop(dc as Graphics.Dc, dow as String, day as String, hr as Number?) as Void {
        tracked(dc, C, 66, _fDate, [dow + " ", day], [0x9CA0A6, RH], 2.0);

        var none = hr == null;
        var hv = none ? "--" : (hr as Number).format("%d");
        var w1 = dc.getTextWidthInPixels(hv, _fHr);
        var w2 = trackedWidth(dc, _fLbl, "BPM", 1.6);
        var x = C - (w1 + 5 + w2) / 2;
        dc.setColor(none ? 0x555555 : ((hr as Number) >= 145 ? TC : 0xDCDBD6), Graphics.COLOR_TRANSPARENT);
        textB(dc, x, 96, _fHr, hv, Graphics.TEXT_JUSTIFY_LEFT);
        trackedAt(dc, x + w1 + 5, 96, _fLbl, "BPM", 0x8E8A86, 1.6);

        var x0 = C - 36;
        var y = 114;
        if (none) {
            dc.setPenWidth(1);
            dc.setColor(0x343840, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(x0, y, x0 + 72, y);
            dc.setColor(0x4E535C, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x0 + 72, y, 1.5);
            return;
        }
        var dim = Geo.handHits(_mDeg, 168, C, 103, 121, 38);
        var e1 = Ecg.STYLE == 1;
        var p = Ecg.points(x0, 72, y, 10, e1 ? 1 : Ecg.beats(hr as Number));
        // Warna [ekor, tengah, kepala, titik]; redup = tabel lineDim mockup (ekor diskalakan ikut #502C22).
        var col = dim ? ECG_DIM : ECG;
        for (var i = 2; i < p.size(); i += 2) {
            var f = ((p[i] + p[i - 2]) / 2 - x0) / 72.0;
            var k = (e1 || f >= 0.72) ? 2 : (f < 0.35 ? 0 : 1);
            dc.setPenWidth(k == 2 ? 2 : 1);
            dc.setColor(col[k], Graphics.COLOR_TRANSPARENT);
            dc.drawLine(p[i - 2], p[i - 1], p[i], p[i + 1]);
        }
        dc.setColor(col[3], Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x0 + 72, y, 2.2);
    }

    //! Blok bawah: 10 bar baterai, angka, label PWR / LOW / umur data kuota.
    //! age = umur provider basi paling tua (detik), 0 kalau nggak ada yang basi.
    function drawBottom(dc as Graphics.Dc, v as Number, age as Number) as Void {
        var stale = age > 0;
        var bc = FaceText.battColor(v);
        var dim = Geo.handHits(_mDeg, 168, C, 276, 288, 40);
        var lit = (v + 5) / 10;
        lit = lit > 10 ? 10 : (lit < 1 && v > 0 ? 1 : lit);
        var x0 = C - 36.0;
        for (var i = 0; i < 10; i++) {
            var lead = i == lit - 1;
            var hh = lead ? 10.0 : 7.0;
            var c = lead ? (bc >= 0 ? bc : 0xC8CCD2) : (i < lit ? (bc >= 0 ? bc : 0x7C8188) : 0x2E323A);
            dc.setColor(dim ? fade(c, 45) : c, Graphics.COLOR_TRANSPARENT);
            var bx = x0 + i * 7.6;
            dc.fillPolygon([[bx, 282 - hh / 2], [bx + 3.6, 282 - hh / 2], [bx + 3.6, 282 + hh / 2], [bx, 282 + hh / 2]]);
        }
        dc.setColor(bc >= 0 ? bc : 0xB4B8BE, Graphics.COLOR_TRANSPARENT);
        textB(dc, C, 311, _fBatt, v.format("%d"), Graphics.TEXT_JUSTIFY_CENTER);

        var lbl = stale ? FaceText.age(age) : (v <= 10 ? "LOW" : "PWR");
        var lc = stale ? LV[1] : (v <= 10 ? 0xE07B39 : 0x858990);
        tracked(dc, C, 330, _fLbl, [lbl], [lc], 2.4);
    }

    //! Jarum blok H3: halo hitam 3 px, ujung menit 10 px terakota, detik cuma saat bangun.
    function drawHands(dc as Graphics.Dc, sec as Number) as Void {
        handBar(dc, _hDeg, 95, 3.25, 12, false);
        handBar(dc, _mDeg, 168, 2.0, 15, true);
        if (sec >= 0) {
            dc.setColor(TC, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(rect(C, C, sec * 6, -24, 184, 0.7));
        }
        dc.setColor(RH, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(C, C, 6.5);
        dc.setColor(sec >= 0 ? TC : Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(C, C, 2.5);
    }

    function handBar(dc as Graphics.Dc, deg as Float, len as Number, hw as Float, tail as Number, tip as Boolean) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(rect(C, C, deg, -tail - 3, len + 3, hw + 3));
        dc.setColor(RH, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(rect(C, C, deg, -tail, len, hw));
        if (tip) {
            dc.setColor(TC, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(rect(C, C, deg, len - 10, len, hw));
        }
    }

    //! Always-on (AMOLED, requiresBurnInProtection): sedikit piksel menyala, semua digeser tiap menit.
    //! q = Dial.quota (basi dinilai per provider).
    function drawAod(dc as Graphics.Dc, m as Number, q as Array<Number>, dow as String, day as String, hr as Number?, batt as Number) as Void {
        var off = Shift.offset(m);
        var cx = C + off[0];
        var cy = C + off[1];

        dc.setColor(0x585854, Graphics.COLOR_TRANSPARENT);
        for (var h = 0; h < 12; h++) {
            if (h == 0) {
                dc.fillPolygon(rect(cx, cy, -2.2, 174, 182, 0.75));
                dc.fillPolygon(rect(cx, cy, 2.2, 174, 182, 0.75));
            } else {
                dc.fillPolygon(rect(cx, cy, h * 30, 174, 182, 0.75));
            }
        }

        for (var i = 0; i < 2; i++) {
            var sx = (i == 0 ? 106 : 284) + off[0];
            var v = q[i * Dial.N];
            var est = q[i * Dial.N + 1] == 1;
            var old = q[i * Dial.N + 3] == 1;
            if (v > 0 && !old) {
                arc(dc, sx, cy, 55, 0, v, DA[level(v)], 2);
            }
            // Sama dengan mode aktif: angka pindah ke atas pusat subdial kalau tertimpa jarum, tanda
            // perkiraan "~" superskrip di kiri angka. Data basi diredupkan.
            var swap = hits(i == 0 ? 106 : 284, C + 20, C + 50, 24);
            var ny = cy + (swap ? -14 : 43);
            var txt = v < 0 ? "--" : v.format("%d");
            dc.setColor(old ? 0x585854 : 0x8E8E8A, Graphics.COLOR_TRANSPARENT);
            textB(dc, sx, ny, _fAod, txt, Graphics.TEXT_JUSTIFY_CENTER);
            if (est && v >= 0) {
                dc.setColor(old ? 0x4A4A47 : 0x6E6E6A, Graphics.COLOR_TRANSPARENT);
                textB(dc, sx - dc.getTextWidthInPixels(txt, _fAod) / 2 - 2, ny - 9, _fTilde, "~", Graphics.TEXT_JUSTIFY_RIGHT);
            }
        }

        tracked(dc, cx, 66 + off[1], _fDate, [dow + " " + day], [0x82868C], 2.0);

        var hv = FaceText.vital(hr);
        var hx = cx + 4;
        var hw = dc.getTextWidthInPixels(hv, _fAodHr);
        if (hr != null) {
            // Titik "detak" cuma kalau ada HR; tanpa HR cukup "--".
            dc.setColor(0x7A4232, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(hx - hw / 2 - 10, 89 + off[1], 2);
        }
        dc.setColor(0x7A7A76, Graphics.COLOR_TRANSPARENT);
        textB(dc, hx, 96 + off[1], _fAodHr, hv, Graphics.TEXT_JUSTIFY_CENTER);

        dc.setColor(batt <= 20 ? 0x8C6120 : 0x7A7A76, Graphics.COLOR_TRANSPARENT);
        textB(dc, cx, 311 + off[1], _fAod, batt.format("%d"), Graphics.TEXT_JUSTIFY_CENTER);

        // Jarum kerangka: garis tepi 1,5 px, isi hitam supaya menutupi busur di belakangnya.
        aodHand(dc, cx, cy, _hDeg, 95, 3.25);
        aodHand(dc, cx, cy, _mDeg, 168, 2.0);
        dc.setColor(0x989892, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, 6.75);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, 5.25);
    }

    function aodHand(dc as Graphics.Dc, cx as Number, cy as Number, deg as Float, len as Number, hw as Float) as Void {
        dc.setColor(0x989892, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(rect(cx, cy, deg, 13.25, len + 0.75, hw + 0.75));
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(rect(cx, cy, deg, 14.75, len - 0.75, hw - 0.75));
    }

    // ---------------------------------------------------------------- helper gambar

    //! 0 = ok (> 30), 1 = warn (11..30), 2 = crit (<= 10), dari persen sisa.
    function level(v as Number) as Number {
        return v <= 10 ? 2 : (v <= 30 ? 1 : 0);
    }

    function hits(boxCx as Number, top as Number, bottom as Number, halfW as Number) as Boolean {
        return Geo.handHits(_hDeg, 95, boxCx, top, bottom, halfW) || Geo.handHits(_mDeg, 168, boxCx, top, bottom, halfW);
    }

    //! Persegi panjang di sepanjang sudut deg dari radius r0 ke r1, setengah lebar hw (ujung datar).
    function rect(cx as Numeric, cy as Numeric, deg as Numeric, r0 as Numeric, r1 as Numeric, hw as Numeric) as Array<Graphics.Point2D> {
        var a = Math.toRadians(deg.toFloat());
        var dx = Math.sin(a);
        var dy = -Math.cos(a);
        var nx = -dy * hw;
        var ny = dx * hw;
        return [
            [cx + dx * r0 - nx, cy + dy * r0 - ny],
            [cx + dx * r1 - nx, cy + dy * r1 - ny],
            [cx + dx * r1 + nx, cy + dy * r1 + ny],
            [cx + dx * r0 + nx, cy + dy * r0 + ny]
        ] as Array<Graphics.Point2D>;
    }

    //! Jarum subdial: trapesium dari ekor (lebar 2*hw) ke ujung selebar 2*TIP_HW. Ujung runcing murni
    //! (segitiga) hilang ditelan anti-alias di sudut diagonal.
    const TIP_HW = 0.6;
    function needle(cx as Numeric, cy as Numeric, deg as Numeric, len as Numeric, tail as Numeric, hw as Numeric) as Array<Graphics.Point2D> {
        var a = Math.toRadians(deg.toFloat());
        var dx = Math.sin(a);
        var dy = -Math.cos(a);
        var bx = cx - dx * tail;
        var by = cy - dy * tail;
        var tx = cx + dx * len;
        var ty = cy + dy * len;
        return [
            [bx - dy * hw, by + dx * hw],
            [tx - dy * TIP_HW, ty + dx * TIP_HW],
            [tx + dy * TIP_HW, ty - dx * TIP_HW],
            [bx + dy * hw, by - dx * hw]
        ] as Array<Graphics.Point2D>;
    }

    function line(dc as Graphics.Dc, cx as Numeric, cy as Numeric, deg as Numeric, r0 as Numeric, r1 as Numeric) as Void {
        var p0 = Geo.pt(cx, cy, r0, deg);
        var p1 = Geo.pt(cx, cy, r1, deg);
        dc.drawLine(p0[0], p0[1], p1[0], p1[1]);
    }

    //! Busur skala subdial dari persen p0 ke p1 (searah jarum jam).
    function arc(dc as Graphics.Dc, cx as Numeric, cy as Numeric, r as Numeric, p0 as Numeric, p1 as Numeric, color as Number, w as Number) as Void {
        if (p1 <= p0) {
            return;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(w);
        dc.drawArc(cx, cy, r, Graphics.ARC_CLOCKWISE, ciqF(Geo.subAngle(p0)), ciqF(Geo.subAngle(p1)));
    }

    function ciqF(deg as Float) as Float {
        var d = 90.0 - deg;
        while (d < 0) {
            d += 360.0;
        }
        while (d >= 360) {
            d -= 360.0;
        }
        return d;
    }

    //! Warna dikali pct/100 di atas hitam (pengganti opacity).
    function fade(c as Number, pct as Number) as Number {
        return ((((c >> 16) & 0xFF) * pct / 100) << 16) | ((((c >> 8) & 0xFF) * pct / 100) << 8) | ((c & 0xFF) * pct / 100);
    }

    //! drawText dengan y = garis dasar (baseline), seperti SVG di mockup.
    function textB(dc as Graphics.Dc, x as Numeric, baseline as Numeric, font as Graphics.FontType, s as String, just as Number) as Void {
        dc.drawText(x, baseline - Graphics.getFontAscent(font), font, s, just);
    }

    //! Lebar teks bertracking: tracking cuma di antara karakter (len - 1), bukan setelah yang terakhir,
    //! supaya teks yang di-center nggak bergeser ke kiri.
    function trackedWidth(dc as Graphics.Dc, font as Graphics.FontType, s as String, tr as Float) as Float {
        var n = s.length();
        return dc.getTextWidthInPixels(s, font) + (n > 1 ? tr * (n - 1) : 0.0);
    }

    //! Teks bertracking (letter-spacing) di-center di x; segs digambar berurutan dengan warna masing-masing.
    function tracked(dc as Graphics.Dc, x as Numeric, baseline as Numeric, font as Graphics.FontType, segs as Array<String>, colors as Array<Number>, tr as Float) as Void {
        var all = "";
        for (var i = 0; i < segs.size(); i++) {
            all += segs[i];
        }
        var cur = x - trackedWidth(dc, font, all, tr) / 2;
        for (var i = 0; i < segs.size(); i++) {
            cur = trackedAt(dc, cur, baseline, font, segs[i], colors[i], tr);
        }
    }

    //! Gambar per karakter mulai x; mengembalikan x setelah karakter terakhir (+ tracking).
    function trackedAt(dc as Graphics.Dc, x as Numeric, baseline as Numeric, font as Graphics.FontType, s as String, color as Number, tr as Float) as Float {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        var cur = x.toFloat();
        var chars = s.toCharArray();
        for (var i = 0; i < chars.size(); i++) {
            var ch = chars[i].toString();
            textB(dc, Math.round(cur), baseline, font, ch, Graphics.TEXT_JUSTIFY_LEFT);
            cur += dc.getTextWidthInPixels(ch, font) + tr;
        }
        return cur;
    }
}

class T3FaceDelegate extends WatchUi.WatchFaceDelegate {
    var _view as T3FaceView;

    function initialize(view as T3FaceView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    //! Tahan (touch and hold) di area dial (r <= 150 dari pusat) membuka app T3 Gauge.
    function onPress(e as WatchUi.ClickEvent) as Boolean {
        var xy = e.getCoordinates();
        var dx = xy[0] - 195;
        var dy = xy[1] - 195;
        if (dx * dx + dy * dy > 150 * 150) {
            return false;
        }
        return _view.openApp();
    }
}
