// Weather display formatting helpers.
// The View holds one instance and calls update() after every weather/property refresh.
import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Weather;

class WeatherDisplayHelper {
    hidden var _w as StoredWeather or Null = null;
    hidden var _wxError as String or Null = null;
    hidden var _tempUnit as String = "C";
    hidden var _showTempUnit as Boolean = true;
    hidden var _windUnit as Number = 0;
    hidden var _precipAmountUnit as Number = 0;
    hidden var _is24H as Boolean = false;
    hidden var _hourFormat as Number = 0;

    // Cached weather condition string (reloaded when the condition or the watch language changes)
    hidden var _cachedConditionStr as String? = null;
    hidden var _cachedConditionIdx as Number = -1;
    hidden var _cachedLanguage as Number = -1;
    hidden var _rain as Array? = null;

    // Cached sunrise/sunset formatted strings (invalidated by update(), which runs once per minute)
    hidden var _cachedSunriseStr as String? = null;
    hidden var _cachedSunsetStr as String? = null;

    hidden var _maxUvNext8h as String? = null;
    hidden var _cachedWeatherStr1 as String? = null;
    hidden var _cachedWeatherStr2 as String? = null;
    hidden var _cachedSmartWeatherStr as String? = null;
    hidden var _cachedTomorrowWeatherStr as String? = null;

    function initialize() {}

    function update(
        w as StoredWeather or Null,
        wxError as String or Null,
        tempUnit as String,
        showTempUnit as Boolean,
        windUnit as Number,
        precipAmountUnit as Number,
        is24H as Boolean,
        hourFormat as Number
    ) as Void {
        _w = w;
        _wxError = wxError;
        _tempUnit = tempUnit;
        _showTempUnit = showTempUnit;
        _windUnit = windUnit;
        _precipAmountUnit = precipAmountUnit;
        _is24H = is24H;
        _hourFormat = hourFormat;
        var language = System.getDeviceSettings().systemLanguage as Number;
        if (language != _cachedLanguage) {
            _cachedLanguage = language;
            _cachedConditionIdx = -1;
        }
        _cachedSunriseStr = null;
        _cachedSunsetStr = null;
        _maxUvNext8h = null;
        _cachedWeatherStr1 = null;
        _cachedWeatherStr2 = null;
        _cachedSmartWeatherStr = null;
        _cachedTomorrowWeatherStr = null;
        _rain = Application.Storage.getValue("rain_forecast") as Array?;
    }

    function getTempUnit(propTempUnit as Number) as String {
        var temp_unit_setting = System.getDeviceSettings().temperatureUnits;
        if ((temp_unit_setting == System.UNIT_METRIC and propTempUnit == 0) or propTempUnit == 1) {
            return "C";
        } else {
            return "F";
        }
    }

    function getCityName() as String {
        if (_w == null || (_w as StoredWeather).cityName == null) { return ""; }
        return (_w as StoredWeather).cityName.toUpper();
    }

