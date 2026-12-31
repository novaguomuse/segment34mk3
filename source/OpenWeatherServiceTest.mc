import Toybox.Application;
import Toybox.Background;
import Toybox.Test;
import Toybox.Lang;
import Toybox.Weather;

// Unit tests for OpenWeatherService.owmCodeToGarmin()
// OWM weather code → Garmin condition enum mapping.
// Run with: monkeyc --unit-test -d fenix7

(:test)
function testOwmCodeClear(logger as Test.Logger) as Boolean {
    return OpenWeatherService.owmCodeToGarmin(800) == 0;
}

(:test)
function testOwmCodeThunderstorm(logger as Test.Logger) as Boolean {
    return OpenWeatherService.owmCodeToGarmin(200) == 6;
}

(:test)
function testOwmCodeRain(logger as Test.Logger) as Boolean {
    return OpenWeatherService.owmCodeToGarmin(500) == 14
        && OpenWeatherService.owmCodeToGarmin(501) == 3
        && OpenWeatherService.owmCodeToGarmin(502) == 15;
}

(:test)
function testOwmCodeSnow(logger as Test.Logger) as Boolean {
    return OpenWeatherService.owmCodeToGarmin(600) == 16
        && OpenWeatherService.owmCodeToGarmin(601) == 4
        && OpenWeatherService.owmCodeToGarmin(602) == 17;
}

(:test)
function testOwmCodeFog(logger as Test.Logger) as Boolean {
    return OpenWeatherService.owmCodeToGarmin(701) == 8
        && OpenWeatherService.owmCodeToGarmin(741) == 8;
}

(:test)
function testOwmCodeClouds(logger as Test.Logger) as Boolean {
    return OpenWeatherService.owmCodeToGarmin(801) == 1
        && OpenWeatherService.owmCodeToGarmin(803) == 2
        && OpenWeatherService.owmCodeToGarmin(804) == 20;
}

(:test)
function testOwmCodeUnknown(logger as Test.Logger) as Boolean {
    return OpenWeatherService.owmCodeToGarmin(999) == 53;
}

(:test)
function testOwmCodeFreezingRainAndSleet(logger as Test.Logger) as Boolean {
    return OpenWeatherService.owmCodeToGarmin(511) == Weather.CONDITION_FREEZING_RAIN
        && OpenWeatherService.owmCodeToGarmin(611) == Weather.CONDITION_SLEET
        && OpenWeatherService.owmCodeToGarmin(612) == Weather.CONDITION_SLEET
        && OpenWeatherService.owmCodeToGarmin(613) == Weather.CONDITION_SLEET;
}

(:test)
function testOwmCodeSmokeSquallTornado(logger as Test.Logger) as Boolean {
    return OpenWeatherService.owmCodeToGarmin(711) == Weather.CONDITION_SMOKE
        && OpenWeatherService.owmCodeToGarmin(771) == Weather.CONDITION_SQUALL
        && OpenWeatherService.owmCodeToGarmin(781) == Weather.CONDITION_TORNADO;
}

(:test)
function testOwmCodeSnowShowersAreSnow(logger as Test.Logger) as Boolean {
    return OpenWeatherService.owmCodeToGarmin(620) == Weather.CONDITION_LIGHT_SNOW
        && OpenWeatherService.owmCodeToGarmin(621) == Weather.CONDITION_SNOW
        && OpenWeatherService.owmCodeToGarmin(622) == Weather.CONDITION_HEAVY_SNOW;
}

