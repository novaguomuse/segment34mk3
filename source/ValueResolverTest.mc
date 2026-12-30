import Toybox.Lang;
import Toybox.Test;
import Toybox.Time;
import Toybox.Time.Gregorian;

// A field setting that is not a whole number shows nothing; it must never crash the face.
// Run with: monkeyc --unit-test -d fenix7

(:test)
function testNonNumberFieldTypeShowsNothing(logger as Test.Logger) as Boolean {
    var resolver = new ValueResolver(new WeatherDisplayHelper(), new DataHelper());
    var odd = [ "30", 30.0, 30l, null ] as Array;
    for (var i = 0; i < odd.size(); i++) {
        var type = odd[i] as Number;
        if (!resolver.getValueByType(type, 5).equals("")) { return false; }
        if (!resolver.getValueByTypeWithUnit(type, 5).equals("")) { return false; }
    }
    return true;
}

// Stands in for activity data the watch does not have.
(:test)
class FixedCaloriesDataHelper extends DataHelper {
    var calories as String;
    function initialize(value as String) { DataHelper.initialize(); calories = value; }
    function getCaloriesFormatted() as String { return calories; }
}

(:test)
function testNoUnitWithoutAValue(logger as Test.Logger) as Boolean {
    var none = new ValueResolver(new WeatherDisplayHelper(), new FixedCaloriesDataHelper(""));
    var some = new ValueResolver(new WeatherDisplayHelper(), new FixedCaloriesDataHelper("123"));
    return none.getValueByTypeWithUnit(10, 10).equals("")
        && some.getValueByTypeWithUnit(10, 10).equals("123 KCAL");
}

(:test)
function testHiddenFieldsShowNothing(logger as Test.Logger) as Boolean {
    var resolver = new ValueResolver(new WeatherDisplayHelper(), new DataHelper());
    return resolver.getValueByType(-2, 5).equals("")
        && resolver.getValueByType(13, 0).equals("")
        && resolver.getValueByTypeWithUnit(-2, 10).equals("")
        && resolver.getValueByTypeWithUnit(10, 0).equals("");
}

(:test)
function testDateHourlyCacheAndDayBoundary(logger as Test.Logger) as Boolean {
    var resolver = new ValueResolver(new WeatherDisplayHelper(), new DataHelper());
    var start = 1798545600; // 2026-12-29 12:00 UTC
    var moment = new Time.Moment(start);
    resolver.setWeatherData(null, "F", moment,
        Time.Gregorian.info(moment, Time.FORMAT_SHORT));
    var first = resolver.getValueByType(-1, 10);

    var withinHour = new Time.Moment(start + 3599);
    resolver.setWeatherData(null, "F", withinHour,
        Time.Gregorian.info(withinHour, Time.FORMAT_SHORT));
    if (!resolver.getValueByType(-1, 10).equals(first)) { return false; }

    var nextDay = new Time.Moment(start + 86400);
    resolver.setWeatherData(null, "F", nextDay,
        Time.Gregorian.info(nextDay, Time.FORMAT_SHORT));
    return !resolver.getValueByType(-1, 10).equals(first);
}

(:test)
function testDateCacheInvalidatedBySettings(logger as Test.Logger) as Boolean {
    var resolver = new ValueResolver(new WeatherDisplayHelper(), new DataHelper());
    var moment = new Time.Moment(1798545600);
    resolver.setWeatherData(null, "F", moment,
        Time.Gregorian.info(moment, Time.FORMAT_SHORT));
    var first = resolver.getValueByType(-1, 10);
    resolver.configure(
        false, 0, 0, 0, 0, "", "", 1, "y-m-d", 0,
        0, true, 0, true, "t w p", "c", 35, 36, 13, 5, 9, -2);
    var afterSettings = resolver.getValueByType(-1, 10);
    return afterSettings.length() == 10 && !afterSettings.equals(first);
}
