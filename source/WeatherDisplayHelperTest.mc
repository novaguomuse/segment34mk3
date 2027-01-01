import Toybox.Test;
import Toybox.Lang;

// Unit tests for WeatherDisplayHelper.maxUvIndexNext8h()
// Max UV index over the next 8 hours from the hourly forecast stored in
// Application.Storage. Window matches the precip graph convention:
//   keep entries where -3600 <= (forecastTime - now) < 8*3600
// Run with: monkeyc --unit-test -d fenix7

// Helper: build an hourly-forecast entry dictionary like the ones stored by
// WeatherStorage / OpenMeteoService.
(:testonly)
function makeUvEntry(forecastTime as Number, uvIndex as Float) as Dictionary {
    return {
        "forecastTime" => forecastTime,
        "uvIndex" => uvIndex
    };
}

(:test)
function testMaxUvNext8hEmpty(logger as Test.Logger) as Boolean {
    return WeatherDisplayHelper.maxUvIndexNext8h([], 1000) == null;
}

(:test)
function testMaxUvNext8hNullArray(logger as Test.Logger) as Boolean {
    return WeatherDisplayHelper.maxUvIndexNext8h(null, 1000) == null;
}

(:test)
function testMaxUvNext8hPicksMax(logger as Test.Logger) as Boolean {
    var now = 100000;
    var hf = [
        makeUvEntry(now, 2.0),
        makeUvEntry(now + 3600, 5.0),
        makeUvEntry(now + 7200, 3.0)
    ];
    return WeatherDisplayHelper.maxUvIndexNext8h(hf, now) == 5.0;
}

(:test)
function testMaxUvNext8hIgnoresOutsideWindow(logger as Test.Logger) as Boolean {
    var now = 100000;
    var hf = [
        makeUvEntry(now, 1.0),
        makeUvEntry(now + 7 * 3600, 7.0),        // within 8h window
        makeUvEntry(now + 10 * 3600, 9.0),       // beyond 8h -> ignore
        makeUvEntry(now - 2 * 3600, 8.0)         // older than 1h -> ignore
    ];
    return WeatherDisplayHelper.maxUvIndexNext8h(hf, now) == 7.0;
}

(:test)
function testMaxUvNext8hSkipsNullUv(logger as Test.Logger) as Boolean {
    var now = 100000;
    var hf = [
        makeUvEntry(now, 1.0),
        { "forecastTime" => now + 3600 },        // no uvIndex
        makeUvEntry(now + 7200, 4.0)
    ];
    return WeatherDisplayHelper.maxUvIndexNext8h(hf, now) == 4.0;
}

(:test)
function testMaxUvNext8hAllNull(logger as Test.Logger) as Boolean {
    var now = 100000;
    var hf = [
        { "forecastTime" => now },
        { "forecastTime" => now + 3600 }
    ];
    return WeatherDisplayHelper.maxUvIndexNext8h(hf, now) == null;
}

// --- Tests for WeatherDisplayHelper.formatRainForecast ---

(:test)
function testFormatRainForecastNullAndStale(logger as Test.Logger) as Boolean {
    var now = 100000;
    if (!WeatherDisplayHelper.formatRainForecast(null, now).equals("")) { return false; }
    if (!WeatherDisplayHelper.formatRainForecast([], now).equals("")) { return false; }
    // Stale: at <= now
    if (!WeatherDisplayHelper.formatRainForecast([0, now, 60], now).equals("")) { return false; }
    if (!WeatherDisplayHelper.formatRainForecast([1, now - 60, 0], now).equals("")) { return false; }
    return true;
}

