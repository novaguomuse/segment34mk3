import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

(:background)
class Segment34App extends Application.AppBase {
    
    var mView;
    
    function initialize() {
        AppBase.initialize();
    }

    // onStart() is called on application start up
    function onStart(state as Dictionary?) as Void {
        updateTemporalEvent();
    }

    function getServiceDelegate() {
        return [new Segment34ServiceDelegate()];
    }

    // onStop() is called when your application is exiting
    function onStop(state as Dictionary?) as Void {
    }

    // Return the initial view of your application here
    (:background_excluded)
    function getInitialView() {
        mView = new Segment34View();
        var delegate = new Segment34Delegate(mView);
        return [mView, delegate];
    }

    function onSettingsChanged() as Void {
        // Reset weather service state so the next temporal event fetches immediately.
        // Keep the cached forecast values (rain_forecast, owm_forecast_*) until
        // that fetch lands: current_conditions is kept and displayed meanwhile,
        // so deleting only some forecast values leaves e.g. a stale
        // precipitation chance ("p") next to a blank next-rain field ("x").
        Application.Storage.deleteValue("wx_last_update");
        Application.Storage.deleteValue("wx_error");
        updateTemporalEvent();
        if (mView != null) {
            mView.onSettingsChanged();
            WatchUi.requestUpdate();
        }
    }

    hidden function updateTemporalEvent() as Void {
        var provider = (Application.Properties.getValue("weatherProvider") as Number);
        if (provider == 1 || provider == 2) {
            var interval = Application.Properties.getValue("owmRefreshInterval") as Number;
            var lastUpdate = Application.Storage.getValue("wx_last_update") as Number?;
            if (lastUpdate != null) {
                // Anchor to the last successful update. Re-registering a
                // Duration on every onStart() resets the phase and can push
                // the next fetch out indefinitely.
                var next = (lastUpdate as Number) + interval;
                var now = Time.now().value();
                if (next <= now) { next = now + 300; }
                Background.registerForTemporalEvent(new Time.Moment(next));
            } else {
                Background.registerForTemporalEvent(new Time.Duration(300));
            }
        } else {
            Background.deleteTemporalEvent();
        }
    }

}

function getApp() as Segment34App {
    return Application.getApp() as Segment34App;
}