(:test)
function testOwmTemperaturesAreRounded(logger as Test.Logger) as Boolean {
    var svc = new OpenWeatherService();
    // Mark current/forecast not due first: a fresh service defaults
    // forecast-due, so onCurrentResponse would chain into a live
    // forecast web request from the unit test.
    Application.Storage.deleteValue("rain_forecast");
    Application.Storage.setValue("owm_transition_forecast_attempt",
        Toybox.Time.now().value());
    svc.fetchWeather(0.0f, 0.0f, "", false, false, false);
    svc.onCurrentResponse(200, { "main" => { "temp" => 21.9f }, "weather" => [{ "id" => 800 }] });
    svc.onForecastResponse(200, { "list" => [
        { "main" => { "temp" => -0.6f, "temp_max" => 23.6f, "temp_min" => -0.6f } }
    ] });
    var cc = Application.Storage.getValue("current_conditions") as Dictionary;
    var hf = Application.Storage.getValue("hourly_forecast") as Array;
    var ok = cc["temperature"] == 22 && cc["highTemperature"] == 24 && cc["lowTemperature"] == -1
        && (hf[0] as Dictionary)["temperature"] == -1;
    var keys = [ "current_conditions", "hourly_forecast", "owm_forecast_high", "owm_forecast_low", "wx_last_update", "owm_forecast_last_update" ];
    for (var i = 0; i < keys.size(); i++) { Application.Storage.deleteValue(keys[i]); }
    Background.deleteTemporalEvent();
    return ok;
}

(:test)
function testOwmRainChanceIsRounded(logger as Test.Logger) as Boolean {
    // As Floats, 0.53 and 0.59 times 100 come out just under 53 and 59
    var format = Application.Properties.getValue("weatherFormat1V3") as String;
    Application.Properties.setValue("weatherFormat1V3", "x"); // so that "rain in X hours" is worked out too
    new OpenWeatherService().onForecastResponse(200, { "list" => [
        { "dt" => 1000, "pop" => 0.0f },
        { "dt" => 2000, "pop" => 0.53f },
        { "dt" => 3000, "pop" => 0.59f }
    ] });
    Application.Properties.setValue("weatherFormat1V3", format);
    var hf = Application.Storage.getValue("hourly_forecast") as Array;
    var rain = Application.Storage.getValue("rain_forecast") as Array;
    var ok = (hf[1] as Dictionary)["precipitationChance"] == 53
        && (hf[2] as Dictionary)["precipitationChance"] == 59
        && rain[2] == 53; // the chance when the rain starts
    var keys = [ "hourly_forecast", "rain_forecast", "wx_last_update" ];
    for (var i = 0; i < keys.size(); i++) { Application.Storage.deleteValue(keys[i]); }
    Background.deleteTemporalEvent();
    return ok;
}

(:test)
function testOwmForecastFailureIsSurfaced(logger as Test.Logger) as Boolean {
    Application.Storage.deleteValue("wx_error");
    new OpenWeatherService().onForecastResponse(500, null);
    var err = Application.Storage.getValue("wx_error") as String?;
    Application.Storage.deleteValue("wx_error");
    Background.deleteTemporalEvent();
    return err != null && err.equals("E05 FCST 500");
}

// Dec 31, 2026 10:08 PST device: Line1 E05 FCST -403, Line2 long
// MODERATE RAIN (pre-v1.0.19 display). -403 is Garmin
// NETWORK_RESPONSE_OUT_OF_MEMORY processing the forecast response,
// not HTTP 403. It is stored only after free-fallback exhaustion;
// v1.0.19 Line2 must abbreviate and carry the error suffix.
(:test)
function testOwmForecastMinus403IsSurfaced(logger as Test.Logger) as Boolean {
    Application.Storage.deleteValue("wx_error");
    Application.Storage.deleteValue("wx_error_code");
    var svc = new OpenWeatherService();
    svc.seedForecastFailureForTest(2, "KEY");
    svc.onForecastResponse(-403, null); // cnt 2 exhausted, surface
    var err = Application.Storage.getValue("wx_error") as String?;
    var line2 = WeatherDisplayHelper.formatSmartWeatherLineWet(
        501, 3, null, 1798740480, 1, 5);
    logger.debug("MINUS403 err=[" + (err == null ? "null" : err)
        + "] line2=[" + line2 + "]");
    Application.Storage.deleteValue("wx_error");
    Application.Storage.deleteValue("wx_error_code");
    Background.deleteTemporalEvent();
    return err != null && err.equals("E05 FCST -403")
        && line2.equals("MOD RAIN E05");
}

