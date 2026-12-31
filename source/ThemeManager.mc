import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.UserProfile;

class ThemeManager {

    var colors as Array<Graphics.ColorType> = [];
    var infoMessage as String = "";

    hidden var _nightMode as Boolean? = null;
    hidden var _propColorOverride as String = "";
    hidden var _propColorOverride2 as String = "";

    // Sunrise/sunset event cached hourly. The cached event time is still
    // checked every minute, so night theme switches at the event rather
    // than up to an hour late. Location/settings changes invalidate it.
    hidden var _cachedNextSunEvent as Lang.Array = [];
    hidden var _cachedNextSunEventAt as Number = -1;
    hidden var _cachedSunLocationSignature as String = "";

    function initialize() {}

    function resetNightMode() as Void {
        _nightMode = null;
        _cachedNextSunEvent = [];
        _cachedNextSunEventAt = -1;
        _cachedSunLocationSignature = "";
    }

    function update(
        nightModeOverride as Number,
        propTheme as Number,
        propNightTheme as Number,
        propNightThemeActivation as Number,
        propColorOverride as String,
        propColorOverride2 as String,
        weatherCondition as StoredWeather or Null
    ) as Void {
        _propColorOverride = propColorOverride;
        _propColorOverride2 = propColorOverride2;

        var newNightMode = _getNightModeValue(propNightTheme, propTheme, propNightThemeActivation, weatherCondition);
        if(nightModeOverride == 0) { newNightMode = false; }
        if(nightModeOverride == 1) { newNightMode = true; }

        if(_nightMode != newNightMode) {
            if(newNightMode == true && propNightTheme != -1) {
                colors = _setColorTheme(propNightTheme);
            } else {
                colors = _setColorTheme(propTheme);
            }
            _nightMode = newNightMode;
        }
    }

