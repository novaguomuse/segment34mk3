import Toybox.Application;
import Toybox.Lang;

(:background)
class RainForecast {
    static const THRESHOLD = 50;

    hidden var _startWet as Boolean? = null;
    hidden var _lastT as Number = 0;
    hidden var _result as Array? = null;

    function initialize() {}

    // feed(t, pop) -> true when the answer is decided (caller should break)
    function feed(t as Number, pop as Number) as Boolean {
        if (_result != null) { return true; }
        if (_startWet == null) {
            _startWet = (pop >= THRESHOLD);
            _lastT = t;
            return false;
        }
        if (t <= _lastT) { return false; }
        _lastT = t;
        var wet = (pop >= THRESHOLD);
        if (wet != (_startWet as Boolean)) {
            _result = [wet ? 0 : 1, t, pop];
            return true;
        }
        return false;
    }

    // [kind, at, chance]; kind 2/3 if never decided
    function result() as Array? {
        if (_result != null) { return _result; }
        if (_startWet == null) { return null; }
        // _lastT is the start of the last 3h slot fed; coverage runs to
        // its end, so an undecided 8-entry (24h) forecast reports 1D+.
        return [(_startWet as Boolean) ? 3 : 2, _lastT + 10800, 0];
    }

    // Smart context line (field type 79) needs tomorrow daytime weather.
    static function isSmartTomorrowEnabled() as Boolean {
        var line1 = Application.Properties.getValue("weatherLine1Shows") as Number;
        if (line1 == 79) { return true; }
        var line2 = Application.Properties.getValue("weatherLine2Shows") as Number;
        if (line2 == 79) { return true; }
        var dateLine = Application.Properties.getValue("dateFieldShows") as Number;
        if (dateLine == 79) { return true; }
        var aodLine = Application.Properties.getValue("aodFieldShows") as Number;
        return (aodLine == 79);
    }

    static function isExtendedForecastEnabled() as Boolean {
        return isEnabled() || isSmartTomorrowEnabled();
    }

    // [tomorrowLocalMidnight, windowStart, windowEnd] epoch seconds.
    // Daytime window is 05:00 to 22:00 local tomorrow.
    static function tomorrowWindow(now as Number, tzOffsetSec as Number) as Array {
        var localNow = now + tzOffsetSec;
        var localMidnight = (localNow / 86400) * 86400;
        var dayStart = localMidnight - tzOffsetSec + 86400;
        return [dayStart, dayStart + 5 * 3600, dayStart + 22 * 3600];
    }

    static function isEnabled() as Boolean {
        // Smart weather line (field type 77) needs the rain transition too.
        var line1 = Application.Properties.getValue("weatherLine1Shows") as Number;
        if (line1 == 77) { return true; }
        var line2 = Application.Properties.getValue("weatherLine2Shows") as Number;
        if (line2 == 77) { return true; }
        var dateLine = Application.Properties.getValue("dateFieldShows") as Number;
        if (dateLine == 77) { return true; }
        var aodLine = Application.Properties.getValue("aodFieldShows") as Number;
        if (aodLine == 77) { return true; }
        var f1 = Application.Properties.getValue("weatherFormat1") as String?;
        if (f1 != null && f1.find("x") != null) { return true; }
        var f2 = Application.Properties.getValue("weatherFormat2") as String?;
        return (f2 != null && f2.find("x") != null);
    }
}