(:test)
function testOneCallPageFixture(logger as Test.Logger) as Boolean {
    var start = 1798617600;
    var page = {
        "lat" => 37.66, "lon" => -122.41, "timezone" => "America/Los_Angeles",
        "timezone_offset" => -28800,
        "data" => [
            {"dt" => start, "temp" => 10, "pop" => 0,
             "weather" => [{"id" => 800, "main" => "Clear"}],
             "wind_speed" => 2, "wind_deg" => 90, "uvi" => 1},
            {"dt" => start + 3600, "temp" => 11.4f, "pop" => 1,
             "weather" => [{"id" => 501, "main" => "Rain"}],
             "rain" => {"1h" => 2}}
        ],
        "prev" => "https://api.openweathermap.org/data/4.0/onecall/timeline/1h?cnt=4&lat=37.6600&lon=-122.4100&start=" + (start - 14400).toString() + "&appid=KEY",
        "next" => "http://api.openweathermap.org/data/4.0/onecall/timeline/1h?cnt=4&lat=37.6600&lon=-122.4100&start=" + (start + 7200).toString() + "&appid=KEY"
    } as Dictionary;
    var r = OpenWeatherService.parseOneCallPage(page, start, 0, 4);
    var entries = r[1] as Array;
    return r[0] == true && entries.size() == 2
        && (entries[0] as Dictionary)["precipitationChance"] == 0
        && (entries[1] as Dictionary)["precipitationChance"] == 100
        && (entries[1] as Dictionary)["temperature"] == 11
        && (entries[1] as Dictionary)["precipitationAmount"] == 2.0f
        && r[2] == start + 7200 && r[3] == 4 && r[4] == start + 3600;
}

(:test)
function testOneCallDuplicateGapAndBadNext(logger as Test.Logger) as Boolean {
    var start = 1798617600;
    var dup = {"data" => [
        {"dt" => start, "pop" => 0.1f},
        {"dt" => start, "pop" => 0.1f},
        {"dt" => start + 3600, "pop" => 0.2f}]} as Dictionary;
    var gap = {"data" => [
        {"dt" => start, "pop" => 0.1f},
        {"dt" => start + 7200, "pop" => 0.2f}]} as Dictionary;
    var badNext = {"data" => [{"dt" => start, "pop" => 0.1f}],
        "next" => "https://example.com/data/4.0/onecall/timeline/1h?cnt=4&start=" + (start + 3600).toString()} as Dictionary;
    var noProgress = {"data" => [{"dt" => start, "pop" => 0.1f}],
        "next" => "https://api.openweathermap.org/data/4.0/onecall/timeline/1h?cnt=4&start=" + start.toString() + "&appid=KEY"} as Dictionary;
    var empty = {"data" => []} as Dictionary;
    var missingDt = {"data" => [{"pop" => 0.1f}]} as Dictionary;
    return OpenWeatherService.parseOneCallPage(dup, start, 0, 4)[0] == true
        && (OpenWeatherService.parseOneCallPage(dup, start, 0, 4)[1] as Array).size() == 2
        && OpenWeatherService.parseOneCallPage(gap, start, 0, 4)[0] == false
        && OpenWeatherService.parseOneCallPage(badNext, start, 0, 4)[2] == 0
        && OpenWeatherService.parseOneCallPage(noProgress, start, 0, 4)[0] == false
        && OpenWeatherService.parseOneCallPage(empty, start, 0, 4)[0] == false
        && OpenWeatherService.parseOneCallPage(missingDt, start, 0, 4)[0] == false;
}

(:test)
function testOneCallNextHourFirstSlot(logger as Test.Logger) as Boolean {
    var start = 1798617600;
    var page = {"data" => [
        {"dt" => start + 3600, "pop" => 0.5f},
        {"dt" => start + 7200, "pop" => 0.5f}]} as Dictionary;
    var late = {"data" => [{"dt" => start + 7200, "pop" => 0.5f}]} as Dictionary;
    return OpenWeatherService.parseOneCallPage(page, start, 0, 4)[0] == true
        && OpenWeatherService.parseOneCallPage(late, start, 0, 4)[0] == false;
}

