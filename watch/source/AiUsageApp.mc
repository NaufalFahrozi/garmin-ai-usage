import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

//! Entry point. Dipakai di tiga konteks: app penuh, glance, dan background service.
(:background :glance)
class AiUsageApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Dictionary?) as Void {
    }

    function onStop(state as Dictionary?) as Void {
    }

    //! Background service: ambil snapshot tiap 5 menit. Cuma dipanggil di konteks background.
    (:typecheck(disableGlanceCheck))
    function getServiceDelegate() as [System.ServiceDelegate] {
        return [new AiUsageServiceDelegate()];
    }

    //! Background menulis Storage langsung lalu exit(null); di sini cukup gambar ulang.
    //! Bisa jalan di konteks glance, jadi glance check tetap aktif.
    (:typecheck(disableBackgroundCheck))
    function onBackgroundData(data as Application.PersistableType) as Void {
        WatchUi.requestUpdate();
    }

    //! Dipanggil saat background menulis Storage ketika app/glance sedang tampil.
    (:typecheck(disableBackgroundCheck))
    function onStorageChanged() as Void {
        WatchUi.requestUpdate();
    }

    (:typecheck(disableBackgroundCheck))
    function getGlanceView() as [WatchUi.GlanceView] or [WatchUi.GlanceView, WatchUi.GlanceViewDelegate] or Null {
        Store.ensureTemporalEvent();
        return [new AiUsageGlanceView()];
    }

    (:typecheck([disableBackgroundCheck, disableGlanceCheck]))
    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        Store.ensureTemporalEvent();
        var view = new AiUsageView();
        return [view, new AiUsageDelegate(view)];
    }
}
