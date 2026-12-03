using Toybox.Application;
using Toybox.WatchUi;

class AirbusPFDApp extends Application.AppBase {
    function initialize() {
        AppBase.initialize();
    }

    function onStart(state) {
    }

    function onStop(state) {
    }

    function getInitialView() {
        return [new AirbusPFDView()];
    }
}
