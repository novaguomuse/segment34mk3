import Toybox.Lang;
import Toybox.Test;

(:test)
function testFetchPolicyIntervals(logger as Test.Logger) as Boolean {
    // Current at configured 15min non-clear; clear/no-precip or low battery hourly.
    // configured longer than an hour still wins.
    return FetchPolicy.effectiveInterval(900, 32.0f, false, 20, false) == 900
        && FetchPolicy.effectiveInterval(900, 32.0f, false, 0, false) == 3600
        && FetchPolicy.effectiveInterval(900, 32.0f, false, 0, true) == 900
        && FetchPolicy.effectiveInterval(900, 10.0f, false, 20, true) == 3600
        && FetchPolicy.effectiveInterval(900, 11.0f, false, 20, true) == 900
        && FetchPolicy.effectiveInterval(900, 10.0f, true, 20, true) == 900
        && FetchPolicy.effectiveInterval(7200, 10.0f, false, 0, false) == 7200;
}

(:test)
function testFetchPolicySleepResume(logger as Test.Logger) as Boolean {
    // Local midnight epoch with UTC-8: 2026-12-30 00:00 PST.
    var midnight = 1798617600;
    var tz = -8 * 3600;
    var sleep = 22 * 3600;
    var wake = 7 * 3600;
    return FetchPolicy.sleepResumeTime(midnight + 23 * 3600, tz, sleep, wake)
            == midnight + 30 * 3600
        && FetchPolicy.sleepResumeTime(midnight + 5 * 3600, tz, sleep, wake)
            == midnight + 6 * 3600
        && FetchPolicy.sleepResumeTime(midnight + 6 * 3600, tz, sleep, wake) == 0
        && FetchPolicy.sleepResumeTime(midnight + 12 * 3600, tz, sleep, wake) == 0;
}

(:test)
function testTomorrowFromOwmEntries(logger as Test.Logger) as Boolean {
    var midnight = 1798617600;
    // Tomorrow window is midnight+29h..+46h (05:00..22:00 local).
    // Partial coverage (only +30h/+33h) is rejected since v1.0.11;
    // slots must reach near both window edges.
    var partial = [
        {"forecastTime" => midnight + 30 * 3600, "precipitationChance" => 80, "condition" => 3},
        {"forecastTime" => midnight + 33 * 3600, "precipitationChance" => 20, "condition" => 20}
    ] as Array;
    var entries = [] as Array;
    for (var i = 0; i < partial.size(); i++) { entries.add(partial[i]); }
    for (var h = 36; h <= 45; h += 3) {
        entries.add({"forecastTime" => midnight + h * 3600,
            "precipitationChance" => 10, "condition" => 20});
    }
    var tomorrow = RainForecast.tomorrowFromEntries(entries, midnight + 12 * 3600, -8 * 3600);
    return RainForecast.tomorrowFromEntries(partial, midnight + 12 * 3600, -8 * 3600) == null
        && tomorrow != null && (tomorrow as Array)[4] == midnight + 30 * 3600
        && (tomorrow as Array)[6] == midnight + 33 * 3600;
}

(:test)
function testDynamicForecastSlotCount(logger as Test.Logger) as Boolean {
    var midnight = 1798617600;
    var tz = -8 * 3600;
    var sleep = 22 * 3600;
    var wake = 7 * 3600;
    // 15:00 today to 22:00 tomorrow = 31h -> 11 slots.
    // 06:00 today to 22:00 tomorrow = 40h -> 14 slots.
    // 21:00 today to 22:00 tomorrow = 25h -> 9 slots, floored by ceil.
    // 23:00 today: tomorrow sleep is 23h away -> minimum 8 slots.
    return FetchPolicy.forecastSlotCount(midnight + 15 * 3600, tz, sleep, wake) == 11
        && FetchPolicy.forecastSlotCount(midnight + 6 * 3600, tz, sleep, wake) == 14
        && FetchPolicy.forecastSlotCount(midnight + 21 * 3600, tz, sleep, wake) == 9
        && FetchPolicy.forecastSlotCount(midnight + 23 * 3600, tz, sleep, wake) == 8
        && FetchPolicy.forecastSlotCount(midnight + 12 * 3600, tz, -1, wake) == 8;
}