(:test)
function testFormatRainForecastKind0And1Boundaries(logger as Test.Logger) as Boolean {
    var now = 100000;
    // < 60 min -> Xm
    if (!WeatherDisplayHelper.formatRainForecast([0, now + 30 * 60, 100], now).equals("100% IN 30M")) { return false; }
    if (!WeatherDisplayHelper.formatRainForecast([1, now + 59 * 60, 0], now).equals("DRY IN 59M")) { return false; }
    // 60 min -> 1h
    if (!WeatherDisplayHelper.formatRainForecast([0, now + 60 * 60, 60], now).equals("60% IN 1H")) { return false; }
    // 23h -> 23h
    if (!WeatherDisplayHelper.formatRainForecast([1, now + 23 * 3600, 0], now).equals("DRY IN 23H")) { return false; }
    // 24h -> 1d
    if (!WeatherDisplayHelper.formatRainForecast([0, now + 24 * 3600, 75], now).equals("75% IN 1D")) { return false; }
    // 2.5 days -> floor to 2d
    if (!WeatherDisplayHelper.formatRainForecast([0, now + 60 * 3600, 60], now).equals("60% IN 2D")) { return false; }
    return true;
}

(:test)
function testFormatRainForecastKind2And3(logger as Test.Logger) as Boolean {
    var now = 100000;
    // 3 days lookahead
    if (!WeatherDisplayHelper.formatRainForecast([2, now + 3 * 86400, 0], now).equals("DRY 3D+")) { return false; }
    if (!WeatherDisplayHelper.formatRainForecast([3, now + 3 * 86400 + 3600, 0], now).equals("RAIN 3D+")) { return false; }
    // 2 days lookahead
    if (!WeatherDisplayHelper.formatRainForecast([2, now + 2 * 86400, 0], now).equals("DRY 2D+")) { return false; }
    // < 1d remaining -> ""
    if (!WeatherDisplayHelper.formatRainForecast([2, now + 23 * 3600, 0], now).equals("")) { return false; }
    if (!WeatherDisplayHelper.formatRainForecast([3, now + 3600, 0], now).equals("")) { return false; }
    return true;
}

// --- UV index is rounded, not cut off ---

(:test)
function testUvIndexIsRounded(logger as Test.Logger) as Boolean {
    var w = new StoredWeather();
    w.uvIndex = 5.9f;
    Toybox.Application.Storage.setValue("hourly_forecast", [ makeUvEntry(Toybox.Time.now().value(), 6.7f) ]);
    var helper = new WeatherDisplayHelper();
    helper.update(w, null, "C", false, 0, 0, true, 0);
    var ok = helper.getUVIndex().equals("6") && helper.getMaxUvIndexNext8h().equals("7");
    Toybox.Application.Storage.deleteValue("hourly_forecast");
    return ok;
}

// --- Tests for simplified smart lines ---
// Line 2 budget 17: dynamic condition + transition, blank second variable.
// Line 1 budget 15: TMRW RAIN 7AM or TMRW + condition.

(:test)
function testSmartWeatherDynamicMapping(logger as Test.Logger) as Boolean {
    var now = 100000;
    var mod = WeatherDisplayHelper.formatSmartWeatherLine(501, 3, [1, now + 10 * 3600, 0], now);
    var clear = WeatherDisplayHelper.formatSmartWeatherLine(800, 0, [0, now + 2 * 3600, 80], now);
    var overcast = WeatherDisplayHelper.formatSmartWeatherLine(804, 20, null, now);
    var noTrans = WeatherDisplayHelper.formatSmartWeatherLine(800, 0, [2, now + 3 * 86400, 0], now);
    return mod.equals("MOD RAIN DRY 10H")
        && clear.equals("CLEAR RAIN 120M")
        && overcast.equals("OVERCAST E05")
        && noTrans.equals("CLEAR");
}

(:test)
function testTomorrowWeatherRainStart(logger as Test.Logger) as Boolean {
    var dayStart = 1798617600;
    var line = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [dayStart, 0, 0, 80, dayStart + 7 * 3600, 3], dayStart, -8 * 3600);
    return line.equals("TMRW RAIN 7AM");
}