    function getWeatherCondition() as String {
        if (_wxError != null) { return _wxError as String; }
        if (_w == null || (_w as StoredWeather).condition == null) { return ""; }
        var idx = (_w as StoredWeather).condition.toNumber();
        if (idx < 0 || idx >= 54) { idx = 53; }
        if (idx == _cachedConditionIdx && _cachedConditionStr != null) {
            return _cachedConditionStr as String;
        }
        var weatherStrings = [
            Rez.Strings.WEATHER_0,  Rez.Strings.WEATHER_1,  Rez.Strings.WEATHER_2,  Rez.Strings.WEATHER_3,
            Rez.Strings.WEATHER_4,  Rez.Strings.WEATHER_5,  Rez.Strings.WEATHER_6,  Rez.Strings.WEATHER_7,
            Rez.Strings.WEATHER_8,  Rez.Strings.WEATHER_9,  Rez.Strings.WEATHER_10, Rez.Strings.WEATHER_11,
            Rez.Strings.WEATHER_12, Rez.Strings.WEATHER_13, Rez.Strings.WEATHER_14, Rez.Strings.WEATHER_15,
            Rez.Strings.WEATHER_16, Rez.Strings.WEATHER_17, Rez.Strings.WEATHER_18, Rez.Strings.WEATHER_19,
            Rez.Strings.WEATHER_20, Rez.Strings.WEATHER_21, Rez.Strings.WEATHER_22, Rez.Strings.WEATHER_23,
            Rez.Strings.WEATHER_24, Rez.Strings.WEATHER_25, Rez.Strings.WEATHER_26, Rez.Strings.WEATHER_27,
            Rez.Strings.WEATHER_28, Rez.Strings.WEATHER_29, Rez.Strings.WEATHER_30, Rez.Strings.WEATHER_31,
            Rez.Strings.WEATHER_32, Rez.Strings.WEATHER_33, Rez.Strings.WEATHER_34, Rez.Strings.WEATHER_35,
            Rez.Strings.WEATHER_36, Rez.Strings.WEATHER_37, Rez.Strings.WEATHER_38, Rez.Strings.WEATHER_39,
            Rez.Strings.WEATHER_40, Rez.Strings.WEATHER_41, Rez.Strings.WEATHER_42, Rez.Strings.WEATHER_43,
            Rez.Strings.WEATHER_44, Rez.Strings.WEATHER_45, Rez.Strings.WEATHER_46, Rez.Strings.WEATHER_47,
            Rez.Strings.WEATHER_48, Rez.Strings.WEATHER_49, Rez.Strings.WEATHER_50, Rez.Strings.WEATHER_51,
            Rez.Strings.WEATHER_52, Rez.Strings.WEATHER_53
        ];
        _cachedConditionIdx = idx;
        _cachedConditionStr = Application.loadResource(weatherStrings[idx]) as String;
        return _cachedConditionStr as String;
    }

    function getWeatherConditionShort() as String {
        if (_wxError != null) { return _wxError as String; }
        if (_w == null || (_w as StoredWeather).condition == null) { return ""; }
        return conditionShort((_w as StoredWeather).condition.toNumber());
    }

    // Packed table (54 entries) instead of 54 string literals + array:
    // bytecode counts against the watch-face memory limit.
    static function conditionShort(idx as Number) as String {
        if (idx < 0 || idx >= 54) { idx = 53; }
        var packed = "CLEAR|CLOUDY|CLOUDY|RAIN|SNOW|WINDY|THUNDER|WINTRY|FOG|HAZY|HAIL|SHOWERS|THUNDER|UNKNOWN|RAIN|HVY RAIN|SNOW|HVY SNOW|RAIN SNOW|RAIN SNOW|CLOUDY|RAIN SNOW|CLEAR|CLEAR|SHOWERS|SHOWERS|SHOWERS|(SHOWERS)|(THUNDER)|MIST|DUST|DRIZZLE|TORNADO|SMOKE|ICE|SAND|SQUALL|SANDSTORM|VOLC ASH|HAZE|FAIR|HURRICANE|TROP STORM|(SNOW)|(RAIN SNOW)|(RAIN)|(SNOW)|(RAIN SNOW)|FLURRIES|FRZ RAIN|SLEET|ICE SNOW|CLOUDY|UNKNOWN";
        var start = 0;
        var seen = 0;
        for (var i = 0; i < packed.length(); i++) {
            if (packed.substring(i, i + 1).equals("|")) {
                if (seen == idx) { return packed.substring(start, i); }
                seen++;
                start = i + 1;
            }
        }
        return packed.substring(start, packed.length());
    }

    function getTemperature() as String {
        if (_w != null and (_w as StoredWeather).temperature != null) {
            var temp_val = (_w as StoredWeather).temperature;
            return formatTemperature(convertTemperature(temp_val, _tempUnit), _showTempUnit, _tempUnit);
        }
        return "";
    }

    function getWind() as String {
        var bearing = "";
        var windspeed = "";
        if (_w != null and (_w as StoredWeather).windSpeed != null) {
            windspeed = formatWindSpeed((_w as StoredWeather).windSpeed as Float, _windUnit);
        }
        if (_w != null and (_w as StoredWeather).windBearing != null) {
            bearing = ((Math.round(((_w as StoredWeather).windBearing.toFloat() + 180) / 45.0).toNumber() % 8) + 97).toChar().toString();
        }
        return bearing + windspeed;
    }

