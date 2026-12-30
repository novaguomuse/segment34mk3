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

    // Signature of weather-relevant settings only. Visual settings
    // (colors, fonts, layout) are excluded so a visual-only save does
    // not force a forecast download. API key contributes a hash and
    // length, never its value, to stored state.
    static function weatherSettingsSignature(provider as Number,
            apiKey as String, location as String, line1 as Number,
            line2 as Number, dateLine as Number, aodLine as Number,
            format1 as String, format2 as String) as String {
        var hash = 0;
        for (var i = 0; i < apiKey.length(); i++) {
            hash = (hash * 31 + apiKey.substring(i, i + 1).hashCode()) % 1000000007;
            if (hash < 0) { hash = -hash; }
        }
        return provider.toString() + "|" + hash.toString() + ":"
            + apiKey.length().toString() + "|" + location + "|"
            + line1.toString() + "|" + line2.toString() + "|"
            + dateLine.toString() + "|" + aodLine.toString() + "|"
            + format1 + "|" + format2;
    }

    hidden function currentWeatherSignature() as String {
        var format1 = Application.Properties.getValue("weatherFormat1") as String?;
        var format2 = Application.Properties.getValue("weatherFormat2") as String?;
        var location = Application.Properties.getValue("owmLocationOverride") as String?;
        var apiKey = Application.Properties.getValue("owmApiKey") as String?;
        return weatherSettingsSignature(
            Application.Properties.getValue("weatherProvider") as Number,
            apiKey == null ? "" : (apiKey as String),
            location == null ? "" : (location as String),
            Application.Properties.getValue("weatherLine1Shows") as Number,
            Application.Properties.getValue("weatherLine2Shows") as Number,
            Application.Properties.getValue("dateFieldShows") as Number,
            Application.Properties.getValue("aodFieldShows") as Number,
            format1 == null ? "" : (format1 as String),
            format2 == null ? "" : (format2 as String));
    }

    function onSettingsChanged() as Void {
        // Force a fetch only when weather-relevant settings changed
        // (provider, key, location, weather lines/formats). Visual-only
        // saves keep the existing schedule and cached forecast.
        // No stored signature (first save after upgrade) forces once.
        // Keep cached forecast values until a forced fetch lands:
        // deleting only some leaves stale fields next to blank ones.
        var signature = currentWeatherSignature();
        var previous = Application.Storage.getValue(
            "wx_settings_signature") as String?;
        Application.Storage.setValue("wx_settings_signature", signature);
        if (previous == null || !(previous as String).equals(signature)) {
            Application.Storage.deleteValue("wx_last_update");
            Application.Storage.deleteValue("owm_forecast_last_update");
            Application.Storage.deleteValue("owm_tomorrow_last_update");
            Application.Storage.deleteValue("wx_error");
            scheduleEarliestFetch();
        } else {
            // Visual/interval-only save: re-anchor schedule to last
            // update with current interval, no forced download.
            updateTemporalEvent();
        }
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
        if (provider == 1) {
            var now = Time.now().value();
            var lastCurrent = Application.Storage.getValue("wx_last_update") as Number?;
            var lastForecast = Application.Storage.getValue(
                "owm_forecast_last_update") as Number?;
            var plan = FetchPolicy.fetchPlan(now,
                lastCurrent == null ? 0 : (lastCurrent as Number),
                lastForecast == null ? 0 : (lastForecast as Number),
                FetchPolicy.nextTransitionAt(now),
                FetchPolicy.configuredInterval(), FetchPolicy.currentInterval(),
                FetchPolicy.tomorrowSegmentFresh(now), false);
            if ((plan[0] as Boolean) || (plan[1] as Boolean)) {
                scheduleEarliestFetch();
            } else {
                Background.registerForTemporalEvent(
                    new Time.Moment(now + (plan[3] as Number)));
            }
        } else if (provider == 2) {
            var interval = FetchPolicy.currentInterval();
            var lastUpdate = Application.Storage.getValue("wx_last_update") as Number?;
            if (lastUpdate != null) {
                var next = (lastUpdate as Number) + interval;
                if (next <= Time.now().value()) {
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