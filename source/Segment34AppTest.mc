import Toybox.Application;
import Toybox.Background;
import Toybox.Test;
import Toybox.Lang;

// Saving settings schedules a weather refresh in 300 seconds. Until that
// fetch lands, the cached weather is still displayed, so the forecast
// derived values behind "p", "x" and "l" must be kept together instead
// of deleting only some of them and leaving e.g. a stale "p" next to a
// blank "x".
(:test)
function testSettingsChangeKeepsCachedForecast(logger as Test.Logger) as Boolean {
    Application.Storage.setValue("current_conditions",
        { "temperature" => 15, "precipitationChance" => 95 } as Dictionary);
    Application.Storage.setValue("rain_forecast", [1, 2000, 20]);
    Application.Storage.setValue("owm_forecast_high", 18);
    Application.Storage.setValue("owm_forecast_low", 9);
    Application.Storage.setValue("wx_last_update", 1000);

    getApp().onSettingsChanged();

    var cc = Application.Storage.getValue("current_conditions") as Dictionary;
    var rain = Application.Storage.getValue("rain_forecast") as Array?;
    var ok = cc["precipitationChance"] == 95
        && rain != null && rain[0] == 1
        && Application.Storage.getValue("owm_forecast_high") == 18
        && Application.Storage.getValue("owm_forecast_low") == 9
        && Application.Storage.getValue("wx_last_update") == null;
    var keys = [ "current_conditions", "rain_forecast",
        "owm_forecast_high", "owm_forecast_low", "wx_last_update", "wx_error",
        "wx_settings_signature", "owm_forecast_last_update",
        "owm_tomorrow_last_update" ];
    for (var i = 0; i < keys.size(); i++) { Application.Storage.deleteValue(keys[i]); }
    Background.deleteTemporalEvent();
    return ok;
}

(:test)
function testWeatherSettingsSignature(logger as Test.Logger) as Boolean {
    var base = Segment34App.weatherSettingsSignature(
        1, "key-one", "1,2", 79, 77, -1, -1, "o, c", "p, x");
    var same = Segment34App.weatherSettingsSignature(
        1, "key-one", "1,2", 79, 77, -1, -1, "o, c", "p, x");
    var keyChanged = Segment34App.weatherSettingsSignature(
        1, "key-two", "1,2", 79, 77, -1, -1, "o, c", "p, x");
    var lineChanged = Segment34App.weatherSettingsSignature(
        1, "key-one", "1,2", 60, 77, -1, -1, "o, c", "p, x");
    var locationChanged = Segment34App.weatherSettingsSignature(
        1, "key-one", "3,4", 79, 77, -1, -1, "o, c", "p, x");
    return base.equals(same) && !base.equals(keyChanged)
        && !base.equals(lineChanged) && !base.equals(locationChanged)
        && base.find("key-one") == null;
}

(:test)
function testVisualSettingsSaveKeepsSchedule(logger as Test.Logger) as Boolean {
    // First save (no signature) forces; second save with unchanged
    // weather settings is visual-only and must not clear timestamps.
    Application.Storage.deleteValue("wx_settings_signature");
    getApp().onSettingsChanged();
    Application.Storage.setValue("wx_last_update", 5000);
    Application.Storage.setValue("owm_forecast_last_update", 5000);
    getApp().onSettingsChanged();
    var ok = Application.Storage.getValue("wx_last_update") == 5000
        && Application.Storage.getValue("owm_forecast_last_update") == 5000;
    var keys = [ "wx_last_update", "owm_forecast_last_update",
        "wx_settings_signature", "owm_tomorrow_last_update", "wx_error" ];
    for (var i = 0; i < keys.size(); i++) { Application.Storage.deleteValue(keys[i]); }
    Background.deleteTemporalEvent();
    return ok;
}

(:test)
function testSafePropertyGetters(logger as Test.Logger) as Boolean {
    return Segment34App.safeNumber(1, 0) == 1
        && Segment34App.safeNumber(null, 0) == 0
        && Segment34App.safeNumber("1", 0) == 0
        && Segment34App.safeString("x").equals("x")
        && Segment34App.safeString(null).equals("")
        && Segment34App.safeString(1).equals("");
}
