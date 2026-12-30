import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Weather;

(:background)
class Segment34ServiceDelegate extends System.ServiceDelegate {

    function initialize() {
        System.ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
      try { onTemporalEventInner(); } catch (e) {
        try {
            Background.registerForTemporalEvent(
                new Time.Moment(Time.now().value() + 900));
        } catch (e2) {}
      }
    }

    hidden function onTemporalEventInner() as Void {
        var resume = FetchPolicy.currentSleepResumeTime(Time.now().value());
        if (resume > 0) {
            Background.registerForTemporalEvent(new Time.Moment(resume));
            return;
        }
        var wpRaw = Application.Properties.getValue("weatherProvider");
        var weatherProvider = wpRaw instanceof Number ? wpRaw as Number : 0;

        if (weatherProvider != 1 && weatherProvider != 2) { return; }

        // OWM requires an API key; Open-Meteo does not.
        var apiKey = "" as String;
        if (weatherProvider == 1) {
            var keyRaw = Application.Properties.getValue("owmApiKey");
            apiKey = keyRaw instanceof String ? keyRaw as String : "";
            if (apiKey.length() == 0) { Background.registerForTemporalEvent(new Time.Moment(Time.now().value() + 900)); return; }
        }

        // Resolve location: shared between providers.
        // Prefer the manual location override; fall back to Garmin's last known position.
        var lat = 0.0f;
        var lon = 0.0f;
        var hasLocation = false;

        var locRaw = Application.Properties.getValue("owmLocationOverride");
        var locationOverride = locRaw instanceof String ? locRaw as String : "";
        if (locationOverride != null && locationOverride.length() > 0) {
            var commaPos = locationOverride.find(",");
            if (commaPos != null && commaPos > 0) {
                var latStr = locationOverride.substring(0, commaPos);
                var lonStr = locationOverride.substring(commaPos + 1, locationOverride.length());
                if (latStr != null && lonStr != null) {
                    var parsedLat = latStr.toFloat();
                    var parsedLon = lonStr.toFloat();
                    if (parsedLat != null && parsedLon != null) {
                        lat = parsedLat;
                        lon = parsedLon;
                        hasLocation = true;
                    }
                }
            }
        }

        if (!hasLocation) {
            if (!(Weather has :getCurrentConditions)) { Background.registerForTemporalEvent(new Time.Moment(Time.now().value() + 900)); return; }
            var garminCc = Weather.getCurrentConditions();
            if (garminCc == null || garminCc.observationLocationPosition == null) { Background.registerForTemporalEvent(new Time.Moment(Time.now().value() + 900)); return; }
            var deg = garminCc.observationLocationPosition.toDegrees();
            lat = (deg[0] as Decimal).toFloat();
            lon = (deg[1] as Decimal).toFloat();
        }

        // Independent due plan: current configured, forecast adaptive.
        // Either due runs; neither reschedules to next due piece.
        var now = Time.now().value();
        var moved = locationChangedSignificantly(lat, lon);
        if (weatherProvider == 1) {
            var lastCurrent = Application.Storage.getValue("wx_last_update") as Number?;
            var lastForecast = Application.Storage.getValue(
                "owm_forecast_last_update") as Number?;
            var plan = FetchPolicy.fetchPlan(now,
                lastCurrent == null ? 0 : (lastCurrent as Number),
                lastForecast == null ? 0 : (lastForecast as Number),
                FetchPolicy.nextTransitionAt(now),
                FetchPolicy.configuredInterval(), FetchPolicy.currentInterval(),
                FetchPolicy.tomorrowSegmentFresh(now), moved);
            if (!(plan[0] as Boolean) && !(plan[1] as Boolean)) {
                Background.registerForTemporalEvent(
                    new Time.Moment(now + (plan[3] as Number)));
                return;
            }
            var service = new OpenWeatherService();
            service.fetchWeather(lat, lon, apiKey, plan[0] as Boolean,
                plan[1] as Boolean, plan[2] as Boolean);
        } else if (weatherProvider == 2) {
            var lastUpdate = Application.Storage.getValue("wx_last_update") as Number?;
            var interval = FetchPolicy.currentInterval();
            if (lastUpdate != null && now - (lastUpdate as Number) < interval && !moved) {
                Background.registerForTemporalEvent(
                    new Time.Moment((lastUpdate as Number) + interval));
                return;
            }
            var service = new OpenMeteoService();
            service.fetchWeather(lat, lon);
        }
    }

    // Returns true if current position is >~55km from the stored weather location.
    hidden function locationChangedSignificantly(lat as Float, lon as Float) as Boolean {
        var stored = Application.Storage.getValue("current_conditions") as Dictionary?;
        if (stored == null) { return false; }
        var pos = stored.get("observationLocationPosition") as Array?;
        if (pos == null) { return false; }
        var latDiff = lat - (pos[0] as Decimal).toFloat();
        var lonDiff = lon - (pos[1] as Decimal).toFloat();
        if (latDiff < 0.0f) { latDiff = -latDiff; }
        if (lonDiff < 0.0f) { lonDiff = -lonDiff; }
        return latDiff > 0.5f || lonDiff > 0.5f;
    }
}