    function getWindGust() as String {
        if (_w == null) { return ""; }
        var gust_mps = (_w as StoredWeather).windGust;
        if (gust_mps == null) { return ""; }
        return formatWindSpeed(gust_mps as Float, _windUnit);
    }

    function getPrecipAmount() as String {
        if (_w == null) { return ""; }
        var mm_h = (_w as StoredWeather).precipitationAmount;
        if (mm_h == null) { return ""; }
        var useMetric = (_precipAmountUnit == 1) ||
            (_precipAmountUnit == 0 && System.getDeviceSettings().distanceUnits == System.UNIT_METRIC);
        if (useMetric) {
            return (mm_h as Float).format("%.1f");
        } else {
            return ((mm_h as Float) * 0.03937f).format("%.2f");
        }
    }

    function getObservationTime() as String {
        if (_w == null) { return ""; }
        var ts = (_w as StoredWeather).observationTimestamp;
        if (ts == null) { return ""; }
        var info = Time.Gregorian.info(new Time.Moment(ts as Number), Time.FORMAT_SHORT);
        var h = formatHour(info.hour, _is24H, _hourFormat);
        return h.format("%02d") + ":" + info.min.format("%02d");
    }

    function getFeelsLike() as String {
        if (_w != null and (_w as StoredWeather).feelsLikeTemperature != null) {
            return formatTemperature(convertTemperature((_w as StoredWeather).feelsLikeTemperature, _tempUnit), _showTempUnit, _tempUnit);
        }
        return "";
    }

    function getHumidity() as String {
        var ret = "";
        if (_w != null and (_w as StoredWeather).relativeHumidity != null) {
            ret = (_w as StoredWeather).relativeHumidity.format("%d") + "%";
        }
        return ret;
    }

    function getUVIndex() as String {
        var ret = "";
        if (_w != null and (_w as StoredWeather).uvIndex != null) {
            ret = Math.round((_w as StoredWeather).uvIndex).toNumber().format("%d");
        }
        return ret;
    }

    // Max UV index over the next 8 hours from hourly_forecast in Application.Storage.
    // Window matches getPrecipitationDataArray: -3600 <= secsAhead < 8*3600.
    // Static so it can be exercised by unit tests and reused outside the helper.
    static function maxUvIndexNext8h(hf_data as Array?, nowEpoch as Number) as Lang.Float or Null {
        if (hf_data == null || hf_data.size() == 0) { return null; }
        var maxUv = null as Lang.Float?;
        for (var i = 0; i < hf_data.size(); i++) {
            var entry = hf_data[i] as Dictionary?;
            if (entry == null) { continue; }
            var ft = entry.get("forecastTime");
            if (ft == null) { continue; }
            var secsAhead = (ft as Number) - nowEpoch;
            if (secsAhead < -3600 or secsAhead >= 8 * 3600) { continue; }
            var uv = entry.get("uvIndex");
            if (uv == null) { continue; }
            var uvF = uv as Float;
            if (maxUv == null or uvF > (maxUv as Float)) {
                maxUv = uvF;
            }
        }
        return maxUv;
    }

    // String wrapper for ValueResolver and the weather-format token 'm'.
    public function getMaxUvIndexNext8h() as String {
        if (_maxUvNext8h == null) {
            var hf_data = Application.Storage.getValue("hourly_forecast") as Array?;
            var maxUv = maxUvIndexNext8h(hf_data, Time.now().value());
            _maxUvNext8h = (maxUv != null) ? Math.round(maxUv as Float).toNumber().format("%d") : "";
        }
        return _maxUvNext8h as String;
    }