(:test)
function testRefine15TriggerBoundaries(logger as Test.Logger) as Boolean {
    var now = 1798617600;
    return OpenWeatherService.shouldRefine15([1, now + 7200, 0], now)
        && OpenWeatherService.shouldRefine15([0, now + 900, 80], now)
        && !OpenWeatherService.shouldRefine15([1, now + 7201, 0], now)
        && !OpenWeatherService.shouldRefine15([2, now + 3600, 0], now)
        && !OpenWeatherService.shouldRefine15(null, now)
        && OpenWeatherService.refineSlotCount() == 4
        && OpenWeatherService.refineStart(now + 7200) == now + 3600
        && OpenWeatherService.refineStart(now + 3600) == now;
}

(:test)
function testRefine15SnowTransitionAndFixture(logger as Test.Logger) as Boolean {
    var start = 1798617600;
    // Official 15min shape: data dt/temp/pop/weather/rain.1h/snow.1h,
    // next fully prepared URL. Snow id counts wet even at pop 0.4.
    var page = {"data" => [
        {"dt" => start, "temp" => 1, "pop" => 0.4f,
         "weather" => [{"id" => 601, "main" => "Snow"}],
         "snow" => {"1h" => 1}},
        {"dt" => start + 900, "temp" => 1, "pop" => 0.4f,
         "weather" => [{"id" => 600, "main" => "Snow"}]},
        {"dt" => start + 1800, "temp" => 2, "pop" => 0,
         "weather" => [{"id" => 800, "main" => "Clear"}]}],
        "next" => "http://api.openweathermap.org/data/4.0/onecall/timeline/15min?cnt=4&start=" + (start + 2700).toString() + "&appid=KEY"} as Dictionary;
    var r = OpenWeatherService.parseOneCallPageStep(page, start, 0, 4, 900, "15min");
    var entries = r[1] as Array;
    var tr = OpenWeatherService.transitionFromEntries(entries, 0);
    var badNext = {"data" => [{"dt" => start, "pop" => 0}],
        "next" => "https://api.openweathermap.org/data/4.0/onecall/timeline/1h?cnt=4&start=" + (start + 900).toString()} as Dictionary;
    return r[0] == true && entries.size() == 3
        && (entries[0] as Dictionary)["wet"] == 1
        && tr != null && tr[0] == 1 && tr[1] == start + 1800
        && OpenWeatherService.parseOneCallPageStep(badNext, start, 0, 4, 900, "15min")[2] == 0;
}

(:test)
function testRefine15RainStart(logger as Test.Logger) as Boolean {
    var start = 1798617600;
    var entries = [
        {"forecastTime" => start, "wet" => 0, "precipitationChance" => 10},
        {"forecastTime" => start + 900, "wet" => 0, "precipitationChance" => 20},
        {"forecastTime" => start + 1800, "wet" => 1, "precipitationChance" => 80}
    ] as Array;
    var tr = OpenWeatherService.transitionFromEntries(entries, 0);
    return tr != null && tr[0] == 0 && tr[1] == start + 1800 && tr[2] == 80;
}

(:test)
function testRefine15TransitionHourOnly(logger as Test.Logger) as Boolean {
    var start = 1798617600;
    // Rain starts in hour [start+3600,start+7200): fetch that hour only.
    var entries = [
        {"forecastTime" => start + 3600, "wet" => 0, "precipitationChance" => 10},
        {"forecastTime" => start + 4500, "wet" => 0, "precipitationChance" => 20},
        {"forecastTime" => start + 5400, "wet" => 1, "precipitationChance" => 80},
        {"forecastTime" => start + 6300, "wet" => 1, "precipitationChance" => 90}
    ] as Array;
    var tr = OpenWeatherService.refinedTransition(entries, [0, start + 7200, 80]);
    // Dry transition, first slot already dry.
    var dry = OpenWeatherService.refinedTransition([
        {"forecastTime" => start, "wet" => 0, "precipitationChance" => 0}
    ] as Array, [1, start + 3600, 0]);
    // No flip in transition hour: keep hourly boundary.
    var none = OpenWeatherService.refinedTransition([
        {"forecastTime" => start, "wet" => 0, "precipitationChance" => 10},
        {"forecastTime" => start + 2700, "wet" => 0, "precipitationChance" => 20}
    ] as Array, [0, start + 3600, 80]);
    return tr[0] == 0 && tr[1] == start + 5400 && tr[2] == 80
        && dry[0] == 1 && dry[1] == start
        && none[0] == 0 && none[1] == start + 3600;
}

