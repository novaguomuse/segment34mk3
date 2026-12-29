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