(:test)
function testTomorrowWeatherConditionOnly(logger as Test.Logger) as Boolean {
    var dayStart = 1798617600;
    var overcast = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [dayStart, 0, 0, 10, 0, 20], dayStart, -8 * 3600);
    var clear = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [dayStart, 0, 0, 10, 0, 0], dayStart, -8 * 3600);
    return overcast.equals("TMRW OVERCAST") && clear.equals("TMRW CLEAR");
}

(:test)
function testTomorrowWeatherStaleDayBlank(logger as Test.Logger) as Boolean {
    var dayStart = 1798617600;
    return WeatherDisplayHelper.formatTomorrowWeatherLine(
        [dayStart, 0, 0, 30, 0, 1], dayStart + 86400, -8 * 3600).equals("");
}

(:test)
function testTomorrowWindow(logger as Test.Logger) as Boolean {
    // 2026-12-29 09:23 PST = 17:23 UTC. Tomorrow local starts
    // 2026-12-30 00:00 PST = 2026-12-30 08:00 UTC.
    var now = 1798564980;
    var w = RainForecast.tomorrowWindow(now, -8 * 3600);
    return w[0] == 1798617600 && w[1] == w[0] + 5 * 3600 && w[2] == w[0] + 22 * 3600;
}

// --- Robust v1.0.2 coverage ---

(:test)
function testSmartWeatherAllDynamicNamesFit17(logger as Test.Logger) as Boolean {
    var now = 100000;
    var ids = [200, 300, 500, 501, 502, 511, 520, 600, 601, 602, 701, 711, 721, 741, 800, 801, 802, 803, 804];
    for (var i = 0; i < ids.size(); i++) {
        var alone = WeatherDisplayHelper.formatSmartWeatherLine(ids[i], 53, null, now);
        var withDry = WeatherDisplayHelper.formatSmartWeatherLine(ids[i], 53, [1, now + 10 * 3600, 0], now);
        var withRain = WeatherDisplayHelper.formatSmartWeatherLine(ids[i], 53, [0, now + 10 * 3600, 80], now);
        if (alone.length() > 17 || withDry.length() > 17 || withRain.length() > 17) { return false; }
        if (alone.length() == 0) { return false; }
    }
    return WeatherDisplayHelper.conditionName(804, 20, false).equals("OVERCAST")
        && WeatherDisplayHelper.conditionName(501, 3, false).equals("MOD RAIN")
        && WeatherDisplayHelper.conditionName(804, 20, true).equals("OVERCAST")
        && WeatherDisplayHelper.conditionName(200, 6, true).equals("THUNDER")
        && WeatherDisplayHelper.conditionName(300, 14, true).equals("DRIZZLE");
}

(:test)
function testSmartWeatherTransitionBoundaries(logger as Test.Logger) as Boolean {
    var now = 100000;
    var mins = WeatherDisplayHelper.formatSmartWeatherLine(500, 14, [1, now + 45 * 60, 0], now);
    var at24 = WeatherDisplayHelper.formatSmartWeatherLine(800, 0, [0, now + 24 * 3600, 80], now);
    var past24 = WeatherDisplayHelper.formatSmartWeatherLine(800, 0, [0, now + 25 * 3600, 80], now);
    var past40 = WeatherDisplayHelper.formatSmartWeatherLine(800, 0, [0, now + 41 * 3600, 80], now);
    var past = WeatherDisplayHelper.formatSmartWeatherLine(800, 0, [0, now - 60, 80], now);
    var fallback = WeatherDisplayHelper.formatSmartWeatherLine(null, 20, null, now);
    return mins.equals("LT RAIN DRY 45M")
        && at24.equals("CLEAR RAIN 24H")
        && past24.equals("CLEAR RAIN 25H")
        && past40.equals("CLEAR RAIN 41H")
        && past.equals("CLEAR E05")
        && fallback.equals("OVERCAST E05");
}