(:testonly)
function makeTransitionEntry(t as Number, wet as Number, pop as Number) as Dictionary {
    var e = {} as Dictionary;
    e["forecastTime"] = t; e["wet"] = wet; e["precipitationChance"] = pop;
    return e;
}

(:test)
function testEveningMistRainTomorrowTransition(logger as Test.Logger) as Boolean {
    // Dec 29 18:12 PST, mist/dry tonight, rain tomorrow 07:00.
    // Near entries cover 12h to 06:00; stored tomorrow segment has 07:00.
    var now = 1798596720;
    var start = 1798596000;
    var entries = [] as Array;
    for (var i = 0; i < 12; i++) {
        entries.add(makeTransitionEntry(start + i * 3600, 0, 20));
    }
    var tomorrow = [1798617600, 0, 0, 80, start + 13 * 3600, 3, 0] as Array;
    var tr = OpenWeatherService.resolveTransition(entries, tomorrow, null, now, 3600, -1);
    var line = WeatherDisplayHelper.formatSmartWeatherLine(701, 8, tr, now);
    return tr != null && tr[0] == 0 && tr[1] == start + 13 * 3600
        && line.equals("MIST RAIN 13H") && line.length() <= 17
        && FetchPolicy.adaptiveForecastInterval(now, tr[1] as Number, 900) == 14400
        && checkWetTonightDryTomorrowBeyondSleep()
        && checkNearFetchStoredTomorrowAndExisting()
        && checkNoTransitionFullHorizon()
        && checkOneCallCurrentParseLightRain()
        && checkHeavyRainDrySuffixDec29Evening()
        && checkTransitionNeedsForecastMismatch();
}

(:testonly)
function checkWetTonightDryTomorrowBeyondSleep() as Boolean {
    var start = 1798596000;
    var entries = [] as Array;
    for (var i = 0; i < 20; i++) {
        entries.add(makeTransitionEntry(start + i * 3600, i < 14 ? 1 : 0, i < 14 ? 80 : 10));
    }
    var tr = OpenWeatherService.resolveTransition(entries, null, null, start, 3600, -1);
    var line = WeatherDisplayHelper.formatSmartWeatherLine(500, 14, tr, start);
    return tr != null && tr[0] == 1 && tr[1] == start + 14 * 3600
        && line.equals("LT RAIN DRY 14H");
}

(:testonly)
function checkNearFetchStoredTomorrowAndExisting() as Boolean {
    var now = 1000000;
    var dry = [] as Array;
    var wet = [] as Array;
    for (var i = 0; i < 12; i++) {
        dry.add(makeTransitionEntry(now + i * 3600, 0, 10));
        wet.add(makeTransitionEntry(now + i * 3600, 1, 80));
    }
    var tomorrow = [now, 0, 0, 90, now + 13 * 3600, 4, now + 15 * 3600] as Array;
    var rain = OpenWeatherService.resolveTransition(dry, tomorrow, null, now, 3600, -1);
    var dryAt = OpenWeatherService.resolveTransition(wet, tomorrow, null, now, 3600, -1);
    // Existing full-horizon transition beyond near coverage wins over
    // tomorrow segment (overnight precipitation before tomorrow window).
    var overnight = OpenWeatherService.resolveTransition(
        dry, tomorrow, [0, now + 12 * 3600 + 1800, 70] as Array, now, 3600, -1);
    // Existing transition inside near coverage but absent in new entries
    // is stale and must not override stored tomorrow.
    var stale = OpenWeatherService.resolveTransition(
        dry, tomorrow, [0, now + 6 * 3600, 70] as Array, now, 3600, -1);
    return rain != null && rain[0] == 0 && rain[1] == now + 13 * 3600
        && dryAt != null && dryAt[0] == 1 && dryAt[1] == now + 15 * 3600
        && overnight != null && overnight[1] == now + 12 * 3600 + 1800
        && stale != null && stale[1] == now + 13 * 3600;
}

