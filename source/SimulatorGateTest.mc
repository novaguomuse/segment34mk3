import Toybox.Lang;
import Toybox.Application;
import Toybox.Background;
import Toybox.System;
import Toybox.Test;
import Toybox.Time;

// Seeded old/corrupt storage must never crash startup paths.
(:test)
function testGateCorruptStorageNoCrash(logger as Test.Logger) as Boolean {
    Application.Storage.setValue("tomorrow_weather", ["x", null, true]);
    Application.Storage.setValue("rain_forecast", ["bad", null, 1, 0]);
    Application.Storage.setValue("wx_error", 42);
    var line1 = WeatherDisplayHelper.formatTomorrowWeatherLine(
        Application.Storage.getValue("tomorrow_weather") as Array?,
        1798617600, -28800);
    var line2 = WeatherDisplayHelper.formatSmartWeatherLine(
        null, 53, Application.Storage.getValue("rain_forecast") as Array?,
        1000000);
    Application.Storage.deleteValue("tomorrow_weather");
    Application.Storage.deleteValue("rain_forecast");
    Application.Storage.deleteValue("wx_error");
    return line1.equals("") && line2.length() > 0;
}

(:test)
function testGateOldStorageShapes(logger as Test.Logger) as Boolean {
    // Pre-v1.0.9 single transition, pre-smart tomorrow 6-array.
    var line = WeatherDisplayHelper.formatSmartWeatherLine(
        502, 15, [1, 1000000 + 8 * 3600, 0], 1000000);
    var tmrw = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [1798617600, 0, 0, 0, 0, 0], 1798617600, -28800);
    return line.equals("HVY RAIN DRY 8H") && tmrw.equals("TMRW CLEAR");
}

(:test)
function testGateMemoryHeadroom(logger as Test.Logger) as Boolean {
    var stats = System.getSystemStats();
    logger.debug("GATE_MEM_TEST used=" + stats.usedMemory
        + " total=" + stats.totalMemory + " free=" + stats.freeMemory);
    return stats.totalMemory > 0 && stats.usedMemory < stats.totalMemory
        && stats.freeMemory >= 12288;
}

// Settings-change merge peak simulation. Simulator cannot inject the
// phone editor, sync transport, or firmware .SET merge; this bounds the
// app-side part: hold old + new copies of every property value at once
// (merge shape) and require free memory stays above the gate floor.
(:test)
function testGateSettingsMergePeak(logger as Test.Logger) as Boolean {
    var keys = ["colorTheme", "nightColorTheme", "nightThemeActivation",
        "colorOverrideV3", "colorOverride2V3", "clockOutlineStyle",
        "clockGradientOverlay", "clockFont", "fontSize", "topPartShows",
        "histogramData", "histogramSize", "graphStyle", "bottomGraphStyle",
        "graphXAxisLabels", "graphYAxisLabels", "sunriseFieldShows",
        "sunsetFieldShows", "weatherLine1Shows", "weatherLine2Shows",
        "weatherFormat1V3", "weatherFormat2V3", "dateFieldShows",
        "showSeconds", "alwaysShowSeconds", "fieldLayout", "leftValueShows",
        "middleValueShows", "rightValueShows", "fourthValueShows",
        "bottomFieldShows", "bottomField2Shows", "leftBarShows",
        "rightBarShows", "sideBarWidth", "limitBarHeight", "icon1", "icon2",
        "batteryVariant", "updateFreq", "showClockBg", "showDataBg",
        "aodStyle", "aodFieldShows", "aodRightFieldShows", "aodAlignment",
        "dateAlignment", "bottomFieldAlignment", "bottomFieldLabelAlignment",
        "hemisphere", "hourFormat", "zeropadHour", "timeSeparator",
        "tempUnit", "showTempUnit", "distanceUnit", "windUnit",
        "precipAmountUnit", "pressureUnit", "notificationCountShows",
        "secondsShows", "tzOffset1", "tzOffset2", "tzName1V3", "tzName2V3",
        "tzHourFormat", "weekOffset", "labelVisibility", "smallFontVariant",
        "bottomFontVariant", "stressDynamicColor", "weatherProvider",
        "owmApiKeyV3", "owmLocationOverrideV3", "owmRefreshInterval",
        "uvIndexClearSky", "dateFormat", "dateCustomFormatV3",
        "pressToOpenTop", "pressToOpenBottomLeft", "pressToOpenBottomRight",
        "pressToOpenBottomCenter", "pressToOpenMiddle"];
    var before = System.getSystemStats().freeMemory;
    var oldSet = {} as Dictionary;
    var newSet = {} as Dictionary;
    for (var i = 0; i < keys.size(); i++) {
        oldSet[keys[i]] = Application.Properties.getValue(keys[i]);
        newSet[keys[i]] = Application.Properties.getValue(keys[i]);
    }
    var during = System.getSystemStats().freeMemory;
    logger.debug("SETTINGS_MERGE_PEAK keys=" + keys.size()
        + " freeBefore=" + before + " freeDuring=" + during
        + " mergeCost=" + (before - during));
    return keys.size() >= 80 && during >= 12288;
}