    function getHighLow() as String {
        var ret = "";
        if (_w != null) {
            if ((_w as StoredWeather).highTemperature != null and (_w as StoredWeather).lowTemperature != null) {
                var high = convertTemperature((_w as StoredWeather).highTemperature, _tempUnit);
                var low  = convertTemperature((_w as StoredWeather).lowTemperature,  _tempUnit);
                ret = formatTemperature(high, _showTempUnit, _tempUnit) + "/" + formatTemperature(low, _showTempUnit, _tempUnit);
            }
        }
        return ret;
    }

    function getPrecip() as String {
        var ret = "";
        if (_w != null and (_w as StoredWeather).precipitationChance != null) {
            ret = (_w as StoredWeather).precipitationChance.format("%d") + "%";
        }
        return ret;
    }

    static function formatRainForecast(r as Array?, now as Number) as String {
        if (r == null || r.size() < 3) { return ""; }
        // Stored transitions are triples; use first future decided one.
        var kind = -1; var at = 0; var pop = 0;
        for (var i = 0; i + 2 < r.size(); i += 3) {
            var k = r[i] as Number; var t = r[i + 1] as Number;
            if ((k == 0 || k == 1) && t > now) {
                kind = k; at = t; pop = r[i + 2] as Number; break;
            }
        }
        if (kind < 0) {
            kind = r[0] as Number; at = r[1] as Number; pop = r[2] as Number;
            if (kind != 2 && kind != 3) { return ""; }
        }
        var diff = at - now;
        if (diff <= 0) { return ""; }
        if (kind == 2 || kind == 3) {
            var days = diff / 86400;
            if (days < 1) { return ""; }
            return ((kind == 2) ? "DRY " : "RAIN ") + days.toString() + "D+";
        }
        var dur = "";
        if (diff < 3600) {
            var mins = (diff + 30) / 60;
            if (mins < 1) { mins = 1; }
            dur = mins.toString() + "M";
        } else if (diff < 86400) {
            var hrs = (diff + 1800) / 3600;
            dur = hrs >= 24 ? "1D" : hrs.toString() + "H";
        } else {
            dur = (diff / 86400).toString() + "D";
        }
        if (kind == 0) { return pop.toString() + "% IN " + dur; }
        return "DRY IN " + dur;
    }

    // Smart weather line (field type 77), Line 2 budget 17 chars:
    // abbreviated condition always (never long name), plus next
    // precipitation transition within 48h. Missing transition second
    // part is compact error code (stored root, else E05 forecast);
    // legit no-transition forecast kind 2/3 is condition only.
    hidden function rootError() as String {
        if (_wxError != null) { return _wxError as String; }
        var c = Application.Storage.getValue("wx_error_code");
        if (c instanceof Number) { return WeatherError.display(c as Number, 0); }
        return WeatherError.display(
            Application.Storage.getValue("current_conditions") == null
                ? 7 : 8, 0);
    }

    function getSmartWeatherLine() as String {
        if (_cachedSmartWeatherStr != null) { return _cachedSmartWeatherStr as String; }
        var owmId = (_w != null) ? (_w as StoredWeather).owmConditionId : null;
        var condIdx = (_w != null && (_w as StoredWeather).condition != null)
            ? (_w as StoredWeather).condition.toNumber() : 53;
        var wet = -1;
        if (_w != null) {
            var sw = _w as StoredWeather;
            if (sw.wet != null && (sw.wet as Number) == 1) { wet = 1; }
            else if (sw.precipitationAmount != null
                    && (sw.precipitationAmount as Float) > 0.0f) { wet = 1; }
            else if (owmId != null) {
                wet = ((owmId as Number) >= 200 && (owmId as Number) < 700) ? 1 : 0;
            } else if (sw.wet != null) { wet = 0; }
            else if (isWetConditionIndex(condIdx)) { wet = 1; }
            else if (condIdx != 53) { wet = 0; }
        }
        var errCode = Application.Storage.getValue("wx_error_code");
        var line = formatSmartWeatherLineWet(owmId, condIdx, _rain,
            Time.now().value(), wet,
            errCode instanceof Number ? errCode as Number : 0);
        // Cached usable line beats transient error override.
        // No usable condition: compact root-cause code, never UNKNOWN.
        if (line.find("UNKNOWN") == 0) {
            _cachedSmartWeatherStr = rootError();
        } else {
            _cachedSmartWeatherStr = line;
        }
        return _cachedSmartWeatherStr as String;
    }