(:testonly)
function checkNoTransitionFullHorizon() as Boolean {
    var now = 1000000;
    var entries = [] as Array;
    for (var i = 0; i < 31; i++) {
        entries.add(makeTransitionEntry(now + i * 3600, 0, 10));
    }
    var tr = OpenWeatherService.resolveTransition(entries, null, null, now, 3600, -1);
    return tr != null && tr[0] == 2
        && WeatherDisplayHelper.formatSmartWeatherLine(701, 8, tr, now).equals("MIST");
}

(:testonly)
function checkOneCallCurrentParseLightRain() as Boolean {
    var rec = {} as Dictionary;
    rec["dt"] = 1798596900; rec["temp"] = 12.8f; rec["feels_like"] = 12.0f;
    rec["humidity"] = 88; rec["uvi"] = 0.1f;
    rec["wind_speed"] = 3.0f; rec["wind_deg"] = 180;
    var rain = {} as Dictionary; rain["1h"] = 0.75f; rec["rain"] = rain;
    var w = {} as Dictionary; w["id"] = 500; rec["weather"] = [w] as Array;
    var data = {} as Dictionary; data["data"] = [rec] as Array;
    var parsed = OpenWeatherService.parseOneCallPageStep(
        data, 1798596900, 0, 1, 3600, "current");
    var entries = parsed[1] as Array;
    return parsed[0] == true && entries.size() == 1
        && entries[0]["owmConditionId"] == 500
        && entries[0]["precipitationAmount"] == 0.75f;
}

(:testonly)
function checkHeavyRainDrySuffixDec29Evening() as Boolean {
    // Dec 29 20:20 PST photo: HEAVY RAIN, TMRW RAIN 7AM, suffix
    // missing. Forecast wet 20:00-03:00, dry 04:00-06:00, rain 07:00.
    // Expected HVY RAIN DRY 8H, with rain-start stored as next flip.
    var now = 1798604400;
    var start = 1798603200;
    var entries = [] as Array;
    for (var i = 0; i < 12; i++) {
        var wet = (i < 8 || i >= 11) ? 1 : 0;
        entries.add(makeTransitionEntry(start + i * 3600, wet, wet == 1 ? 90 : 0));
    }
    var tomorrow = [1798617600, 0, 0, 80, start + 11 * 3600, 3, 0] as Array;
    var existing = [0, start, 80] as Array;
    var tr = OpenWeatherService.resolveTransition(
        entries, tomorrow, existing, now, 3600, 1);
    var line = WeatherDisplayHelper.formatSmartWeatherLine(502, 15, tr, now);
    // Current heavy rain wins over current-hour forecast mist/dry:
    // no false dry at 21:00, dry transition remains 04:00.
    var mistFirst = [] as Array;
    for (var i = 0; i < 12; i++) {
        var wet2 = (i >= 1 && i < 8) || i >= 11 ? 1 : 0;
        mistFirst.add(makeTransitionEntry(start + i * 3600, wet2, wet2 == 1 ? 90 : 0));
    }
    var tr2 = OpenWeatherService.resolveTransition(
        mistFirst, tomorrow, existing, now, 3600, 1);
    // Display skips past rain-start and future wrong-kind rain-start
    // while current condition is heavy rain.
    var pastFirst = [0, start, 80, 1, start + 8 * 3600, 0] as Array;
    var wrongFirst = [0, start + 11 * 3600, 80, 1, start + 8 * 3600, 0] as Array;
    return tr != null && tr.size() == 6
        && tr[0] == 1 && tr[1] == start + 8 * 3600
        && tr[3] == 0 && tr[4] == start + 11 * 3600
        && line.equals("HVY RAIN DRY 8H")
        && tr2 != null && tr2[0] == 1 && tr2[1] == start + 8 * 3600
        && WeatherDisplayHelper.formatSmartWeatherLine(
            502, 15, pastFirst, now).equals("HVY RAIN DRY 8H")
        && WeatherDisplayHelper.formatSmartWeatherLine(
            502, 15, wrongFirst, now).equals("HVY RAIN DRY 8H")
        && WeatherDisplayHelper.formatRainForecast(pastFirst, now).equals("DRY IN 8H");
}