(:test)
function testDynamicForecastHorizonAndEstimate(logger as Test.Logger) as Boolean {
    var midnight = 1798617600;
    var tz = -8 * 3600;
    return FetchPolicy.tomorrowSleepStart(midnight + 15 * 3600, tz, 22 * 3600)
            == midnight + 46 * 3600
        && FetchPolicy.todaySleepStart(midnight + 15 * 3600, tz, 22 * 3600)
            == midnight + 22 * 3600
        && FetchPolicy.estimatedForecastBytes(8) == 4122
        && FetchPolicy.estimatedForecastBytes(14) == 6990;
}

(:test)
function testForecastFallbackDecision(logger as Test.Logger) as Boolean {
    return FetchPolicy.shouldFallbackToEight(14, false)
        && !FetchPolicy.shouldFallbackToEight(14, true)
        && !FetchPolicy.shouldFallbackToEight(8, false)
        && !FetchPolicy.shouldFallbackToEight(7, false)
        // -403/-402 halve payload 8 -> 4 -> 2 -> give up.
        && FetchPolicy.nextFreeFallbackCnt(8, -403, false) == 4
        && FetchPolicy.nextFreeFallbackCnt(4, -403, true) == 2
        && FetchPolicy.nextFreeFallbackCnt(2, -403, true) == 0
        && FetchPolicy.nextFreeFallbackCnt(8, -402, false) == 4
        && FetchPolicy.nextFreeFallbackCnt(14, 500, false) == 8
        && FetchPolicy.nextFreeFallbackCnt(8, 500, false) == 0;
}

(:test)
function testTomorrowWindowWakeMinusOneToSleep(logger as Test.Logger) as Boolean {
    var midnight = 1798617600;
    var window = RainForecast.tomorrowWindowForSchedule(
        midnight + 15 * 3600, -8 * 3600, 22 * 3600, 7 * 3600);
    return window[0] == midnight + 24 * 3600
        && window[1] == midnight + 30 * 3600
        && window[2] == midnight + 46 * 3600;
}

(:test)
function testFailureRetryOnceThenNormalInterval(logger as Test.Logger) as Boolean {
    var first = FetchPolicy.failureDecision(false, 900);
    var second = FetchPolicy.failureDecision(true, 900);
    var hourly = FetchPolicy.failureDecision(true, 3600);
    return first[0] == 300 && first[1] == true
        && second[0] == 900 && second[1] == false
        && hourly[0] == 3600 && hourly[1] == false;
}

(:test)
function testForecastHourlyInterval(logger as Test.Logger) as Boolean {
    // Configured 15m non-clear: forecast hourly, current 15m.
    // Configured >1h: forecast follows configured, never shorter.
    // Clear/low-battery effective hourly: forecast hourly.
    // Effective longer than configured wins.
    return FetchPolicy.forecastInterval(900, 900) == 3600
        && FetchPolicy.forecastInterval(7200, 7200) == 7200
        && FetchPolicy.forecastInterval(900, 3600) == 3600
        && FetchPolicy.forecastInterval(900, 7200) == 7200
        && FetchPolicy.forecastInterval(1800, 1800) == 3600;
}

(:test)
function testForecastDueBoundaries(logger as Test.Logger) as Boolean {
    var last = 1000000;
    return FetchPolicy.forecastDue(last, 0, 3600)
        && !FetchPolicy.forecastDue(last + 3599, last, 3600)
        && FetchPolicy.forecastDue(last + 3600, last, 3600)
        && FetchPolicy.forecastDue(last + 3601, last, 3600)
        && !FetchPolicy.forecastDue(last + 900, last, 3600)
        && FetchPolicy.forecastDue(last - 1, last, 3600);
}

(:test)
function testOneCallCap500(logger as Test.Logger) as Boolean {
    var day = 20000; var now = day * 86400 + 3600;
    var a = FetchPolicy.oneCallDecision(day, 499, now);
    var b = FetchPolicy.oneCallDecision(day, 500, now);
    var c = FetchPolicy.oneCallDecision(day, 500, now + 86400);
    var back = FetchPolicy.oneCallDecision(day, 500, now - 86400);
    var fresh = FetchPolicy.oneCallDecision(0, 0, now);
    return a[0] == true && a[2] == 500
        && b[0] == false && b[2] == 500
        && c[0] == true && c[1] == day + 1 && c[2] == 1
        && back[0] == false && back[1] == day && back[2] == 500
        && fresh[0] == true && fresh[2] == 1;
}