    static function isWetConditionIndex(idx as Number) as Boolean {
        if (idx < 0 || idx > 51) { return false; }
        return ((4222144098589912l >> idx) & 1l) == 1l;
    }

    static function formatSmartWeatherLine(
        owmId as Number?, condIdx as Number, rain as Array?, now as Number) as String {
        var wet = -1;
        if (owmId != null) {
            wet = ((owmId as Number) >= 200 && (owmId as Number) < 700) ? 1 : 0;
        } else if (isWetConditionIndex(condIdx)) { wet = 1; }
        else if (condIdx != 53) { wet = 0; }
        return formatSmartWeatherLineWet(owmId, condIdx, rain, now, wet, 0);
    }

    static function formatSmartWeatherLineWet(
        owmId as Number?, condIdx as Number, rain as Array?, now as Number,
        currentWet as Number, errorCode as Number) as String {
        var suffix = "";
        var legitNoTransition = false;
        if (rain != null && rain.size() >= 3) {
            // Choose first future transition matching current state:
            // wet condition needs dry kind1, dry condition rain kind0.
            // Skips past/wrong-kind triples left from before rain started.
            var wantKind = currentWet < 0 ? -1 : (currentWet == 1 ? 1 : 0);
            var kind = -1; var diff = 0;
            for (var i = 0; i + 2 < rain.size(); i += 3) {
                if (!(rain[i] instanceof Number)
                        || !(rain[i + 1] instanceof Number)) { continue; }
                var k = rain[i] as Number;
                var d = (rain[i + 1] as Number) - now;
                if ((k == 0 || k == 1) && d > 0 && d <= 48 * 3600
                        && (wantKind < 0 || k == wantKind)
                        && (kind < 0 || d < diff)) {
                    kind = k; diff = d;
                }
                // Forecast succeeded, no flip in coverage (kind 2 dry /
                // 3 wet) or matching flip beyond 48h display horizon:
                // not an error, unless stored root error overrides.
                if (d > 0 && ((k == 2 && currentWet != 1)
                        || (k == 3 && currentWet != 0)
                        || ((k == 0 || k == 1) && d > 48 * 3600
                            && (wantKind < 0 || k == wantKind)))) {
                    legitNoTransition = true;
                }
            }
            if (kind >= 0 && diff <= 48 * 3600) {
                var dur = "";
                if (diff <= 7200) {
                    var mins = (diff + 30) / 60;
                    if (mins < 1) { mins = 1; }
                    dur = mins.toString() + "M";
                } else {
                    dur = ((diff + 1800) / 3600).toString() + "H";
                }
                suffix = ((kind == 1) ? " DRY " : " RAIN ") + dur;
            }
        }
        if (suffix.length() == 0
                && (errorCode != 0 || !legitNoTransition)) {
            var code = (errorCode >= 1 && errorCode <= 15) ? errorCode : 5;
            suffix = " E" + code.format("%02d");
        }
        var name = conditionName(owmId, condIdx, true);
        if (name.length() + suffix.length() > 17) {
            name = capShortName(name);
        }
        var line = name + suffix;
        if (line.length() > 17) { line = line.substring(0, 17); }
        return line;
    }

    // Keep minute suffix inside 17 cap without truncating duration.
    static function capShortName(name as String) as String {
        if (name.equals("MOD RAIN") || name.equals("HVY RAIN")) { return "RAIN"; }
        if (name.equals("LT SNOW") || name.equals("HVY SNOW")) { return "SNOW"; }
        if (name.equals("FRZ RAIN")) { return "FRZ"; }
        if (name.equals("SCAT CLD")) { return "SCAT"; }
        if (name.equals("BRKN CLD")) { return "BRKN"; }
        if (name.equals("FEW CLDS")) { return "FEW"; }
        if (name.equals("OVERCAST")) { return "OVRCST"; }
        if (name.length() > 7) { return name.substring(0, 7); }
        return name;
    }

