import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class T3FaceApp extends Application.AppBase {
    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        var view = new T3FaceView();
        return [view, new T3FaceDelegate(view)];
    }
}
