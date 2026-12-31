import Toybox.Application;
import Toybox.Lang;

(:background)
class RainForecast {
    static const THRESHOLD = 50;

    hidden var _startWet as Boolean? = null;
    hidden var _stateWet as Boolean? = null;
    hidden var _lastT as Number = 0;
    hidden var _transitions as Array = [] as Array;

    function initialize() {}

    // feed(t, pop) -> true once a first transition is known.
    // Callers should keep feeding: up to 8 transitions are stored as
    // [kind, at, pop, kind2, at2, pop2, ...] so Line2 still has the
    // next dry/rain suffix after the first transition time passes.
    function feed(t as Number, pop as Number) as Boolean {
        if (_startWet == null) {
            _startWet = (pop >= THRESHOLD);
            _stateWet = _startWet;
            _lastT = t;
            return false;
        }
        if (t <= _lastT) { return _transitions.size() > 0; }
        _lastT = t;
        var wet = (pop >= THRESHOLD);
        if (wet != (_stateWet as Boolean)) {
            if (_transitions.size() < 24) {
                _transitions.add(wet ? 0 : 1);
                _transitions.add(t);
                _transitions.add(pop);
            }
            _stateWet = wet;
        }
        return _transitions.size() > 0;
    }

    function result() as Array? { return resultWithSlot(10800); }

    // [kind, at, chance, ...]; kind 2/3 if never decided
    function resultWithSlot(slotSec as Number) as Array? {
        if (_transitions.size() > 0) { return _transitions; }
        if (_startWet == null) { return null; }
        // _lastT is the start of the last 3h slot fed; coverage runs to
        // its end, so an undecided 8-entry (24h) forecast reports 1D+.
        return [(_startWet as Boolean) ? 3 : 2, _lastT + slotSec, 0];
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

    // [tomorrowLocalMidnight, wake-1h, sleepStart] epoch seconds tomorrow.
    static function tomorrowWindowForSchedule(now as Number, tzOffsetSec as Number,
            sleepSec as Number, wakeSec as Number) as Array {
        var localNow = now + tzOffsetSec;
        var localMidnight = (localNow / 86400) * 86400;
        var dayStart = localMidnight - tzOffsetSec + 86400;
        if (sleepSec < 0 || wakeSec < 0 || sleepSec >= 86400
                || wakeSec >= 86400 || sleepSec == wakeSec) {
            return [dayStart, dayStart + 5 * 3600, dayStart + 22 * 3600];
        }
        var start = dayStart + wakeSec - 3600;
        if (start < dayStart) { start = dayStart; }
        var end = dayStart + sleepSec;
        if (end <= start) { end = dayStart + 86400; }
        if (end > dayStart + 86400) { end = dayStart + 86400; }
        return [dayStart, start, end];
    }

    // Derive tomorrow from OWM 3-hour forecast entries. No extra request.
    // Returns [dayStart, 0, 0, maxPop, rainStart, condition, rainEnd] or null.
    static function tomorrowFromEntries(entries as Array, now as Number,
            tzOffsetSec as Number) as Array? {
        return tomorrowFromEntriesInWindow(entries, tomorrowWindow(now, tzOffsetSec));
    }

    static function tomorrowFromEntriesInWindow(entries as Array,
            window as Array) as Array? {
        var dayStart = window[0] as Number;
        var start = window[1] as Number;
        var end = window[2] as Number;
        var maxPop = 0;
        var rainStart = 0;
        var rainEnd = 0;
        var condition = 53;
        var found = false;
        var firstT = 0;
        var lastT = 0;
        for (var i = 0; i < entries.size(); i++) {
            // Entries are dictionaries, or compact arrays
            // [time, wet, pop, condition, temp] after the first 8
            // One Call hours (background memory, Dec 31 E09).
            var raw = entries[i];
            var time = 0;
            var pop = 0;
            var wet = false;
            var cond = null as Number?;
            if (raw instanceof Array) {
                var a = raw as Array;
                if (a.size() < 5) { continue; }
                time = a[0] as Number;
                wet = (a[1] as Number) == 1;
                pop = a[2] as Number;
                cond = a[3] as Number;
            } else {
                var e = raw as Dictionary;
                var t = e.get("forecastTime");
                if (t == null) { continue; }
                time = t as Number;
                if (e.get("precipitationChance") != null) {
                    pop = e.get("precipitationChance") as Number;
                }
                wet = pop >= THRESHOLD;
                if (e.get("wet") != null && (e.get("wet") as Number) == 1) { wet = true; }
                if (e.get("owmConditionId") != null) {
                    var oid = e.get("owmConditionId") as Number;
                    if (oid >= 200 && oid < 700) { wet = true; }
                }
                if (e.get("precipitationAmount") != null
                        && (e.get("precipitationAmount") as Float) > 0.0f) { wet = true; }
                if (e.get("condition") != null) {
                    cond = e.get("condition") as Number;
                }
            }
            if (time < start || time >= end) { continue; }
            if (!found || time < firstT) { firstT = time; }
            if (time > lastT) { lastT = time; }
            found = true;
            if (pop >= THRESHOLD) { wet = true; }
            if (pop > maxPop || (maxPop == 0 && condition == 53)) {
                if (pop > maxPop) { maxPop = pop; }
                if (cond != null) { condition = cond as Number; }
            }
            if (rainStart == 0 && wet) { rainStart = time; }
            if (rainStart > 0 && rainEnd == 0 && time > rainStart && !wet) {
                rainEnd = time;
            }
        }
        if (!found) { return null; }
        // Partial coverage is not fresh tomorrow: require slots near
        // both window edges (3h fallback quantization tolerance).
        if (firstT > start + 10800 || lastT < end - 10800) { return null; }
        return [dayStart, 0, 0, maxPop, rainStart, condition, rainEnd];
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
        var f1 = Application.Properties.getValue("weatherFormat1V3") as String?;
        if (f1 != null && f1.find("x") != null) { return true; }
        var f2 = Application.Properties.getValue("weatherFormat2V3") as String?;
        return (f2 != null && f2.find("x") != null);
    }
}