    // Dynamic condition names: abbreviated always, never long form.
    // OWM id preferred (moderate/overcast detail), Garmin index fallback.
    static function conditionName(owmId as Number?, condIdx as Number, shortForm as Boolean) as String {
        if (owmId != null) {
            var id = owmId as Number;
            if (id >= 200 && id < 300) { return "THUNDER"; }
            if (id >= 300 && id < 400) { return "DRIZZLE"; }
            if (id == 500) { return "LT RAIN"; }
            if (id == 501) { return "MOD RAIN"; }
            if (id >= 502 && id <= 504) { return "HVY RAIN"; }
            if (id == 511) { return "FRZ RAIN"; }
            if (id >= 520 && id < 600) { return "SHOWERS"; }
            if (id == 600 || id == 620) { return "LT SNOW"; }
            if (id == 602 || id == 622) { return "HVY SNOW"; }
            if (id >= 600 && id < 700) { return "SNOW"; }
            if (id == 701) { return "MIST"; }
            if (id == 711) { return "SMOKE"; }
            if (id == 721) { return "HAZE"; }
            if (id == 741) { return "FOG"; }
            if (id >= 700 && id < 800) { return "FOG"; }
            if (id == 800) { return "CLEAR"; }
            if (id == 801) { return "FEW CLDS"; }
            if (id == 802) { return "SCAT CLD"; }
            if (id == 803) { return "BRKN CLD"; }
            if (id == 804) { return "OVERCAST"; }
        }
        if (condIdx >= 24) {
            // Rare indices: compact mapping, no big arrays (OOM guard).
            if (condIdx <= 27) { return "SHOWERS"; }
            if (condIdx == 28) { return "CH THUNDER"; }
            if (condIdx == 29) { return "MIST"; }
            if (condIdx == 31) { return "DRIZZLE"; }
            if (condIdx == 34) { return "ICE"; }
            if (condIdx == 39) { return "HAZE"; }
            if (condIdx == 48) { return "FLURRIES"; }
            if (condIdx == 49) { return "FRZ RAIN"; }
            if (condIdx == 50) { return "SLEET"; }
            if (condIdx == 51) { return "ICE SNOW"; }
            if (condIdx == 52) { return "THIN CLDS"; }
            return "UNKNOWN";
        }
        if (condIdx < 0) { return "UNKNOWN"; }
        var packed = "CLEAR|PTLY CLDY|MSTLY CLDY|RAIN|SNOW|WINDY|THUNDER|WINTRY|FOG|HAZY|HAIL|SHOWERS|THUNDER|UNKNOWN|LT RAIN|HVY RAIN|LT SNOW|HVY SNOW|RAIN SNOW|RAIN SNOW|OVERCAST|RAIN SNOW|PTLY CLEAR|MSTLY CLEAR";
        var start = 0;
        var seen = 0;
        for (var i = 0; i < packed.length(); i++) {
            if (packed.substring(i, i + 1).equals("|")) {
                if (seen == condIdx) { return packed.substring(start, i); }
                seen++;
                start = i + 1;
            }
        }
        return packed.substring(start, packed.length());
    }

    // Smart weather tomorrow (field 79), Line 1 budget 15 chars:
    // TMRW RAIN 5-9AM / TMRW RAIN 7PM, else TMRW + condition.
    function getTomorrowWeatherLine() as String {
        if (_cachedTomorrowWeatherStr != null) { return _cachedTomorrowWeatherStr as String; }
        var stored = Application.Storage.getValue("tomorrow_weather") as Array?;
        var tzOffset = System.getClockTime().timeZoneOffset;
        var window = RainForecast.tomorrowWindow(Time.now().value(), tzOffset);
        var line = formatTomorrowWeatherLine(
            stored, window[0] as Number, tzOffset);
        if (line.length() == 0) {
            var root = rootError();
            if (root.find("E07") != null || root.find("E08") != null) {
                // Tomorrow missing after a forecast fallback: show
                // the preserved One Call failure detail, e.g.
                // E09 FCST -403, instead of bare E09.
                var diag = Application.Storage.getValue("wx_fcst_diag");
                line = diag instanceof Number && (diag as Number) != 0
                    ? "E09 FCST " + (diag as Number).toString()
                    : WeatherError.display(9, 0);
            } else {
                line = root;
            }
        }
        _cachedTomorrowWeatherStr = line;
        return _cachedTomorrowWeatherStr as String;
    }

