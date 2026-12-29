import Toybox.Lang;
import Toybox.Test;

(:test)
function testFetchPolicyIntervals(logger as Test.Logger) as Boolean {
    return FetchPolicy.effectiveInterval(900, 32.0f, false, 20, false) == 900
        && FetchPolicy.effectiveInterval(900, 32.0f, false, 0, false) == 3600
        && FetchPolicy.effectiveInterval(900, 32.0f, false, 0, true) == 900
        && FetchPolicy.effectiveInterval(900, 20.0f, false, 20, true) == 3600
        && FetchPolicy.effectiveInterval(900, 20.0f, true, 20, true) == 900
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
    var entries = [
        {"forecastTime" => midnight + 30 * 3600, "precipitationChance" => 80, "condition" => 3},
        {"forecastTime" => midnight + 33 * 3600, "precipitationChance" => 20, "condition" => 20}
    ] as Array;
    var tomorrow = RainForecast.tomorrowFromEntries(entries, midnight + 12 * 3600, -8 * 3600);
    return tomorrow != null && (tomorrow as Array)[4] == midnight + 30 * 3600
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
        && !FetchPolicy.shouldFallbackToEight(7, false);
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
