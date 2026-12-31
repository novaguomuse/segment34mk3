import Toybox.Lang;

// Pure cadence and visibility decisions for foreground display values.
// Keeping these separate makes the timing boundaries unit-testable without
// mocking Garmin complications, weather, or the watch-face view.
class RefreshPolicy {

    // lastRefresh uses -1 for "never". A backwards clock forces a refresh
    // rather than extending a stale cache indefinitely.
    static function isDue(lastRefresh as Number, now as Number, intervalSec as Number) as Boolean {
        if (lastRefresh < 0 || now < lastRefresh) { return true; }
        return now - lastRefresh >= intervalSec;
    }

    // Body Battery, recovery, and stress refresh once per minute.
    // Heart rate (9) intentionally remains on the normal 5-second cycle.
    (:testonly)
    static function isMinuteMetric(code as Number) as Boolean {
        return code == 5 || code == 12 || code == 13;
    }

    // Date and celestial values refresh once per hour. The resolver also
    // invalidates this cache at a local-day boundary and on location or
    // settings changes, so an hourly entry cannot carry yesterday's date.
    static function isHourlyValue(code as Number) as Boolean {
        return code == -1 || code == 27
            || code == 35 || code == 36 || code == 43 || code == 56
            || code == 63 || code == 64 || code == 69
            || code == 72 || code == 73 || code == 74;
    }

    // -2 is the hidden setting for fields, icons, bars, and notifications.
    // A zero-width field (for example the fourth field in a three-field
    // layout) is likewise not displayed.
    static function isHidden(code as Number, width as Number) as Boolean {
        return code == -2 || width == 0;
    }

    static function locationSignature(lat as Float, lon as Float) as String {
        return lat.format("%.5f") + "," + lon.format("%.5f");
    }
}
