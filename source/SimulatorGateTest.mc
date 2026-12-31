import Toybox.Lang;
import Toybox.Application;
import Toybox.System;
import Toybox.Test;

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
        && stats.freeMemory >= 8192;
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
    var custom = "#000000 #ff6600 #000000 #000000 #ff6600 #000000 #cc5200 #e65c00 #000000 #cc5200 #cc5200 #cc5200 #cc5200";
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
    var previous = Application.Properties.getValue("owmApiKey");
    Application.Properties.setValue("owmApiKey", "0123456789abcdef0123456789abcdef");
    var loaded = Application.Properties.getValue("owmApiKey");
    var sig = Segment34App.weatherSettingsSignature(1,
        loaded instanceof String ? loaded as String : "", "", 79, 77, -2, -2, "", "");
    Application.Properties.setValue("owmApiKey",
        previous instanceof String ? previous as String : "");
    return loaded instanceof String
        && (loaded as String).equals("0123456789abcdef0123456789abcdef")
        && sig.find(":32|") != null;
}

// All 85 properties (63 number, 11 string, 11 boolean) roundtrip:
// set non-default, reload exact, restore previous. Settings-save proof
// for every property type, not only owmApiKey.
(:test)
function testGateAllPropertiesRoundtrip(logger as Test.Logger) as Boolean {
    var numKeys = ["colorTheme", "nightColorTheme", "nightThemeActivation", "hourFormat", "timeSeparator", "tempUnit", "distanceUnit", "windUnit", "precipAmountUnit", "pressureUnit", "notificationCountShows", "secondsShows", "topPartShows", "sunriseFieldShows", "sunsetFieldShows", "histogramData", "histogramSize", "graphStyle", "clockOutlineStyle", "clockGradientOverlay", "clockFont", "fontSize", "updateFreq", "batteryVariant", "weatherLine1Shows", "weatherLine2Shows", "fieldLayout", "leftValueShows", "middleValueShows", "rightValueShows", "fourthValueShows", "bottomFieldShows", "bottomField2Shows", "bottomGraphStyle", "aodStyle", "aodFieldShows", "aodRightFieldShows", "dateFieldShows", "leftBarShows", "rightBarShows", "sideBarWidth", "aodAlignment", "dateAlignment", "bottomFieldAlignment", "bottomFieldLabelAlignment", "dateFormat", "smallFontVariant", "bottomFontVariant", "hemisphere", "tzOffset1", "tzOffset2", "tzHourFormat", "icon1", "icon2", "weekOffset", "pressToOpenTop", "pressToOpenMiddle", "pressToOpenBottomLeft", "pressToOpenBottomCenter", "pressToOpenBottomRight", "labelVisibility", "weatherProvider", "owmRefreshInterval"];
    var strKeys = ["colorOverride", "colorOverride2", "weatherFormat1", "weatherFormat2", "nextEventTitle", "nextEventStart", "dateCustomFormat", "tzName1", "tzName2", "owmApiKey", "owmLocationOverride"];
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
    var providers = [0, 1, 2];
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
    var comma = Segment34App.parseLocationOverride("37.66141,-122.41904");
    var space = Segment34App.parseLocationOverride("37.66141 -122.41904");
    if (comma == null || space == null) { return false; }
    if ((comma[0] - 37.66141f).abs() > 0.0001f
            || (space[1] + 122.41904f).abs() > 0.0001f) { return false; }
    return Segment34App.parseLocationOverride("") == null
        && Segment34App.parseLocationOverride("999,999") == null
        && Segment34App.parseLocationOverride("abc") == null;
}