// AMOLED palettes moved to THEMES_AMOLED string resource: exact colors kept.
(:test)
function testGateThemePalettesExact(logger as Test.Logger) as Boolean {
    var tm = new ThemeManager();
    for (var t = 0; t < 24; t++) {
        tm.resetNightMode();
        tm.update(0, t, -1, 0, "", "", null);
        if (tm.colors.size() != 13) { return false; }
    }
    tm.resetNightMode();
    tm.update(0, 0, -1, 0, "", "", null);
    if (tm.colors[1] != 0xFBCB77 || tm.colors[12] != 0xFFFFFF) { return false; }
    tm.resetNightMode();
    tm.update(0, 23, -1, 0, "", "", null);
    if (tm.colors[1] != 0xff960c || tm.colors[6] != 0xffac3f) { return false; }
    var custom = "000000ff6600000000000000ff6600000000cc5200e65c00000000cc5200cc5200cc5200cc5200";
    tm.resetNightMode();
    tm.update(0, 30, -1, 0, custom, "", null);
    return tm.colors.size() == 13 && tm.colors[1] == 0xff6600;
}

// Packed conditionShort table: boundaries and out-of-range clamp kept.
(:test)
function testGateConditionShortPacked(logger as Test.Logger) as Boolean {
    return WeatherDisplayHelper.conditionShort(0).equals("CLEAR")
        && WeatherDisplayHelper.conditionShort(15).equals("HVY RAIN")
        && WeatherDisplayHelper.conditionShort(44).equals("(RAIN SNOW)")
        && WeatherDisplayHelper.conditionShort(53).equals("UNKNOWN")
        && WeatherDisplayHelper.conditionShort(99).equals("UNKNOWN")
        && WeatherDisplayHelper.conditionShort(-1).equals("UNKNOWN");
}

// E2E matrix: every today condition x transition shape stays nonblank,
// within 17 chars, suffix matches wet/dry state.
(:test)
function testGateTodayMatrixPermutations(logger as Test.Logger) as Boolean {
    var now = 1798617600 + 12 * 3600;
    var ids = [800, 801, 804, 701, 741, 500, 501, 502, 600, 602, 200, 300];
    var shapes = [
        null,
        [0, now + 2 * 3600, 80],
        [1, now + 2 * 3600, 0],
        [0, now - 3600, 80, 1, now + 8 * 3600, 0],
        [1, now - 3600, 0, 0, now + 13 * 3600, 80],
        [1, now + 34 * 3600, 0],
        [0, now + 34 * 3600, 80],
        [1, now + 45 * 60, 0],
        [0, now + 30 * 60, 80]
    ] as Array;
    for (var i = 0; i < ids.size(); i++) {
        var wet = ids[i] >= 200 && ids[i] < 700;
        for (var j = 0; j < shapes.size(); j++) {
            var line = WeatherDisplayHelper.formatSmartWeatherLine(
                ids[i], 53, shapes[j] as Array?, now);
            if (line.length() == 0 || line.length() > 17) { return false; }
            if (line.find("MODERATE") != null
                    || line.find("OVERCAST CLOUDS") != null
                    || line.find("THUNDERSTORMS") != null) { return false; }
            if (j == 0 && line.find(" E05") == null) { return false; }
            if (j == 2 && wet && line.find("DRY") == null) { return false; }
            if (j == 1 && !wet && line.find("RAIN") == null) { return false; }
            if (j == 3 && wet && line.find("DRY 8H") == null) { return false; }
            if (j == 4 && !wet && line.find("RAIN 13H") == null) { return false; }
        }
    }
    return true;
}

// E2E matrix: tomorrow condition x rain start/range x correct/wrong day.
(:test)
function testGateTomorrowMatrixPermutations(logger as Test.Logger) as Boolean {
    var dayStart = 1798617600 + 86400;
    var tz = -8 * 3600;
    var conds = [0, 3, 4, 6, 8, 20, 29, 53];
    for (var i = 0; i < conds.size(); i++) {
        var plain = WeatherDisplayHelper.formatTomorrowWeatherLine(
            [dayStart, 15, 8, 10, 0, conds[i]], dayStart, tz);
        if (plain.length() == 0 || plain.length() > 15) { return false; }
        var wrong = WeatherDisplayHelper.formatTomorrowWeatherLine(
            [dayStart - 86400, 15, 8, 10, 0, conds[i]], dayStart, tz);
        if (wrong.length() != 0) { return false; }
    }
    var range = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [dayStart, 15, 8, 80, dayStart + 5 * 3600, 3, dayStart + 9 * 3600],
        dayStart, tz);
    var pm = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [dayStart, 15, 8, 80, dayStart + 19 * 3600, 3], dayStart, tz);
    return range.equals("TMRW RAIN 5-9AM") && pm.equals("TMRW RAIN 7PM");
}