    static function hourLabel(epoch as Number, tzOffsetSec as Number) as String {
        var localHour = ((epoch + tzOffsetSec) % 86400) / 3600;
        var suffix = (localHour < 12) ? "AM" : "PM";
        var hour12 = localHour % 12;
        if (hour12 == 0) { hour12 = 12; }
        return hour12.toString() + suffix;
    }

    static function formatTomorrowWeatherLine(
        stored as Array?, expectedDayStart as Number, tzOffsetSec as Number) as String {
        if (stored == null || stored.size() < 6) { return ""; }
        if (!(stored[0] instanceof Number) || !(stored[4] instanceof Number)
                || !(stored[5] instanceof Number)) { return ""; }
        if ((stored[0] as Number) != expectedDayStart) { return ""; }
        var rainStart = stored[4] as Number;
        if (rainStart != 0 && (rainStart < expectedDayStart
                || rainStart >= expectedDayStart + 2 * 86400)) { rainStart = 0; }
        if (rainStart > 0) {
            var startLabel = hourLabel(rainStart, tzOffsetSec);
            var rainEnd = (stored.size() > 6 && stored[6] instanceof Number) ? stored[6] as Number : 0;
            if (rainEnd > rainStart) {
                var endLabel = hourLabel(rainEnd, tzOffsetSec);
                // Same AM/PM: TMRW RAIN 5-9AM (15). Cross/no fit: start only.
                if (startLabel.substring(startLabel.length() - 2, startLabel.length())
                        .equals(endLabel.substring(endLabel.length() - 2, endLabel.length()))) {
                    var range = "TMRW RAIN " + startLabel.substring(0, startLabel.length() - 2)
                        + "-" + endLabel;
                    if (range.length() <= 15) { return range; }
                }
            }
            return "TMRW RAIN " + startLabel;
        }
        var name = conditionName(null, stored[5] as Number, true);
        var line = "TMRW " + name;
        if (line.length() > 15) { line = line.substring(0, 15); }
        return line;
    }

    function getWeatherByFormat(format as String) as String {
        var result = "";
        var i = 0;
        var len = format.length();
        while (i < len) {
            var ch = format.substring(i, i + 1);
            if      (ch.equals(" ")) { result = result + " "; }
            else if (ch.equals("t")) { result = result + getTemperature(); }
            else if (ch.equals("w")) { result = result + getWind(); }
            else if (ch.equals("p")) { result = result + getPrecip(); }
            else if (ch.equals("c")) { result = result + getWeatherCondition(); }
            else if (ch.equals("h")) { result = result + getHumidity(); }
            else if (ch.equals("f")) { result = result + getFeelsLike(); }
            else if (ch.equals("g")) { result = result + getWindGust(); }
            else if (ch.equals("r")) { result = result + getPrecipAmount(); }
            else if (ch.equals("u")) { result = result + getUVIndex(); }
            else if (ch.equals("m")) { result = result + getMaxUvIndexNext8h(); }
            else if (ch.equals("l")) { result = result + getHighLow(); }
            else if (ch.equals("s")) { result = result + getWeatherConditionShort(); }
            else if (ch.equals("n")) { result = result + getCityName(); }
            else if (ch.equals("o")) { result = result + getObservationTime(); }
            else if (ch.equals("x")) { result = result + formatRainForecast(_rain, Time.now().value()); }
            else { result = result + ch; }
            i += 1;
        }
        return result;
    }

    function getWeatherLine(isLine1 as Boolean, format as String) as String {
        if (isLine1) {
            if (_cachedWeatherStr1 == null) { _cachedWeatherStr1 = getWeatherByFormat(format); }
            return _cachedWeatherStr1 as String;
        }
        if (_cachedWeatherStr2 == null) { _cachedWeatherStr2 = getWeatherByFormat(format); }
        return _cachedWeatherStr2 as String;
    }

