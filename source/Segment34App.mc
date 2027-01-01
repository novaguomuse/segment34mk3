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

    static function safeNumber(v as Object?, fallback as Number) as Number {
        return v instanceof Number ? v as Number : fallback;
    }
    static function safeString(v as Object?) as String {
        return v instanceof String ? v as String : "";
    }

    // Location override "lat,lon" or "lat lon": alphaNumeric settings
    // editors may reject comma, so space separator must also parse.
    // Returns [lat, lon] floats or null.
    static function parseLocationOverride(raw as String?) as Array<Float>? {
        if (raw == null || (raw as String).length() == 0) { return null; }
        var s = raw as String;
        var sep = s.find(",");
        if (sep == null) { sep = s.find(" "); }
        if (sep == null || sep == 0) { return null; }
        var lat = s.substring(0, sep).toFloat();
        var lon = s.substring(sep + 1, s.length()).toFloat();
        if (lat == null || lon == null) { return null; }
        if (lat < -90.0f || lat > 90.0f || lon < -180.0f || lon > 180.0f) {
            return null;
        }
        return [lat as Float, lon as Float] as Array<Float>;
    }

    hidden function currentWeatherSignature() as String {
        var provider = ProviderService.normalize(safeNumber(
            Application.Properties.getValue("weatherProvider"), 0));
        return weatherSettingsSignature(
            provider,
            safeString(Application.Properties.getValue(
                ProviderService.keyProperty(provider))),
            safeString(Application.Properties.getValue("owmLocationOverrideV3")),
            safeNumber(Application.Properties.getValue("weatherLine1Shows"), -2),
            safeNumber(Application.Properties.getValue("weatherLine2Shows"), -2),
            safeNumber(Application.Properties.getValue("dateFieldShows"), -2),
            safeNumber(Application.Properties.getValue("aodFieldShows"), -2),
            safeString(Application.Properties.getValue("weatherFormat1V3")),
            safeString(Application.Properties.getValue("weatherFormat2V3")));
    }

    function onSettingsChanged() as Void {
      try { onSettingsChangedInner(); } catch (e) {
        try { scheduleEarliestFetch(); } catch (e2) {}
        try { if (mView != null) { mView.onSettingsChanged(); } } catch (e3) {}
      }
    }

    // Provider prefix of a stored signature, -1 when absent/corrupt.
    static function signatureProvider(signature as String?) as Number {
        if (signature == null) { return -1; }
        var bar = (signature as String).find("|");
        if (bar == null || bar == 0) { return -1; }
        var parsed = (signature as String).substring(0, bar).toNumber();
        return parsed == null ? -1 : parsed as Number;
    }

    // Weather cached by another provider must not render after a switch:
    // Garmin native repopulates on next updateWeather, OWM/Open-Meteo
    // refetch earliest. Stale cross-provider storage showed UNKNOWN/blank.
    static function clearProviderWeatherStorage() as Void {
        var keys = ["current_conditions", "hourly_forecast", "rain_forecast",
            "tomorrow_weather", "wx_error", "wx_error_code", "wx_fcst_diag",
            "wx_last_update",
            "owm_forecast_last_update", "owm_tomorrow_last_update",
            "owm_forecast_high", "owm_forecast_low",
            "owm_full_forecast_attempt",
            "owm_transition_forecast_attempt", "wx_retry_used"];
        for (var i = 0; i < keys.size(); i++) {
            Application.Storage.deleteValue(keys[i]);
        }
    }

    hidden function onSettingsChangedInner() as Void {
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
        if (previous != null && signatureProvider(previous)
                != ProviderService.normalize(safeNumber(Application.Properties.getValue("weatherProvider"), 0))) {
            clearProviderWeatherStorage();
        }
        if (previous == null || !(previous as String).equals(signature)) {
            Application.Storage.deleteValue("wx_last_update");
            Application.Storage.deleteValue("owm_forecast_last_update");
            Application.Storage.deleteValue("owm_tomorrow_last_update");
            WeatherError.clear();
            scheduleEarliestFetch();
            // Blank key after a save: E01 now, not at next fetch.
            // Signature hash:length is 0:0 exactly when key blank.
            var prov = ProviderService.normalize(safeNumber(
                Application.Properties.getValue("weatherProvider"), 0));
            if (ProviderService.needsKey(prov)
                    && signature.find(prov.toString() + "|0:0|") == 0) {
                WeatherError.set(1, 0);
            }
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
        var provider = ProviderService.normalize(safeNumber(Application.Properties.getValue("weatherProvider"), 0));
        if (provider < 1 || provider > 6) {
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

    function updateTemporalEvent() as Void {
        var provider = ProviderService.normalize(safeNumber(Application.Properties.getValue("weatherProvider"), 0));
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
                FetchPolicy.scheduleAt(now + (plan[3] as Number));
            }
        } else if (provider >= 2) {
            var interval = provider == 2
                ? FetchPolicy.currentInterval()
                : ProviderService.interval(provider);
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