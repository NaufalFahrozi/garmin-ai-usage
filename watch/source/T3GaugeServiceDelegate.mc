import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;

//! Jalan di background (memori 64 KB). Ambil snapshot lalu tulis LANGSUNG ke Storage.
//! Bukan lewat Background.exit(data): antrean onBackgroundData cuma menyimpan payload terakhir,
//! jadi error berikutnya bisa menimpa snapshot segar yang belum sempat dibaca. Storage dari
//! background didukung sejak API 3.2.0 dan memicu AppBase.onStorageChanged().
//! Sumber: SDK docs Core_Topics/Persisting_Data & Connect_IQ_FAQ/How_Do_I_Create_a_Connect_IQ_Background_Service
//! (https://developer.garmin.com/connect-iq/core-topics/persisting-data/).
(:background)
class T3GaugeServiceDelegate extends System.ServiceDelegate {
    private var _start as Number = 0;

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        _start = System.getTimer();
        Fetch.request("b", method(:onReceive));
    }

    function onReceive(responseCode as Number, data as Dictionary or String or Null) as Void {
        var fresh = Fetch.persist(responseCode, data);
        Diag.recordFetch("b", Fetch.resultCode(responseCode, data), System.getTimer() - _start);
        if (fresh && data instanceof Dictionary) {
            Fetch.checkAlerts(data);
        }
        Background.exit(null);
    }
}