    // --- Formatted value getters for ValueResolver switch ---

    function getSensorTemperatureFormatted() as String {
        if (!(SensorHistory has :getTemperatureHistory)) { return ""; }
        var tempIterator = SensorHistory.getTemperatureHistory({:period => 1});
        if (tempIterator != null) {
            var temp = tempIterator.next();
            if (temp != null && temp.data != null) {
                return formatTemperature(convertTemperature(temp.data, _tempUnit), _showTempUnit, _tempUnit);
            }
        }
        return "";
    }

    function getSunriseOrSunsetFormatted(complicationType as Number, width as Number, nowMoment as Time.Moment) as String {
        if (_w != null) {
            var loc = (_w as StoredWeather).observationLocationPosition;
            if (loc != null) {
                if (complicationType == 35) {
                    if (_cachedSunriseStr == null) {
                        _cachedSunriseStr = formatSunTime(Weather.getSunrise(loc, nowMoment), width, _is24H, _hourFormat);
                    }
                    return _cachedSunriseStr as String;
                }
                if (_cachedSunsetStr == null) {
                    _cachedSunsetStr = formatSunTime(Weather.getSunset(loc, nowMoment), width, _is24H, _hourFormat);
                }
                return _cachedSunsetStr as String;
            }
        }
        return "";
    }

    function getHighTempFormatted() as String {
        if (_w != null && (_w as StoredWeather).highTemperature != null) {
            return formatTemperature(convertTemperature((_w as StoredWeather).highTemperature, _tempUnit), _showTempUnit, _tempUnit);
        }
        return "";
    }

    function getLowTempFormatted() as String {
        if (_w != null && (_w as StoredWeather).lowTemperature != null) {
            return formatTemperature(convertTemperature((_w as StoredWeather).lowTemperature, _tempUnit), _showTempUnit, _tempUnit);
        }
        return "";
    }

    function getPrecipFormatted(width as Number) as String {
        var val = getPrecip();
        if (width == 3 && val.equals("100%")) { val = "100"; }
        return val;
    }

    function getNextSunEventFormatted(width as Number) as String {
        var nextSunEventArray = getNextSunEvent(_w);
        if (nextSunEventArray != null && nextSunEventArray.size() == 2) {
            return formatSunTime(nextSunEventArray[0], width, _is24H, _hourFormat);
        }
        return "";
    }

    function getNextCivilTwilightEventFormatted(width as Number) as String {
        var nextCivilTwilightEventArray = getNextCivilTwilightEvent(_w);
        if (nextCivilTwilightEventArray != null && nextCivilTwilightEventArray.size() == 2) {
            return formatSunTime(nextCivilTwilightEventArray[0], width, _is24H, _hourFormat);
        }
        return "";
    }

    function getCivilTwilightFormatted(complicationType as Number, width as Number) as String {
        if (_w != null) {
            var loc = (_w as StoredWeather).observationLocationPosition;
            if (loc != null) {
                var now = Time.now();
                var sunrise = Weather.getSunrise(loc, now);
                var sunset = Weather.getSunset(loc, now);
                if (sunrise != null && sunset != null) {
                    var latDeg = loc.toDegrees()[0];
                    var twilight = getCivilTwilight(latDeg as Double, sunrise, sunset);
                    if (twilight != null) {
                        return formatSunTime(complicationType == 63 ? twilight[0] : twilight[1], width, _is24H, _hourFormat);
                    }
                }
            }
        }
        return "";
    }

    // complicationType 72 = golden hour end (morning), 73 = golden hour start (evening)
    function getGoldenHourFormatted(complicationType as Number, width as Number) as String {
        var result = getGoldenHour(_w);
        if (result != null && result.size() == 2) {
            var t = (complicationType == 72) ? result[0] : result[1];
            return formatSunTime(t as Time.Moment?, width, _is24H, _hourFormat);
        }
        return "";
    }
}