    (:MIP)
    hidden function _setColorTheme(theme as Number) as Array<Graphics.ColorType> {
        //                        bg,       clock,    clockBg,  outline,  dataVal,  fieldBg,  fieldLbl, date,     dateDim,  notif,    stress,   bodybatt, moon
        if(theme == 0 ) { return [0x000000, 0xFFFF00, 0x005555, 0xFFFF00, 0xFFFFFF, 0x005555, 0x55AAAA, 0xFFFF00, 0xa98753, 0x00AAFF, 0xFFAA00, 0x00AAFF, 0xFFFFFF]; } // Yellow on turquoise MIP
        if(theme == 1 ) { return [0x000000, 0xFF55AA, 0x005555, 0xFF55AA, 0xFFFFFF, 0x005555, 0xAA55AA, 0xFFFFFF, 0xa95399, 0xFF55AA, 0xFF55AA, 0x00FFAA, 0xFFFFFF]; } // Hot pink MIP
        if(theme == 2 ) { return [0x000000, 0x00FFFF, 0x0055AA, 0x00FFFF, 0xFFFFFF, 0x0055AA, 0x55AAAA, 0x00FFFF, 0x5ca28f, 0x00AAFF, 0xFFAA00, 0x00AAFF, 0xFFFFFF]; } // Blueish green MIP
        if(theme == 3 ) { return [0x000000, 0x00FF00, 0x005500, 0x00FF00, 0xFFFFFF, 0x005500, 0x00AA55, 0x00FF00, 0x5ca28f, 0x00AAFF, 0xFFAA00, 0x00AAFF, 0xFFFFFF]; } // Very green MIP
        if(theme == 4 ) { return [0x000000, 0xFFFFFF, 0x005555, 0xFFFFFF, 0xFFFFFF, 0x005555, 0x55AAAA, 0xFFFFFF, 0x114a5a, 0xAAAAAA, 0xFFAA55, 0x55AAFF, 0xFFFFFF]; } // White on turquoise MIP
        if(theme == 5 ) { return [0x000000, 0xFF5500, 0x5500AA, 0xFF5500, 0xFFFFFF, 0x5500AA, 0xFFAAAA, 0xFFAAAA, 0xaa6e56, 0xFFFFFF, 0xFF5555, 0x00AAFF, 0xFFFFFF]; } // Peachy Orange MIP
        if(theme == 6 ) { return [0x000000, 0xFFFFFF, 0xAA0000, 0xFFFFFF, 0xFFFFFF, 0xAA0000, 0xFF0000, 0xFFFFFF, 0xAA0000, 0xFF0000, 0xAA0000, 0x00AAFF, 0xFFFFFF]; } // Red and White MIP
        if(theme == 7 ) { return [0x000000, 0xFFFFFF, 0x0055AA, 0xFFFFFF, 0xFFFFFF, 0x0055AA, 0x0055AA, 0xFFFFFF, 0x0055AA, 0x55AAFF, 0xFFAA00, 0x55AAFF, 0xFFFFFF]; } // White on Blue MIP
        if(theme == 8 ) { return [0x000000, 0xFFAA00, 0x005555, 0xFFAA00, 0xFFFFFF, 0x005555, 0x55AAAA, 0xFFAA55, 0x555555, 0x55AAAA, 0xFFAA00, 0x55AAAA, 0xFFFFFF]; } // Orange on Teal MIP
        if(theme == 9 ) { return [0x000000, 0xFFFFFF, 0xaa5500, 0xFFFFFF, 0xFFFFFF, 0xaa5500, 0xFF5500, 0xFFFFFF, 0xAA5500, 0x00AAFF, 0xFFAA00, 0x00AAFF, 0xFFFFFF]; } // White and Orange MIP
        if(theme == 10) { return [0x000000, 0x0055AA, 0x000055, 0x0055AA, 0xFFFFFF, 0x555555, 0x0055AA, 0xFFFFFF, 0x0055AA, 0x55AAFF, 0xFFAA00, 0x55AAFF, 0xFFFFFF]; } // Blue MIP
        if(theme == 11) { return [0x000000, 0xFFAA00, 0x555555, 0xFFAA00, 0xFFFFFF, 0x555555, 0xFFAA00, 0xFFFFFF, 0x555555, 0x55AAFF, 0xFFAA00, 0x55AAFF, 0xFFFFFF]; } // Orange MIP
        if(theme == 12) { return [0x000000, 0xFFFFFF, 0x555555, 0xFFFFFF, 0xFFFFFF, 0x555555, 0xFFFFFF, 0xFFFFFF, 0x555555, 0x55AAFF, 0xFFAA00, 0x55AAFF, 0xFFFFFF]; } // White on black MIP
        if(theme == 13) { return [0xFFFFFF, 0x000000, 0xAAAAAA, 0x000000, 0x000000, 0xAAAAAA, 0x000000, 0x000000, 0x555555, 0x000000, 0xFFAA00, 0x55AAFF, 0x555555]; } // Black on White MIP
        if(theme == 14) { return [0xFFFFFF, 0xAA0000, 0xAAAAAA, 0xAA0000, 0x000000, 0xAAAAAA, 0xAA0000, 0x000000, 0x555555, 0x000000, 0xFFAA00, 0x55AAFF, 0x555555]; } // Red on White MIP
        if(theme == 15) { return [0xFFFFFF, 0x0000AA, 0xAAAAAA, 0x0000AA, 0x000000, 0xAAAAAA, 0x0000AA, 0x000000, 0x555555, 0x000000, 0xFFAA00, 0x55AAFF, 0x555555]; } // Blue on White MIP
        if(theme == 16) { return [0xFFFFFF, 0x00AA00, 0xAAAAAA, 0x00AA00, 0x000000, 0xAAAAAA, 0x00AA00, 0x000000, 0x555555, 0x000000, 0xFFAA00, 0x55AAFF, 0x555555]; } // Green on White MIP
        if(theme == 17) { return [0xFFFFFF, 0xFF5500, 0xAAAAAA, 0xFF5500, 0x000000, 0xAAAAAA, 0x555555, 0x000000, 0x555555, 0x000000, 0xFF5500, 0x55AAFF, 0x555555]; } // Orange on White MIP
        if(theme == 18) { return [0x000000, 0xFF5500, 0x005500, 0xFF5500, 0x00FF00, 0x005500, 0xFF5500, 0x00FF00, 0x5ca28f, 0x55FF55, 0xFF5500, 0x00AAFF, 0xFFFFFF]; } // Green and Orange MIP
        if(theme == 19) { return [0x000000, 0xAAAA55, 0x005500, 0xAAAA55, 0x00FF00, 0x005500, 0xAAAA00, 0xAAAA55, 0x546a36, 0x00FF55, 0xAAAA55, 0x00FF00, 0xFFFFFF]; } // Green Camo MIP
        if(theme == 20) { return [0x000000, 0xFF0000, 0x555555, 0xFF0000, 0xFFFFFF, 0x555555, 0xFF0000, 0xFFFFFF, 0x555555, 0x55AAFF, 0xFF5555, 0x55AAFF, 0xFFFFFF]; } // Red on Black MIP
        if(theme == 21) { return [0xFFFFFF, 0xAA00FF, 0xAAAAAA, 0xAA00FF, 0x000000, 0xAAAAAA, 0xAA00FF, 0x000000, 0x555555, 0x000000, 0xFF5500, 0x55AAFF, 0x555555]; } // Purple on White MIP
        if(theme == 22) { return [0x000000, 0xAA00FF, 0x555555, 0xAA00FF, 0xFFFFFF, 0x555555, 0xAA00FF, 0xFFFFFF, 0x555555, 0x55AAFF, 0xFFAA00, 0x55AAFF, 0xFFFFFF]; } // Purple on black MIP
        if(theme == 23) { return [0x000000, 0xFFAA00, 0x555555, 0xFFAA00, 0xFFAA55, 0x555555, 0xFFAA00, 0xFFAA55, 0x555555, 0x55AAAA, 0xFFAA00, 0x55AAAA, 0xFFFFFF]; } // Amber MIP
        if(theme == 30) { return _parseThemeString(_propColorOverride); }
        if(theme == 31) { return _parseThemeString(_propColorOverride2); }
        infoMessage = "THEME ERROR";
        return [0xff0000, 0x00ff00, 0x0000ff, 0x550000, 0x005500, 0x000055, 0xff00ff, 0x00ffff, 0xffff00, 0x005555, 0x550055, 0x555500, 0xffffff]; // error case
    }