(:testonly)
function checkTransitionNeedsForecastMismatch() as Boolean {
    var now = 1798604400;
    var past = [0, now - 1200, 80] as Array;
    var wrongKind = [0, now + 11 * 3600, 80] as Array;
    var undecided = [3, now + 12 * 3600, 0] as Array;
    var good = [0, now - 1200, 80, 1, now + 8 * 3600, 0] as Array;
    return FetchPolicy.transitionNeedsForecast(past, 1, now, 0)
        && FetchPolicy.transitionNeedsForecast(wrongKind, 1, now, 0)
        && FetchPolicy.transitionNeedsForecast(undecided, 1, now, 0)
        && FetchPolicy.transitionNeedsForecast(null, 1, now, 0)
        && !FetchPolicy.transitionNeedsForecast(good, 1, now, 0)
        && !FetchPolicy.transitionNeedsForecast(past, 1, now, now - 1800)
        && FetchPolicy.transitionNeedsForecast(past, 1, now, now - 3600)
        && !FetchPolicy.transitionNeedsForecast(past, -1, now, 0)
        && OpenWeatherService.currentWetFromDictionary(
            {"owmConditionId" => 502} as Dictionary) == 1
        && OpenWeatherService.currentWetFromDictionary(
            {"owmConditionId" => 701} as Dictionary) == 0;
}

// Dec 31, 2026 08:29 PST device: top 50F 05:00, Line1 ERR E09 TMRW,
// Line2 MODERATE RAIN no dry suffix. Live One Call next URL is http://;
// https-only parsing aborted pagination after 4 slots. Exact storage
// before: current 501 only, no rain_forecast/tomorrow_weather.
(:test)
function testDec31HttpNextTomorrowAndDrySuffix(logger as Test.Logger) as Boolean {
    var now = 1798734540; // Dec 31, 2026 08:29 PST
    var start = 1798732800; // 08:00 PST
    var before = WeatherDisplayHelper.formatSmartWeatherLine(501, 3, null, now);
    var page = {"data" => [
        {"dt" => start, "pop" => 0.74f, "weather" => [{"id" => 500}]},
        {"dt" => start + 3600, "pop" => 1, "weather" => [{"id" => 500}]},
        {"dt" => start + 7200, "pop" => 0.55f, "weather" => [{"id" => 803}]},
        {"dt" => start + 10800, "pop" => 0.49f, "weather" => [{"id" => 500}]}],
        "next" => "http://api.openweathermap.org/data/4.0/onecall/timeline/1h?cnt=4&lat=37.6614&lon=-122.4190&start="
            + (start + 14400).toString() + "&appid=KEY"} as Dictionary;
    var parsed = OpenWeatherService.parseOneCallPage(page, start, 0, 4);
    if (parsed[0] != true || parsed[2] != start + 14400 || parsed[3] != 4) {
        return false;
    }
    // Full horizon shape live that morning: wet through 11:00 PST,
    // dry 12:00, tomorrow dry until rain 11:00 Jan 1.
    var entries = [] as Array;
    for (var i = 0; i < 38; i++) {
        var t = start + i * 3600;
        var wet = (i <= 3 || i == 27 || i == 28 || i == 29) ? 1 : 0;
        var e = makeTransitionEntry(t, wet, wet == 1 ? 80 : 10);
        e["condition"] = wet == 1 ? 3 : 20;
        e["owmConditionId"] = wet == 1 ? 501 : 804;
        entries.add(e);
    }
    var tr = OpenWeatherService.resolveTransition(entries, null, null, now, 3600, 1);
    var tomorrow = RainForecast.tomorrowFromEntries(entries, now, -28800);
    var line2 = WeatherDisplayHelper.formatSmartWeatherLine(501, 3, tr, now);
    var line1 = tomorrow == null ? "" : WeatherDisplayHelper.formatTomorrowWeatherLine(
        tomorrow, tomorrow[0] as Number, -28800);
    logger.debug("DEC31 before=[" + before + "] L1=[" + line1 + "] L2=[" + line2 + "]");
    return before.equals("MOD RAIN E05")
        && tr != null && tr[0] == 1 && tr[1] == start + 4 * 3600
        && line2.equals("MOD RAIN DRY 4H")
        && tomorrow != null && line1.equals("TMRW RAIN 11AM");
}