(:test)
function testHourlySlotCountAndEstimate(logger as Test.Logger) as Boolean {
    var midnight = 1798617600; var tz = -8 * 3600;
    return FetchPolicy.hourlySlotCount(midnight + 15 * 3600, tz, 22 * 3600, 7 * 3600) == 31
        && FetchPolicy.hourlySlotCount(midnight + 6 * 3600, tz, 22 * 3600, 7 * 3600) == 40
        && FetchPolicy.hourlySlotCount(midnight, tz, -1, 7 * 3600) == 24
        && FetchPolicy.oneCallPageCnt() == 4
        && FetchPolicy.oneCallPageCount(31) == 8
        && FetchPolicy.oneCallPageCount(40) == 10
        && FetchPolicy.oneCallPageCount(24) == 6
        && FetchPolicy.oneCallPageCount(10) == 3
        && FetchPolicy.oneCallPageCount(0) == 0
        && FetchPolicy.estimatedOneCallBytes(3) == 3287
        && FetchPolicy.estimatedOneCallBytes(4) == 4231
        && FetchPolicy.estimatedOneCallBytes(5) == 5167
        && FetchPolicy.estimatedOneCallBytes(20) == 19190;
}

(:test)
function testHourlyTomorrowAndTransition(logger as Test.Logger) as Boolean {
    var midnight = 1798617600;
    var entries = [] as Array;
    for (var i = 0; i < 16; i++) {
        entries.add({"forecastTime" => midnight + (30 + i) * 3600,
            "precipitationChance" => (i == 2 || i == 3) ? 80 : 10,
            "condition" => 3});
    }
    var tomorrow = RainForecast.tomorrowFromEntriesInWindow(entries,
        RainForecast.tomorrowWindowForSchedule(midnight + 15 * 3600,
            -8 * 3600, 22 * 3600, 7 * 3600));
    var rf = new RainForecast();
    rf.feed(midnight, 10); rf.feed(midnight + 3600, 80);
    var res = rf.resultWithSlot(3600);
    return tomorrow != null && (tomorrow as Array)[4] == midnight + 32 * 3600
        && (tomorrow as Array)[6] == midnight + 34 * 3600
        && res != null && (res as Array)[1] == midnight + 3600;
}

(:test)
function testAdaptiveForecastInterval(logger as Test.Logger) as Boolean {
    var now = 1000000;
    // Precipitation transition (rain/snow/hail/etc) <=2h: hourly.
    // 2-6h: 2h capped to land by transition-2h. >6h/none: 4h capped.
    return FetchPolicy.adaptiveForecastInterval(now, now + 3600, 900) == 3600
        && FetchPolicy.adaptiveForecastInterval(now, now + 7200, 900) == 3600
        && FetchPolicy.adaptiveForecastInterval(now, now - 3600, 900) == 3600
        && FetchPolicy.adaptiveForecastInterval(now, now + 3 * 3600, 900) == 3600
        && FetchPolicy.adaptiveForecastInterval(now, now + 4 * 3600, 900) == 7200
        && FetchPolicy.adaptiveForecastInterval(now, now + 6 * 3600, 900) == 7200
        && FetchPolicy.adaptiveForecastInterval(now, now + 7 * 3600, 900) == 14400
        && FetchPolicy.adaptiveForecastInterval(now, now + 12 * 3600, 900) == 14400
        && FetchPolicy.adaptiveForecastInterval(now, 0, 900) == 14400
        && FetchPolicy.adaptiveForecastInterval(now, now + 3600, 7200) == 7200
        && FetchPolicy.adaptiveForecastInterval(now, 0, 7200) == 14400;
}

(:test)
function testForecastPlanSegments(logger as Test.Logger) as Boolean {
    var now = 1000000;
    var last = now - 3600;
    var near = FetchPolicy.forecastPlan(now, last, now + 3600, 900, true, false);
    var nearStaleTomorrow = FetchPolicy.forecastPlan(
        now, last, now + 3600, 900, false, false);
    var notDue = FetchPolicy.forecastPlan(
        now, now - 1800, now + 3600, 900, true, false);
    var distant = FetchPolicy.forecastPlan(
        now, now - 14400, now + 12 * 3600, 900, true, false);
    var none = FetchPolicy.forecastPlan(now, now - 14400, 0, 900, true, false);
    var forced = FetchPolicy.forecastPlan(now, now, now + 3600, 900, true, true);
    var first = FetchPolicy.forecastPlan(now, 0, 0, 900, false, false);
    var mid = FetchPolicy.forecastPlan(
        now, now - 7200, now + 5 * 3600, 900, true, false);
    var wakeStaleTomorrow = FetchPolicy.forecastPlan(
        now, now - 300, now + 34 * 3600, 900, false, false);
    var dry34 = WeatherDisplayHelper.formatSmartWeatherLine(
        502, 15, [1, now + 34 * 3600, 0] as Array, now);
    return wakeStaleTomorrow[0] == true && wakeStaleTomorrow[1] == true
        && dry34.equals("HVY RAIN DRY 34H")
        && near[0] == true && near[1] == false
        && nearStaleTomorrow[0] == true && nearStaleTomorrow[1] == true
        && notDue[0] == false
        && distant[0] == true && distant[1] == true
        && none[0] == true && none[1] == true
        && forced[0] == true && forced[1] == true
        && first[0] == true && first[1] == true
        && mid[0] == true && mid[1] == false;
}

