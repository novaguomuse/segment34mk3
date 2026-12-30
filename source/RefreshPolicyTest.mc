import Toybox.Lang;
import Toybox.Test;

(:test)
function testMinuteRefreshBoundary(logger as Test.Logger) as Boolean {
    return RefreshPolicy.isDue(-1, 1000, 60)
        && !RefreshPolicy.isDue(1000, 1000, 60)
        && !RefreshPolicy.isDue(1000, 1059, 60)
        && RefreshPolicy.isDue(1000, 1060, 60)
        && RefreshPolicy.isDue(1000, 1061, 60)
        && RefreshPolicy.isDue(1000, 999, 60);
}

(:test)
function testHourlyRefreshBoundary(logger as Test.Logger) as Boolean {
    return !RefreshPolicy.isDue(10000, 13599, 3600)
        && RefreshPolicy.isDue(10000, 13600, 3600)
        && RefreshPolicy.isDue(10000, 13601, 3600);
}

(:test)
function testMinuteMetricCodes(logger as Test.Logger) as Boolean {
    return RefreshPolicy.isMinuteMetric(13)      // Body Battery
        && RefreshPolicy.isMinuteMetric(5)       // recovery
        && RefreshPolicy.isMinuteMetric(12)      // stress
        && !RefreshPolicy.isMinuteMetric(9)      // heart rate stays 5 seconds
        && !RefreshPolicy.isMinuteMetric(16);    // steps unchanged
}

(:test)
function testHourlyValueCodes(logger as Test.Logger) as Boolean {
    return RefreshPolicy.isHourlyValue(-1)       // date
        && RefreshPolicy.isHourlyValue(35)       // sunrise
        && RefreshPolicy.isHourlyValue(36)       // sunset
        && RefreshPolicy.isHourlyValue(43)       // next sun event
        && RefreshPolicy.isHourlyValue(63)       // civil dawn
        && RefreshPolicy.isHourlyValue(64)       // civil dusk
        && RefreshPolicy.isHourlyValue(72)       // golden hour end
        && RefreshPolicy.isHourlyValue(73)       // golden hour start
        && !RefreshPolicy.isHourlyValue(9)
        && !RefreshPolicy.isHourlyValue(44);     // date-time group has minutes
}

(:test)
function testHiddenFieldCodes(logger as Test.Logger) as Boolean {
    return RefreshPolicy.isHidden(-2, 5)
        && RefreshPolicy.isHidden(13, 0)
        && RefreshPolicy.isHidden(-2, 0)
        && !RefreshPolicy.isHidden(13, 3)
        && !RefreshPolicy.isHidden(-1, 10)
        && !RefreshPolicy.isHidden(-3, 5);      // seconds field
}

(:test)
function testLocationSignatureChanges(logger as Test.Logger) as Boolean {
    var home = RefreshPolicy.locationSignature(37.66141f, -122.41904f);
    // Sub-metre jitter inside the same %.5f bucket. (37.661414f is
    // 37.6614151 as Float32, which rounds to the next bucket.)
    var same = RefreshPolicy.locationSignature(37.661408f, -122.419042f);
    var moved = RefreshPolicy.locationSignature(37.67141f, -122.41904f);
    return home.equals(same) && !home.equals(moved);
}