// Dec 31, 2026 11:48 PST device: Line1 ERR E09 TMRW, Line2
// LT RAIN DRY 4H, date fixed. Live free fallback cnt8 exactly gives
// wet 13:00 -> dry 16:00 (DRY 4H) and tomorrow coverage only to
// Jan 1 10:00, rejected by tomorrow coverage validation. One Call
// pagination must therefore have failed before completion; retained
// full dictionaries for 35 hourly entries are the memory suspect in
// the 64KB background process. Compact entries after the first 8
// must still resolve transition + tomorrow.
(:test)
function testDec31FallbackDry4TomorrowE09CompactOneCall(logger as Test.Logger) as Boolean {
    var now = 1798746480; // Dec 31, 2026 11:48 PST
    var start = 1798743600; // 11:00 PST
    var free = [] as Array;
    for (var i = 0; i < 8; i++) {
        var wet = i == 0 ? 1 : 0;
        var e = makeTransitionEntry(start + (2 + i * 3) * 3600,
            wet, wet == 1 ? 20 : 10);
        e["condition"] = wet == 1 ? 14 : 20;
        e["owmConditionId"] = wet == 1 ? 500 : 804;
        free.add(e);
    }
    var freeTr = OpenWeatherService.resolveTransition(free, null, null, now, 10800, 1);
    var freeTomorrow = RainForecast.tomorrowFromEntries(free, now, -28800);
    var freeLine2 = WeatherDisplayHelper.formatSmartWeatherLine(500, 14, freeTr, now);

    var entries = [] as Array;
    for (var i = 0; i < 35; i++) {
        var t = start + i * 3600;
        var wet2 = (i == 0 || (i >= 24 && i <= 26)) ? 1 : 0;
        if (i < 8) {
            var d = makeTransitionEntry(t, wet2, wet2 == 1 ? 80 : 10);
            d["condition"] = wet2 == 1 ? 14 : 20;
            d["owmConditionId"] = wet2 == 1 ? 500 : 804;
            d["temperature"] = 10;
            entries.add(d);
        } else {
            entries.add([t, wet2, wet2 == 1 ? 80 : 10,
                wet2 == 1 ? 14 : 20, 10] as Array);
        }
    }
    var tr = OpenWeatherService.resolveTransition(entries, null, null, now, 3600, 1);
    var tomorrow = RainForecast.tomorrowFromEntries(entries, now, -28800);
    var line1 = tomorrow == null ? "" : WeatherDisplayHelper.formatTomorrowWeatherLine(
        tomorrow, tomorrow[0] as Number, -28800);
    var line2 = WeatherDisplayHelper.formatSmartWeatherLine(500, 14, tr, now);
    logger.debug("DEC31_1148 freeL2=[" + freeLine2 + "] L1=[" + line1
        + "] L2=[" + line2 + "]");
    return freeLine2.equals("LT RAIN DRY 4H") && freeTomorrow == null
        && tr != null && tr[0] == 1 && tr[1] == start + 3600
        && line2.equals("LT RAIN DRY 12M")
        && tomorrow != null && line1.equals("TMRW RAIN 11AM")
        && FetchPolicy.hourlySlotCount(now, -28800, -1, -1) == 35;
}
