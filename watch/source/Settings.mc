import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

//! Setelan di jam sendiri. App sideload nggak punya halaman setelan di Garmin Connect
//! (docs/riset-connectiq.md 5.1), jadi setelan disimpan di Application.Storage lewat menu di app.
//! Dibaca juga oleh background (notifikasi), makanya modul ini ikut ke background.
(:background :glance)
module Prefs {
    const LEVELS = [80, 90, 95];

    //! Notifikasi nyala? Default dari build (Config.NOTIFY, NOTIFY=0 di watch/.env mematikan).
    function alertsOn() as Boolean {
        var v = Application.Storage.getValue("nOn");
        return (v instanceof Boolean) ? v as Boolean : Config.NOTIFY;
    }

    //! Ambang persen sesi 5 jam untuk notifikasi peringatan (default 90).
    function alertAt() as Number {
        var v = Application.Storage.getValue("nAt");
        return (v instanceof Number && (v as Number) >= 50 && (v as Number) <= 100) ? v as Number : 90;
    }
}

//! Menu setelan: tahan UP di app (perilaku "menu" Forerunner, BehaviorDelegate.onMenu).
//! Menu2 / ToggleMenuItem: API 3.0.0 (SDK docs Toybox/WatchUi/Menu2.html).
module SettingsMenu {
    function open() as Void {
        var m = new WatchUi.Menu2({:title => "Settings"});
        m.addItem(new WatchUi.ToggleMenuItem("Alerts", "5h limit & reset", :alerts, Prefs.alertsOn(), null));
        m.addItem(new WatchUi.MenuItem("Alert at", atText(Prefs.alertAt()), :at, null));
        WatchUi.pushView(m, new SettingsDelegate(), WatchUi.SLIDE_UP);
    }

    function atText(n as Number) as String {
        return "5h at " + n.format("%d") + "%";
    }
}

class SettingsDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        try {
            if (id == :alerts && item instanceof WatchUi.ToggleMenuItem) {
                var on = (item as WatchUi.ToggleMenuItem).isEnabled();
                Application.Storage.setValue("nOn", on);
                if (!on) {
                    // Hapus jejak alert lama supaya saat Alerts dinyalakan lagi nanti nggak langsung
                    // memicu notifikasi "5h reset" basi dari sesi lama.
                    Application.Storage.deleteValue("al");
                }
            } else if (id == :at) {
                // Putar 80 -> 90 -> 95 -> 80.
                var cur = Prefs.alertAt();
                var levels = Prefs.LEVELS;
                var next = levels[0] as Number;
                for (var i = 0; i < levels.size(); i++) {
                    if ((levels[i] as Number) > cur) {
                        next = levels[i] as Number;
                        break;
                    }
                }
                Application.Storage.setValue("nAt", next);
                item.setSubLabel(SettingsMenu.atText(next));
                WatchUi.requestUpdate();
            }
        } catch (e) {
            // Storage gagal: biarkan setelan sebelumnya.
        }
    }
}