// E2E matrix: fetch timing across day: awake, before sleep, sleep, wake-1h.
(:test)
function testGateFetchTimeOfDayMatrix(logger as Test.Logger) as Boolean {
    var midnight = 1798617600;
    var tz = -8 * 3600;
    var sleep = 22 * 3600;
    var wake = 7 * 3600;
    // Awake daytime and before sleep: no deferral.
    if (FetchPolicy.sleepResumeTime(midnight + 12 * 3600, tz, sleep, wake) != 0) { return false; }
    if (FetchPolicy.sleepResumeTime(midnight + 21 * 3600, tz, sleep, wake) != 0) { return false; }
    // In sleep: resume wake-1h next morning; 05:00 resumes 06:00 same day.
    if (FetchPolicy.sleepResumeTime(midnight + 23 * 3600, tz, sleep, wake)
            != midnight + 30 * 3600) { return false; }
    if (FetchPolicy.sleepResumeTime(midnight + 5 * 3600, tz, sleep, wake)
            != midnight + 6 * 3600) { return false; }
    if (FetchPolicy.sleepResumeTime(midnight + 6 * 3600, tz, sleep, wake) != 0) { return false; }
    // Wake before 01:00 schedule edge (v1.0.11 fix).
    if (FetchPolicy.sleepResumeTime(midnight + 23 * 3600, tz, sleep, 1800) != 0
            && FetchPolicy.sleepResumeTime(midnight + 23 * 3600, tz, sleep, 1800)
                != midnight + 86400 - 1800) { return false; }
    // Battery/clear interval matrix.
    return FetchPolicy.effectiveInterval(900, 50.0f, false, 20, true) == 900
        && FetchPolicy.effectiveInterval(900, 50.0f, false, 0, false) == 3600
        && FetchPolicy.effectiveInterval(900, 10.0f, false, 20, true) == 3600
        && FetchPolicy.effectiveInterval(900, 11.0f, false, 20, true) == 900;
}

// OWM API key property roundtrip: save, reload, signature sees length.
(:test)
function testGateOwmApiKeyPropertyRoundtrip(logger as Test.Logger) as Boolean {
    var previous = Application.Properties.getValue("owmApiKeyV3");
    Application.Properties.setValue("owmApiKeyV3", "0123456789abcdef0123456789abcdef");
    var loaded = Application.Properties.getValue("owmApiKeyV3");
    var sig = Segment34App.weatherSettingsSignature(1,
        loaded instanceof String ? loaded as String : "", "", 79, 77, -2, -2, "", "");
    Application.Properties.setValue("owmApiKeyV3",
        previous instanceof String ? previous as String : "");
    return loaded instanceof String
        && (loaded as String).equals("0123456789abcdef0123456789abcdef")
        && sig.find(":32|") != null;
}

// All 85 properties (63 number, 11 string, 11 boolean) roundtrip:
// set non-default, reload exact, restore previous. Settings-save proof
// for every property type, not only owmApiKeyV3.
(:test)
function testGateAllPropertiesRoundtrip(logger as Test.Logger) as Boolean {
    var numKeys = ["colorTheme", "nightColorTheme", "nightThemeActivation", "hourFormat", "timeSeparator", "tempUnit", "distanceUnit", "windUnit", "precipAmountUnit", "pressureUnit", "notificationCountShows", "secondsShows", "topPartShows", "sunriseFieldShows", "sunsetFieldShows", "histogramData", "histogramSize", "graphStyle", "clockOutlineStyle", "clockGradientOverlay", "clockFont", "fontSize", "updateFreq", "batteryVariant", "weatherLine1Shows", "weatherLine2Shows", "fieldLayout", "leftValueShows", "middleValueShows", "rightValueShows", "fourthValueShows", "bottomFieldShows", "bottomField2Shows", "bottomGraphStyle", "aodStyle", "aodFieldShows", "aodRightFieldShows", "dateFieldShows", "leftBarShows", "rightBarShows", "sideBarWidth", "aodAlignment", "dateAlignment", "bottomFieldAlignment", "bottomFieldLabelAlignment", "dateFormat", "smallFontVariant", "bottomFontVariant", "hemisphere", "tzOffset1", "tzOffset2", "tzHourFormat", "icon1", "icon2", "weekOffset", "pressToOpenTop", "pressToOpenMiddle", "pressToOpenBottomLeft", "pressToOpenBottomCenter", "pressToOpenBottomRight", "labelVisibility", "weatherProvider", "owmRefreshInterval"];
    var strKeys = ["colorOverrideV3", "colorOverride2V3", "weatherFormat1V3", "weatherFormat2V3", "dateCustomFormatV3", "tzName1V3", "tzName2V3", "owmApiKeyV3", "owmLocationOverrideV3", "weatherApiKeyV1", "pirateApiKeyV1"];
    var boolKeys = ["zeropadHour", "showTempUnit", "showSeconds", "graphXAxisLabels", "graphYAxisLabels", "showClockBg", "showDataBg", "alwaysShowSeconds", "limitBarHeight", "stressDynamicColor", "uvIndexClearSky"];
    if (numKeys.size() + strKeys.size() + boolKeys.size() != 85) { return false; }
    for (var i = 0; i < numKeys.size(); i++) {
        var prev = Application.Properties.getValue(numKeys[i]);
        Application.Properties.setValue(numKeys[i], 4242 + i);
        var loaded = Application.Properties.getValue(numKeys[i]);
        Application.Properties.setValue(numKeys[i],
            prev instanceof Number ? prev as Number : 0);
        if (!(loaded instanceof Number) || (loaded as Number) != 4242 + i) {
            logger.debug("number roundtrip fail " + numKeys[i]); return false;
        }
    }
    for (var i = 0; i < strKeys.size(); i++) {
        var prev = Application.Properties.getValue(strKeys[i]);
        Application.Properties.setValue(strKeys[i], "gate-value-" + i.toString());
        var loaded = Application.Properties.getValue(strKeys[i]);
        Application.Properties.setValue(strKeys[i],
            prev instanceof String ? prev as String : "");
        if (!(loaded instanceof String)
                || !(loaded as String).equals("gate-value-" + i.toString())) {
            logger.debug("string roundtrip fail " + strKeys[i]); return false;
        }
    }
    for (var i = 0; i < boolKeys.size(); i++) {
        var prev = Application.Properties.getValue(boolKeys[i]);
        var want = !(prev instanceof Boolean && (prev as Boolean));
        Application.Properties.setValue(boolKeys[i], want);
        var loaded = Application.Properties.getValue(boolKeys[i]);
        Application.Properties.setValue(boolKeys[i],
            prev instanceof Boolean ? prev as Boolean : false);
        if (!(loaded instanceof Boolean) || (loaded as Boolean) != want) {
            logger.debug("boolean roundtrip fail " + boolKeys[i]); return false;
        }
    }
    return true;
}

