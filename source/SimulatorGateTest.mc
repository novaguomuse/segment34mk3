import Toybox.Lang;
import Toybox.Application;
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