(:test)
function testTomorrowRainPmAndCaps(logger as Test.Logger) as Boolean {
    var dayStart = 1798617600;
    var pm = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [dayStart, 0, 0, 90, dayStart + 21 * 3600, 3], dayStart, -8 * 3600);
    var noon = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [dayStart, 0, 0, 90, dayStart + 12 * 3600, 3], dayStart, -8 * 3600);
    var unknown = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [dayStart, 0, 0, 0, 0, 53], dayStart, -8 * 3600);
    return pm.equals("TMRW RAIN 9PM") && noon.equals("TMRW RAIN 12PM")
        && unknown.length() <= 15;
}

(:test)
function testEarliestFetchTime(logger as Test.Logger) as Boolean {
    var now = 100000;
    return Segment34App.earliestFetchTime(now, 0) == now
        && Segment34App.earliestFetchTime(now, now - 600) == now
        && Segment34App.earliestFetchTime(now, now - 240) == now + 60
        && Segment34App.earliestFetchTime(now, now) == now + 300;
}

(:test)
function testTopPairString(logger as Test.Logger) as Boolean {
    return Segment34View.topPairString("51F", "04:58").equals("51F  04:58")
        && Segment34View.topPairString("", "04:58").equals("04:58")
        && Segment34View.topPairString("51F", "").equals("51F")
        && Segment34View.topPairString("", "").equals("");
}

(:test)
function testTomorrowRainRangeCap15(logger as Test.Logger) as Boolean {
    var dayStart = 1798617600;
    var range = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [dayStart, 0, 0, 90, dayStart + 5 * 3600, 3, dayStart + 9 * 3600], dayStart, -8 * 3600);
    var cross = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [dayStart, 0, 0, 90, dayStart + 11 * 3600, 3, dayStart + 13 * 3600], dayStart, -8 * 3600);
    var longRange = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [dayStart, 0, 0, 90, dayStart + 12 * 3600, 3, dayStart + 15 * 3600], dayStart, -8 * 3600);
    return range.equals("TMRW RAIN 5-9AM") && range.length() == 15
        && cross.equals("TMRW RAIN 11AM")
        && longRange.equals("TMRW RAIN 12PM") && longRange.length() <= 15;
}

(:test)
function testSmartWeatherMinuteCaps(logger as Test.Logger) as Boolean {
    var now = 100000;
    var dry45 = WeatherDisplayHelper.formatSmartWeatherLine(500, 14, [1, now + 45 * 60, 0], now);
    var rain30 = WeatherDisplayHelper.formatSmartWeatherLine(800, 0, [0, now + 30 * 60, 80], now);
    var dry90 = WeatherDisplayHelper.formatSmartWeatherLine(501, 3, [1, now + 90 * 60, 0], now);
    var rain120 = WeatherDisplayHelper.formatSmartWeatherLine(802, 1, [0, now + 120 * 60, 80], now);
    var snow45 = WeatherDisplayHelper.formatSmartWeatherLine(601, 4, [1, now + 45 * 60, 0], now);
    var ids = [200, 300, 500, 501, 502, 511, 520, 600, 601, 602, 701, 711, 721, 741, 800, 801, 802, 803, 804];
    for (var i = 0; i < ids.size(); i++) {
        var line = WeatherDisplayHelper.formatSmartWeatherLine(ids[i], 53, [1, now + 120 * 60, 0], now);
        if (line.length() > 17) { return false; }
    }
    return dry45.equals("LT RAIN DRY 45M")
        && rain30.equals("CLEAR RAIN 30M")
        && dry90.equals("MOD RAIN DRY 90M")
        && rain120.equals("SCAT RAIN 120M")
        && snow45.equals("SNOW DRY 45M");
}