(:test)
function testNearSlotCount(logger as Test.Logger) as Boolean {
    var midnight = 1798617600; var tz = -8 * 3600;
    // 06:00 to sleep 22:00 = 16; 15:00 = 7 clamped 12; 21:00 clamped 12.
    return FetchPolicy.nearSlotCount(midnight + 6 * 3600, tz, 22 * 3600, 7 * 3600) == 16
        && FetchPolicy.nearSlotCount(midnight + 15 * 3600, tz, 22 * 3600, 7 * 3600) == 12
        && FetchPolicy.nearSlotCount(midnight + 21 * 3600, tz, 22 * 3600, 7 * 3600) == 12
        && FetchPolicy.nearSlotCount(midnight, tz, -1, 7 * 3600) == 24;
}

(:test)
function testTomorrowSnowWetByCondition(logger as Test.Logger) as Boolean {
    var midnight = 1798617600;
    // Full window coverage (+30h..+45h hourly); partial coverage is
    // rejected since v1.0.11. Snow-wet first two slots, dry after.
    var entries = [] as Array;
    for (var i = 0; i < 16; i++) {
        var e = {} as Dictionary;
        e["forecastTime"] = midnight + (30 + i) * 3600;
        e["precipitationChance"] = i < 2 ? 20 : 10;
        e["condition"] = i < 2 ? 16 : 0;
        e["owmConditionId"] = i < 2 ? 600 : 800;
        e["wet"] = i < 2 ? 1 : 0;
        entries.add(e);
    }
    var tomorrow = RainForecast.tomorrowFromEntriesInWindow(entries,
        RainForecast.tomorrowWindowForSchedule(midnight + 15 * 3600,
            -8 * 3600, 22 * 3600, 7 * 3600));
    return tomorrow != null && (tomorrow as Array)[4] == midnight + 30 * 3600
        && (tomorrow as Array)[6] == midnight + 32 * 3600
        && checkFetchPlanIndependentCurrentForecast()
        && checkCurrentConditionWinsOverHourlySlot();
}

(:testonly)
function checkFetchPlanIndependentCurrentForecast() as Boolean {
    var now = 1000000;
    // Configured current 15min due, forecast 1h ago transition 12h: not due.
    var currentOnly = FetchPolicy.fetchPlan(now, now - 900, now - 3600,
        now + 12 * 3600, 900, 900, true, false);
    // Current 5min ago not due, forecast 4h ago due full.
    var forecastOnly = FetchPolicy.fetchPlan(now, now - 300, now - 14400,
        now + 12 * 3600, 900, 900, true, false);
    // Neither due: next is current in 600s, before forecast.
    var neither = FetchPolicy.fetchPlan(now, now - 300, now - 3600,
        now + 12 * 3600, 900, 900, true, false);
    // Clear/low-battery effective current hourly passed in.
    var hourlyCurrent = FetchPolicy.fetchPlan(now, now - 900, now - 3600,
        now + 12 * 3600, 900, 3600, true, false);
    return currentOnly[0] == true && currentOnly[1] == false
        && forecastOnly[0] == false && forecastOnly[1] == true
        && forecastOnly[2] == true
        && neither[0] == false && neither[1] == false && neither[3] == 600
        && hourlyCurrent[0] == false && hourlyCurrent[1] == false;
}

(:testonly)
function checkCurrentConditionWinsOverHourlySlot() as Boolean {
    var now = 1798596900;
    var chosenId = WeatherStorage.chooseConditionId(500, 701);
    var line = WeatherDisplayHelper.formatSmartWeatherLine(
        chosenId, 14, [1, now + 10 * 3600, 0] as Array, now);
    return chosenId == 500 && line.equals("LT RAIN DRY 10H")
        && WeatherStorage.chooseConditionId(null, 701) == 701;
}
