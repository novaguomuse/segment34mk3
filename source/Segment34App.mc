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
        // Settings save forces forecast on next fetch, not hourly wait.
        Application.Storage.deleteValue("owm_forecast_last_update");
        Application.Storage.deleteValue("wx_error");
        scheduleEarliestFetch();
        if (mView != null) {
            mView.onSettingsChanged();
            WatchUi.requestUpdate();
        }
    }

    // Fetch as soon as Garmin allows. A Moment in the past triggers
    // immediately, but temporal events cannot occur less than 5 minutes
    // after the last one, so the earliest valid time is
    // max(now, lastTemporalEvent + 300). This replaces the old
    // Duration(300) registration, whose periodic phase could add up to
    // 5 minutes of extra wait after a settings save.
    // Pure: earliest valid temporal event given last event time (0 = none).
    static function earliestFetchTime(now as Number, lastEvent as Number) as Number {
        if (lastEvent > 0 && lastEvent + 300 > now) { return lastEvent + 300; }
        return now;
    }

    hidden function scheduleEarliestFetch() as Void {
        var provider = (Application.Properties.getValue("weatherProvider") as Number);
        if (provider != 1 && provider != 2) {
            Background.deleteTemporalEvent();
            return;
        }
        var now = Time.now().value();
        var lastValue = 0;
        if (Background has :getLastTemporalEventTime) {
            var lastEvent = Background.getLastTemporalEventTime();
            if (lastEvent != null) { lastValue = lastEvent.value(); }
        }
        var next = earliestFetchTime(now, lastValue);
        try {
            Background.registerForTemporalEvent(new Time.Moment(next));
        } catch (e) {
            // Too soon after the last event despite the check above
            // (clock or registration race): fall back to 5 minutes out.
            try {
                Background.registerForTemporalEvent(new Time.Moment(now + 300));
            } catch (e2) {}
        }
    }

    hidden function updateTemporalEvent() as Void {
        var provider = (Application.Properties.getValue("weatherProvider") as Number);
        if (provider == 1 || provider == 2) {
            var interval = FetchPolicy.currentInterval();
            var lastUpdate = Application.Storage.getValue("wx_last_update") as Number?;
            if (lastUpdate != null) {
                // Anchor to the last successful update. Re-registering a
                // Duration on every onStart() resets the phase and can push
                // the next fetch out indefinitely.
                var next = (lastUpdate as Number) + interval;
                var now = Time.now().value();
                if (next <= now) {
                    scheduleEarliestFetch();
                } else {
                    Background.registerForTemporalEvent(new Time.Moment(next));
                }
            } else {
                scheduleEarliestFetch();
            }
        } else {
            Background.deleteTemporalEvent();
        }
    }

}

function getApp() as Segment34App {
    return Application.getApp() as Segment34App;
}