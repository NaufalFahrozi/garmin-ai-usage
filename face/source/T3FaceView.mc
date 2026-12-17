import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

//! Kerangka sementara (Tahap 4): jam + tanggal. Tampilan "Cermin" lengkap dibangun di Tahap 5
//! sesuai docs/desain-watchface.md.
class T3FaceView extends WatchUi.WatchFace {
    function initialize() {
        WatchFace.initialize();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var t = System.getClockTime();
        dc.drawText(195, 180, Graphics.FONT_MEDIUM, t.hour.format("%02d") + ":" + t.min.format("%02d"), Graphics.TEXT_JUSTIFY_CENTER);
    }
}

class T3FaceDelegate extends WatchUi.WatchFaceDelegate {
    function initialize(view as T3FaceView) {
        WatchFaceDelegate.initialize();
    }
}
