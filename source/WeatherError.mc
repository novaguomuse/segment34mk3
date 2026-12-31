import Toybox.Application;
import Toybox.Lang;

// Compact weather error codes shown on Line1/Line2 instead of blank or
// UNKNOWN. Last error is always logged to Storage (code/detail/time/
// count); weatherDebug setting adds detail to the line and println
// (simulator console / CIQ_LOG on sideload). Codes:
// E01 no OWM key, E02 no location, E03 bad key 401/403, E04 current
// fetch failed, E05 forecast failed, E06 parse/no condition in reply,
// E07 no stored data yet, E08 stale stored data, E09 tomorrow missing
// or wrong day, E10 Garmin native weather unavailable, E11 One Call
// cap with fallback failed, E12 sleep deferred, E13 Open-Meteo failed,
// E14 exception, E15 location override invalid.
(:background)
class WeatherError {
    static function label(code as Number) as String {
        var packed = "NOKEY|NOLOC|BADKEY|CUR|FCST|PARSE|NODATA|STALE|TMRW|GARMIN|CAP|SLEEP|OM|EXC|BADLOC";
        var start = 0;
        var seen = 1;
        for (var i = 0; i < packed.length(); i++) {
            if (packed.substring(i, i + 1).equals("|")) {
                if (seen == code) { return packed.substring(start, i); }
                seen++;
                start = i + 1;
            }
        }
        return packed.substring(start, packed.length());
    }

    static function display(code as Number, detail as Number) as String {
        var num = code.format("%02d");
        var line = detail == 0 ? "ERR E" + num + " " + label(code)
            : "E" + num + " " + label(code) + " " + detail.toString();
        return line;
    }

    static function set(code as Number, detail as Number) as Void {
        Application.Storage.setValue("wx_error_code", code);
        Application.Storage.setValue("wx_error", display(code, detail));
    }

    static function clear() as Void {
        Application.Storage.deleteValue("wx_error");
        Application.Storage.deleteValue("wx_error_code");
    }

}
