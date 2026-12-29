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
        "owm_forecast_high", "owm_forecast_low", "wx_last_update", "wx_error" ];
    for (var i = 0; i < keys.size(); i++) { Application.Storage.deleteValue(keys[i]); }
    Background.deleteTemporalEvent();
    return ok;
}