// Provider x Line1/Line2 field combos: properties persist, signature
// changes with provider/fields, provider switch clears stale weather.
(:test)
function testGateProviderFieldCombos(logger as Test.Logger) as Boolean {
    var providers = [0, 1, 2, 3, 4, 5, 6];
    var fields = [60, 61, 77, 79];
    var prevProvider = Application.Properties.getValue("weatherProvider");
    var prevLine1 = Application.Properties.getValue("weatherLine1Shows");
    var prevLine2 = Application.Properties.getValue("weatherLine2Shows");
    var ok = true;
    for (var p = 0; p < providers.size() && ok; p++) {
        for (var a = 0; a < fields.size() && ok; a++) {
            for (var b = 0; b < fields.size() && ok; b++) {
                Application.Properties.setValue("weatherProvider", providers[p]);
                Application.Properties.setValue("weatherLine1Shows", fields[a]);
                Application.Properties.setValue("weatherLine2Shows", fields[b]);
                ok = Application.Properties.getValue("weatherProvider") == providers[p]
                    && Application.Properties.getValue("weatherLine1Shows") == fields[a]
                    && Application.Properties.getValue("weatherLine2Shows") == fields[b];
                var sig = Segment34App.weatherSettingsSignature(providers[p],
                    "", "", fields[a], fields[b], -2, -2, "o, c", "p, x");
                ok = ok && Segment34App.signatureProvider(sig) == providers[p];
            }
        }
    }
    Application.Properties.setValue("weatherProvider",
        prevProvider instanceof Number ? prevProvider as Number : 0);
    Application.Properties.setValue("weatherLine1Shows",
        prevLine1 instanceof Number ? prevLine1 as Number : 79);
    Application.Properties.setValue("weatherLine2Shows",
        prevLine2 instanceof Number ? prevLine2 as Number : 77);
    if (!ok) { return false; }
    if (Segment34App.signatureProvider(null) != -1
            || Segment34App.signatureProvider("junk") != -1
            || Segment34App.signatureProvider("1|0:0||79|77") != 1) { return false; }
    Application.Storage.setValue("current_conditions", {"condition" => 53});
    Application.Storage.setValue("hourly_forecast", [{"condition" => 53}]);
    Application.Storage.setValue("rain_forecast", [0, 1, 0]);
    Application.Storage.setValue("tomorrow_weather", [1, 2, 3, 4, 0, 53]);
    Segment34App.clearProviderWeatherStorage();
    return Application.Storage.getValue("current_conditions") == null
        && Application.Storage.getValue("hourly_forecast") == null
        && Application.Storage.getValue("rain_forecast") == null
        && Application.Storage.getValue("tomorrow_weather") == null;
}