    // AMOLED palettes live in the THEMES_AMOLED string resource (24 themes x
    // 13 colors x 6 hex digits) instead of array literals: bytecode counts
    // against the watch-face memory limit, resources load on demand.
    (:AMOLED)
    hidden function _setColorTheme(theme as Number) as Array<Graphics.ColorType> {
        if(theme == 30) { return _parseThemeString(_propColorOverride); }
        if(theme == 31) { return _parseThemeString(_propColorOverride2); }
        if(theme < 0 or theme > 23) {
            infoMessage = "THEME ERROR";
            return [0xff0000, 0x00ff00, 0x0000ff, 0xff00ff, 0x00ffff, 0xffff00, 0x550000, 0x005500, 0x000055, 0x005555, 0x550055, 0x555500, 0xffffff];
        }
        var packed = Application.loadResource(Rez.Strings.THEMES_AMOLED) as String;
        var ret = [] as Array<Graphics.ColorType>;
        var base = theme * 78;
        for(var i = 0; i < 13; i++) {
            ret.add(packed.substring(base + i * 6, base + i * 6 + 6).toNumberWithBase(16) as Graphics.ColorType);
        }
        return ret;
    }

    hidden function _parseThemeString(override as String) as Array<Graphics.ColorType> {
        // Accept "#rrggbb ..." (103 chars, user-entered) and
        // "rrggbb ..." (90 chars, baked beta default: alphaNumeric
        // settings validation may reject '#' on save).
        if(override == null or override.length() < 90) { return _setColorTheme(-1); }
        var hash = override.substring(0, 1).equals("#");
        if(hash and override.length() < 103) { return _setColorTheme(-1); }
        var step = hash ? 8 : 7;
        var off = hash ? 1 : 0;
        var ret = [] as Array<Graphics.ColorType>;
        for(var i=0; i + off + 6 <= override.length(); i += step) {
            var color_str = override.substring(i+off, i+off+6);
            if(color_str == null) { return _setColorTheme(-1); }
            var color = color_str.toNumberWithBase(16);
            if(color == null or color < 0 or color > 16777215) {
                return _setColorTheme(-1);
            }
            ret.add(color as Graphics.ColorType);
        }

        if(ret.size() != 13) {
            return _setColorTheme(-1);
        }

        return ret;
    }

    hidden function _getNightModeValue(
        propNightTheme as Number,
        propTheme as Number,
        propNightThemeActivation as Number,
        weatherCondition as StoredWeather or Null
    ) as Boolean {
        if (propNightTheme == -1 || propNightTheme == propTheme) {
            return false;
        }

        var now = Time.now(); // Moment
        var todayMidnight = Time.today(); // Moment
        var nowAsTimeSinceMidnight = now.subtract(todayMidnight) as Duration; // Duration

        if(propNightThemeActivation == 0 or propNightThemeActivation == 1) {
            var profile = UserProfile.getProfile();
            var wakeTime = profile.wakeTime;
            var sleepTime = profile.sleepTime;

            if (wakeTime == null || sleepTime == null) {
                return false;
            }

            if(propNightThemeActivation == 1) {
                // Start two hours before sleep time
                sleepTime = new Time.Duration((sleepTime.value() - 7200 + 86400) % 86400);
            }

            if(sleepTime.greaterThan(wakeTime)) {
                return (nowAsTimeSinceMidnight.greaterThan(sleepTime) || nowAsTimeSinceMidnight.lessThan(wakeTime));
            } else {
                return (nowAsTimeSinceMidnight.greaterThan(sleepTime) and nowAsTimeSinceMidnight.lessThan(wakeTime));
            }
        }

        // From Sunset to Sunrise
        if(weatherCondition != null) {
            var signature = "";
            if (weatherCondition.observationLocationPosition != null) {
                var degrees = weatherCondition.observationLocationPosition.toDegrees();
                signature = RefreshPolicy.locationSignature(
                    (degrees[0] as Numeric).toFloat(),
                    (degrees[1] as Numeric).toFloat());
            }
            var nowEpoch = now.value();
            var eventPassed = _cachedNextSunEvent.size() == 2
                && (_cachedNextSunEvent[0] as Time.Moment).value() <= nowEpoch;
            if (!signature.equals(_cachedSunLocationSignature)
                    || eventPassed
                    || RefreshPolicy.isDue(_cachedNextSunEventAt, nowEpoch, 3600)) {
                _cachedSunLocationSignature = signature;
                _cachedNextSunEventAt = nowEpoch;
                _cachedNextSunEvent = getNextSunEvent(weatherCondition);
            }
            if(_cachedNextSunEvent.size() == 2) {
                return _cachedNextSunEvent[1] as Boolean;
            }
        } else {
            _cachedNextSunEvent = [];
            _cachedNextSunEventAt = -1;
            _cachedSunLocationSignature = "";
        }

        return false;
    }

}