(:test)
function testLineBlankQaMatrix(logger as Test.Logger) as Boolean {
    var now = 1000000;
    var day = 1798617600;
    // Line2: unsorted earliest, exact 48h, 48h+1, wet flag/amount state,
    // null-id wet Garmin condition, corrupt triples skipped.
    var unsorted = WeatherDisplayHelper.formatSmartWeatherLine(
        502, 15, [1, now + 72 * 3600, 0, 0, now + 5 * 3600, 80,
        1, now + 8 * 3600, 0], now);
    var exact48 = WeatherDisplayHelper.formatSmartWeatherLine(
        800, 0, [0, now + 48 * 3600, 80], now);
    var past48 = WeatherDisplayHelper.formatSmartWeatherLine(
        800, 0, [0, now + 48 * 3600 + 1, 80], now);
    var mistWet = WeatherDisplayHelper.formatSmartWeatherLineWet(
        701, 8, [1, now + 3 * 3600, 0], now, 1, 0);
    var garminWet = WeatherDisplayHelper.formatSmartWeatherLine(
        null, 49, [1, now + 3 * 3600, 0], now);
    var corrupt = WeatherDisplayHelper.formatSmartWeatherLine(
        800, 0, [99, now + 3600, 0, 0, now + 2 * 3600, 80], now);
    // Line1: short/corrupt/wrong-day blank, valid condition indices
    // 24-53 named, corrupt rain start ignored.
    var shortBlank = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [day, 0, 0], day, -28800);
    var sleet = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [day, 0, 0, 0, 0, 50], day, -28800);
    var badStart = WeatherDisplayHelper.formatTomorrowWeatherLine(
        [day, 0, 0, 0, day - 3600, 0], day, -28800);
    return unsorted.equals("HVY RAIN DRY 8H")
        && exact48.equals("CLEAR RAIN 48H")
        && past48.equals("CLEAR")
        && mistWet.equals("MIST DRY 3H")
        && garminWet.equals("FRZ RAIN DRY 3H")
        && corrupt.equals("CLEAR RAIN 120M")
        && shortBlank.equals("")
        && sleet.equals("TMRW SLEET")
        && badStart.equals("TMRW CLEAR");
}

// Christopher rule Dec 31, 2026: Line2 never long condition name.
// Missing transition second part is compact error code; legit
// no-transition forecast (kind 2 dry / 3 wet, future coverage) is not
// an error unless a stored root error exists.
(:test)
function testSmartWeatherMissingTransitionErrorSuffix(logger as Test.Logger) as Boolean {
    var now = 1000000;
    var stored = WeatherDisplayHelper.formatSmartWeatherLineWet(
        501, 3, null, now, 1, 9);
    var missing = WeatherDisplayHelper.formatSmartWeatherLine(
        501, 3, null, now);
    var legitWet = WeatherDisplayHelper.formatSmartWeatherLineWet(
        501, 3, [3, now + 40 * 3600, 0], now, 1, 0);
    var legitWetErr = WeatherDisplayHelper.formatSmartWeatherLineWet(
        501, 3, [3, now + 40 * 3600, 0], now, 1, 9);
    var legitDry = WeatherDisplayHelper.formatSmartWeatherLine(
        800, 0, [2, now + 40 * 3600, 0], now);
    // Jan 1 2027 1:25pm device: TMRW CLEAR / OVERCAST E05. Legit
    // no-transition coverage beats stale forecast E05/E06.
    var legitDryErr = WeatherDisplayHelper.formatSmartWeatherLineWet(
        804, 20, [2, now + 40 * 3600, 0], now, 0, 5);
    var wrongKind = WeatherDisplayHelper.formatSmartWeatherLine(
        501, 3, [0, now + 5 * 3600, 80], now);
    var corrupt = WeatherDisplayHelper.formatSmartWeatherLine(
        501, 3, ["bad", null, 0], now);
    logger.debug("LINE2ERR stored=[" + stored + "] missing=[" + missing
        + "] legitWet=[" + legitWet + "] legitDry=[" + legitDry + "]");
    return stored.equals("MOD RAIN E09")
        && missing.equals("MOD RAIN E05")
        && legitWet.equals("MOD RAIN")
        && legitWetErr.equals("MOD RAIN E09")
        && legitDry.equals("CLEAR")
        && legitDryErr.equals("OVERCAST")
        && wrongKind.equals("MOD RAIN E05")
        && corrupt.equals("MOD RAIN E05")
        && stored.length() <= 17;
}