// v1.0.14 string-settings save: baked color defaults carry no '#'
// (alphaNumeric validation may reject it and poison whole-form save);
// parser accepts both forms. Location override accepts space separator.
(:test)
function testGateStringSettingsSaveSafe(logger as Test.Logger) as Boolean {
    var tm = new ThemeManager();
    var noHash = "000000 ff6600 000000 000000 ff6600 000000 cc5200 e65c00 000000 cc5200 cc5200 cc5200 cc5200";
    tm.resetNightMode();
    tm.update(0, 30, -1, 0, noHash, "", null);
    if (tm.colors.size() != 13 || tm.colors[1] != 0xff6600
            || tm.colors[7] != 0xe65c00) { return false; }
    var day = "000000 ec5800 000000 000000 dbeafe 000000 3a86ff dbeafe 000000 3a86ff 3a86ff 3a86ff dbeafe";
    tm.resetNightMode();
    tm.update(0, 31, -1, 0, "", day, null);
    if (tm.colors.size() != 13 || tm.colors[1] != 0xec5800) { return false; }
    // v1.0.17 strict alphaNumeric default: 78-char concatenated.
    var packed = "000000ff6600000000000000ff6600000000cc5200e65c00000000cc5200cc5200cc5200cc5200";
    tm.resetNightMode();
    tm.update(0, 30, -1, 0, packed, "", null);
    if (tm.colors.size() != 13 || tm.colors[1] != 0xff6600
            || tm.colors[12] != 0xcc5200) { return false; }
    var comma = Segment34App.parseLocationOverride("37.66141,-122.41904");
    var space = Segment34App.parseLocationOverride("37.66141 -122.41904");
    if (comma == null || space == null) { return false; }
    if ((comma[0] - 37.66141f).abs() > 0.0001f
            || (space[1] + 122.41904f).abs() > 0.0001f) { return false; }
    return Segment34App.parseLocationOverride("") == null
        && Segment34App.parseLocationOverride("999,999") == null
        && Segment34App.parseLocationOverride("abc") == null;
}

// UNKNOWN root-cause proof: blank OWM key + no stored current weather
// renders UNKNOWN; a successful One Call current response (the fetch a
// valid key enables) stores condition 2 / OWM 803 and renders it.
// Blank key itself writes no condition: delegate returns before fetch,
// display defaults missing condition to index 53.
(:test)
function testGateBlankOwmKeyUnknownThenValidCurrent(logger as Test.Logger) as Boolean {
    var prevProvider = Application.Properties.getValue("weatherProvider");
    var prevKey = Application.Properties.getValue("owmApiKeyV3");
    var keys = ["current_conditions", "hourly_forecast", "rain_forecast",
        "tomorrow_weather", "wx_error", "wx_last_update",
        "owm_forecast_last_update", "owm_tomorrow_last_update"];
    for (var i = 0; i < keys.size(); i++) {
        Application.Storage.deleteValue(keys[i]);
    }
    Application.Properties.setValue("weatherProvider", 1);
    Application.Properties.setValue("owmApiKeyV3", "");
    new Segment34ServiceDelegate().onTemporalEvent();
    var blankStored = Application.Storage.getValue("current_conditions");
    var blankWeather = new WeatherStorage().read();
    var helper = new WeatherDisplayHelper();
    helper.update(blankWeather, Application.Storage.getValue("wx_error") as String?, "F", true, 0, 0, false, 0);
    var blankLine = helper.getSmartWeatherLine();
    logger.debug("BLANK_KEY stored=" + (blankStored == null ? "null" : "set")
        + " condition=" + (blankWeather.condition == null ? "null"
            : blankWeather.condition.toString())
        + " line=[" + blankLine + "]");

    Application.Storage.setValue("rain_forecast",
        [0, Time.now().value() + 13 * 3600, 80]);
    Application.Properties.setValue("owmApiKeyV3",
        "0123456789abcdef0123456789abcdef");
    var svc = new OpenWeatherService();
    svc.fetchWeather(37.66141f, -122.41904f,
        "0123456789abcdef0123456789abcdef", false, false, false);
    var now = Time.now().value();
    var rec = {} as Dictionary;
    rec["dt"] = now; rec["temp"] = 14.0f; rec["feels_like"] = 13.0f;
    rec["humidity"] = 69; rec["uvi"] = 0.39f;
    rec["wind_speed"] = 8.0f; rec["wind_deg"] = 240;
    var w = {} as Dictionary; w["id"] = 803;
    rec["weather"] = [w] as Array;
    var data = {} as Dictionary; data["data"] = [rec] as Array;
    svc.onOneCallCurrentResponse(200, data);
    var validStored = Application.Storage.getValue("current_conditions")
        as Dictionary?;
    var validWeather = new WeatherStorage().read();
    helper.update(validWeather, null, "F", true, 0, 0, false, 0);
    var validLine = helper.getSmartWeatherLine();
    logger.debug("VALID_KEY storedCondition="
        + (validStored == null ? "null"
            : validStored.get("condition").toString())
        + " storedOwmId=" + (validStored == null ? "null"
            : validStored.get("owmConditionId").toString())
        + " line=[" + validLine + "]");

    for (var i = 0; i < keys.size(); i++) {
        Application.Storage.deleteValue(keys[i]);
    }
    Application.Properties.setValue("weatherProvider",
        prevProvider instanceof Number ? prevProvider as Number : 1);
    Application.Properties.setValue("owmApiKeyV3",
        prevKey instanceof String ? prevKey as String : "");
    Background.deleteTemporalEvent();
    return blankStored == null && blankWeather.condition == null
        && blankLine.equals("ERR E01 NOKEY")
        && validStored != null
        && validStored.get("condition") == 2
        && validStored.get("owmConditionId") == 803
        && validWeather.condition == 2
        && validLine.equals("BRKN CLD RAIN 13H");
}

// Every compact error code fits Line2 (17) and Line1 (15 for ERR form
// without debug detail); set logs code/detail/time/count, clear removes.
(:test)
function testGateWeatherErrorCodesAndDebugLog(logger as Test.Logger) as Boolean {
    var prevProvider = Application.Properties.getValue("weatherProvider");
    var prevKey = Application.Properties.getValue("owmApiKeyV3");
        for (var code = 1; code <= 15; code++) {
        var line = WeatherError.display(code, 401);
        if (line.length() == 0 || line.length() > 17
                || line.find("UNKNOWN") != null) { return false; }
        logger.debug("WXCODE " + line);
    }
    WeatherError.set(3, 401);
    var logged = Application.Storage.getValue("wx_error_code") == 3
        && (Application.Storage.getValue("wx_error") as String)
            .equals("E03 BADKEY 401");
    var debugLine = WeatherError.display(4, 500);
        WeatherError.clear();
    Application.Properties.setValue("weatherProvider", 1);
    Application.Properties.setValue("owmApiKeyV3", "");
    Application.Storage.deleteValue("current_conditions");
    var derived = WeatherError.display(1, 0);
    var derivedTmrw = WeatherError.display(9, 0);
    Application.Properties.setValue("weatherProvider",
        prevProvider instanceof Number ? prevProvider as Number : 1);
    Application.Properties.setValue("owmApiKeyV3",
        prevKey instanceof String ? prevKey as String : "");
    return logged && debugLine.equals("E04 CUR 500")
        && Application.Storage.getValue("wx_error_code") == null
        && derived.equals("ERR E01 NOKEY")
        && derivedTmrw.equals("ERR E09 TMRW");
}

// Settings-change scenarios: provider, key, location, lines, colors,
// formats, interval, visual-only. Each change is applied to watch
// properties (the outcome a successful editor save+sync produces),
// read back exact (reopen), then onSettingsChanged must force a fetch
// (timestamps cleared) for weather changes and keep schedule/cache
// for visual/interval-only changes. Editor/sync failure outcomes are
// in testGateSettingsSaveFailureOutcomes + tools/settings_save_sim.py:
// simulator Properties.setValue bypasses the phone editor entirely.
(:test)
function testGateSettingsChangeMatrix(logger as Test.Logger) as Boolean {
    var keys = ["weatherProvider", "owmApiKeyV3", "owmLocationOverrideV3",
        "weatherLine1Shows", "weatherLine2Shows", "weatherFormat1V3",
        "weatherFormat2V3", "colorTheme", "colorOverrideV3",
        "colorOverride2V3", "owmRefreshInterval", "fontSize",
        "sunriseFieldShows", "sunsetFieldShows"];
    var prev = {} as Dictionary;
    for (var i = 0; i < keys.size(); i++) {
        prev[keys[i]] = Application.Properties.getValue(keys[i]);
    }
    var storageKeys = ["wx_settings_signature", "wx_last_update",
        "owm_forecast_last_update", "owm_tomorrow_last_update",
        "current_conditions", "hourly_forecast", "rain_forecast",
        "tomorrow_weather", "owm_forecast_high", "owm_forecast_low",
        "wx_error", "wx_error_code"];
    var prevStorage = {} as Dictionary;
    for (var i = 0; i < storageKeys.size(); i++) {
        prevStorage[storageKeys[i]] = Application.Storage.getValue(storageKeys[i]);
    }
    var key = "0123456789abcdef0123456789abcdef";
    var colors = "000000 ff6600 000000 000000 ff6600 000000 cc5200 e65c00 000000 cc5200 cc5200 cc5200 cc5200";
    Application.Properties.setValue("weatherProvider", 1);
    Application.Properties.setValue("owmApiKeyV3", key);
    Application.Properties.setValue("owmLocationOverrideV3", "37.66141 -122.41904");
    Application.Properties.setValue("weatherLine1Shows", 79);
    Application.Properties.setValue("weatherLine2Shows", 77);
    Application.Properties.setValue("weatherFormat1V3", "o, c");
    Application.Properties.setValue("weatherFormat2V3", "p, x");
    Application.Properties.setValue("colorTheme", 31);
    Application.Properties.setValue("colorOverrideV3", colors);
    Application.Properties.setValue("colorOverride2V3", colors);
    Application.Properties.setValue("owmRefreshInterval", 900);
    Application.Properties.setValue("fontSize", 1);
    Application.Properties.setValue("sunriseFieldShows", 55);
    Application.Properties.setValue("sunsetFieldShows", 36);
    Application.Storage.deleteValue("wx_settings_signature");
    Application.Storage.setValue("wx_last_update", 5000);
    getApp().onSettingsChanged();
    Background.deleteTemporalEvent();
    var ok = (Application.Properties.getValue("owmApiKeyV3") as String).equals(key)
        && (Application.Properties.getValue("owmLocationOverrideV3") as String)
            .equals("37.66141 -122.41904")
        && Application.Properties.getValue("weatherLine1Shows") == 79
        && Application.Properties.getValue("weatherLine2Shows") == 77
        && Application.Storage.getValue("wx_last_update") == null
        && Application.Storage.getValue("wx_error_code") == null;
    logger.debug("SETTINGS_MATRIX baseline ok=" + ok);

    // Visual-only + interval-only: timestamps/cache kept.
    Application.Storage.setValue("wx_last_update", 5000);
    Application.Storage.setValue("owm_forecast_last_update", 5000);
    Application.Properties.setValue("colorTheme", 12);
    Application.Properties.setValue("fontSize", 0);
    Application.Properties.setValue("owmRefreshInterval", 1800);
    getApp().onSettingsChanged();
    Background.deleteTemporalEvent();
    ok = ok && Application.Storage.getValue("wx_last_update") == 5000
        && Application.Storage.getValue("owm_forecast_last_update") == 5000
        && FetchPolicy.configuredInterval() == 1800;
    logger.debug("SETTINGS_MATRIX visual+interval ok=" + ok);

    // Each weather change forces: key, location, lines, formats.
    var changes = [
        ["owmApiKeyV3", "fedcba9876543210fedcba9876543210"],
        ["owmLocationOverrideV3", "37.66141,-122.41904"],
        ["weatherLine1Shows", 60],
        ["weatherLine2Shows", 61],
        ["weatherFormat1V3", "t"],
        ["weatherFormat2V3", "c"]
    ] as Array;
    for (var i = 0; i < changes.size(); i++) {
        Application.Storage.setValue("wx_last_update", 5000);
        var pair = changes[i] as Array;
        Application.Properties.setValue(pair[0] as String, pair[1]);
        getApp().onSettingsChanged();
        Background.deleteTemporalEvent();
        var forced = Application.Storage.getValue("wx_last_update") == null;
        logger.debug("SETTINGS_MATRIX change " + pair[0] + " forced=" + forced);
        ok = ok && forced;
    }

    // Provider switch clears other-provider cache, keeps key/location.
    Application.Storage.setValue("current_conditions", {"condition" => 2});
    Application.Properties.setValue("weatherProvider", 2);
    getApp().onSettingsChanged();
    Background.deleteTemporalEvent();
    ok = ok && Application.Storage.getValue("current_conditions") == null
        && (Application.Properties.getValue("owmApiKeyV3") as String).length() == 32;
    Application.Properties.setValue("weatherProvider", 0);
    getApp().onSettingsChanged();
    Background.deleteTemporalEvent();
    Application.Properties.setValue("weatherProvider", 1);
    getApp().onSettingsChanged();
    Background.deleteTemporalEvent();
    logger.debug("SETTINGS_MATRIX provider-switch ok=" + ok);

    // Invalid values reaching the watch must not crash settings paths.
    ok = ok && Segment34App.parseLocationOverride("999,999") == null
        && Segment34App.parseLocationOverride("abc") == null
        && Segment34App.parseLocationOverride("37.66141,-122.41904") != null
        && Segment34App.parseLocationOverride("37.66141 -122.41904") != null;
    var tm = new ThemeManager();
    tm.resetNightMode();
    tm.update(0, 30, -1, 0, "not colors", "", null);
    ok = ok && tm.colors.size() == 13;

    for (var i = 0; i < keys.size(); i++) {
        var v = prev.get(keys[i]);
        if (v != null) { Application.Properties.setValue(keys[i], v); }
    }
    for (var i = 0; i < storageKeys.size(); i++) {
        var v = prevStorage.get(storageKeys[i]);
        if (v == null) { Application.Storage.deleteValue(storageKeys[i]); }
        else { Application.Storage.setValue(storageKeys[i], v); }
    }
    Background.deleteTemporalEvent();
    return ok;
}

// Save-failure outcomes as the watch sees them (editor model in
// tools/settings_save_sim.py): whole-form poison, blank readback,
// sync failure (stale watch values), partial sync, corrupted SET
// types, invalid list values. Blank key must surface E01 at
// onSettingsChanged, not blank/UNKNOWN at next fetch.
(:test)
function testGateSettingsSaveFailureOutcomes(logger as Test.Logger) as Boolean {
    var keys = ["weatherProvider", "owmApiKeyV3", "owmLocationOverrideV3",
        "colorOverrideV3", "owmRefreshInterval", "weatherLine1Shows"];
    var prev = {} as Dictionary;
    for (var i = 0; i < keys.size(); i++) {
        prev[keys[i]] = Application.Properties.getValue(keys[i]);
    }
    var storageKeys = ["wx_settings_signature", "wx_last_update",
        "owm_forecast_last_update", "owm_tomorrow_last_update",
        "current_conditions", "hourly_forecast", "rain_forecast",
        "tomorrow_weather", "owm_forecast_high", "owm_forecast_low",
        "wx_error", "wx_error_code"];
    var prevStorage = {} as Dictionary;
    for (var i = 0; i < storageKeys.size(); i++) {
        prevStorage[storageKeys[i]] = Application.Storage.getValue(storageKeys[i]);
    }
    var hashColors = "#000000 #ff6600 #000000 #000000 #ff6600 #000000 #cc5200 #e65c00 #000000 #cc5200 #cc5200 #cc5200 #cc5200";
    var ok = true;

    // Whole-form poison / blank readback / sync failure / partial
    // sync (provider landed, key did not): all land here, key blank.
    var outcomes = ["poison", "blank", "sync-fail", "partial"];
    for (var i = 0; i < outcomes.size(); i++) {
        Application.Properties.setValue("weatherProvider", 1);
        Application.Properties.setValue("owmApiKeyV3", "");
        Application.Properties.setValue("owmLocationOverrideV3", "");
        Application.Properties.setValue("colorOverrideV3",
            outcomes[i].equals("poison") ? hashColors : "");
        Application.Storage.deleteValue("wx_settings_signature");
        WeatherError.clear();
        getApp().onSettingsChanged();
        Background.deleteTemporalEvent();
        var e01 = Application.Storage.getValue("wx_error_code") == 1
            && (Application.Properties.getValue("owmApiKeyV3") as String)
                .length() == 0;
        logger.debug("SETTINGS_FAIL " + outcomes[i] + " E01=" + e01);
        ok = ok && e01;
    }

    // Partial sync other way: key landed, location blank/invalid.
    Application.Properties.setValue("owmApiKeyV3",
        "0123456789abcdef0123456789abcdef");
    Application.Properties.setValue("owmLocationOverrideV3", "999,999");
    Application.Storage.deleteValue("wx_settings_signature");
    WeatherError.clear();
    getApp().onSettingsChanged();
    Background.deleteTemporalEvent();
    ok = ok && Application.Storage.getValue("wx_error_code") == null
        && Segment34App.parseLocationOverride("999,999") == null;
    logger.debug("SETTINGS_FAIL partial-key-only ok=" + ok);

    // Corrupted SET types: simulator may accept or reject wrong-type
    // writes; either way app paths must not crash and interval falls
    // back. Log which the simulator does: that bounds what it proves.
    var accepted = false;
    try {
        Application.Properties.setValue("weatherProvider", "1");
        Application.Properties.setValue("owmApiKeyV3", 42);
        Application.Properties.setValue("owmLocationOverrideV3", 42);
        Application.Properties.setValue("owmRefreshInterval", "900");
        accepted = !(Application.Properties.getValue("weatherProvider")
            instanceof Number);
    } catch (e) { accepted = false; }
    logger.debug("SETTINGS_FAIL corrupt-types simulator-accepted=" + accepted);
    try {
        Application.Storage.deleteValue("wx_settings_signature");
        getApp().onSettingsChanged();
        Background.deleteTemporalEvent();
        new Segment34ServiceDelegate().onTemporalEvent();
        Background.deleteTemporalEvent();
    } catch (e) { ok = false; }
    if (accepted) {
        ok = ok && FetchPolicy.configuredInterval() == 900;
    }

    // Invalid list values already on watch (corrupt/legacy SET).
    Application.Properties.setValue("weatherProvider", 99);
    Application.Properties.setValue("weatherLine1Shows", 999);
    Application.Properties.setValue("owmRefreshInterval", 0);
    try {
        Application.Storage.deleteValue("wx_settings_signature");
        getApp().onSettingsChanged();
        Background.deleteTemporalEvent();
        new Segment34ServiceDelegate().onTemporalEvent();
        Background.deleteTemporalEvent();
    } catch (e) { ok = false; }
    ok = ok && FetchPolicy.configuredInterval() == 900;
    logger.debug("SETTINGS_FAIL invalid-list ok=" + ok);

    for (var i = 0; i < keys.size(); i++) {
        var v = prev.get(keys[i]);
        if (v != null) { Application.Properties.setValue(keys[i], v); }
    }
    for (var i = 0; i < storageKeys.size(); i++) {
        var v = prevStorage.get(storageKeys[i]);
        if (v == null) { Application.Storage.deleteValue(storageKeys[i]); }
        else { Application.Storage.setValue(storageKeys[i], v); }
    }
    Background.deleteTemporalEvent();
    return ok;
}

// Date spacing: strict alphaNumeric default "ond" displays THU DEC 31,
// explicit spaced format unchanged. Settings default stays save-safe.
(:test)
function testGateDateCustomFormatSpacing(logger as Test.Logger) as Boolean {
    var info = Time.Gregorian.info(new Time.Moment(1798734540), Time.FORMAT_SHORT);
    return formatCustomDate(info, "ond", 0).equals("THU DEC 31")
        && formatCustomDate(info, "o n d", 0).equals("THU DEC 31");
}
