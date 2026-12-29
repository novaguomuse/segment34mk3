import Toybox.Application;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Weather;

(:background)
class OpenWeatherService {

    hidden var _lat as Float = 0.0;
    hidden var _lon as Float = 0.0;
    hidden var _apiKey as String = "";

    function initialize() {}

    // Chain the forecast request from the current-conditions callback.
    // Firing both in parallel leaves forecast failure silent and can lose
    // the forecast callback when the background process ends first.
    function fetchWeather(lat as Float, lon as Float, apiKey as String) as Void {
        _lat = lat;
        _lon = lon;
        _apiKey = apiKey;
        Communications.makeWebRequest(
            "https://api.openweathermap.org/data/2.5/weather",
            { "lat" => lat, "lon" => lon, "appid" => apiKey, "units" => "metric" },
            { :method => Communications.HTTP_REQUEST_METHOD_GET,
              :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON },
            method(:onCurrentResponse)
        );
    }

    hidden function fetchForecast() as Void {
        if (_apiKey.length() == 0) { return; }
        // Always 8 entries (24h). 24 entries is ~11.8KB of JSON, which the
        // background process cannot hold as a Dictionary: on device the
        // forecast callback returns an error (OWM: FORECAST FAILED) while
        // the 8-entry request (~4.1KB) succeeds. RainForecast therefore
        // decides within 24h or reports DRY/RAIN 1D+.
        var cnt = 8;
        Communications.makeWebRequest(
            "https://api.openweathermap.org/data/2.5/forecast",
            { "lat" => _lat, "lon" => _lon, "appid" => _apiKey, "units" => "metric", "cnt" => cnt },
            { :method => Communications.HTTP_REQUEST_METHOD_GET,
              :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON },
            method(:onForecastResponse)
        );
    }

    hidden function scheduleNext(success as Boolean) as Void {
        var delay = success ? FetchPolicy.currentInterval() : 300;
        FetchPolicy.scheduleAt(Time.now().value() + delay);
    }

    // Receives current-conditions JSON from OWM and stores it in Application.Storage
    // using the same format as Segment34View.storeWeatherData().
    function onCurrentResponse(responseCode as Number, data as Dictionary?) as Void {
        //System.println(["OWM onCurrentResponse", responseCode, data]);
        if (responseCode == 401 || responseCode == 403) {
            Application.Storage.setValue("wx_error", "OWM: INVALID API KEY");
            return;
        }
        if (responseCode != 200 || data == null) {
            // Keep cached data, surface the failure, still try forecast.
            Application.Storage.setValue("wx_error", "OWM: CURRENT FAILED");
            fetchForecast();
            return;
        }
        Application.Storage.deleteValue("wx_error");
        if (RainForecast.isSmartTomorrowEnabled()) {
            var tomorrow = RainForecast.tomorrowFromEntries(hf_data,
                Time.now().value(), System.getClockTime().timeZoneOffset);
            if (tomorrow != null) {
                Application.Storage.setValue("tomorrow_weather", tomorrow);
            }
        }
        scheduleNext(true);
    }

    // Maps OWM weather code to Garmin Weather.Condition enum (0–53).
    static function owmCodeToGarmin(owmCode as Number) as Number {
        if (owmCode >= 200 && owmCode < 300) { return 6; }   // Thunderstorm
        if (owmCode >= 300 && owmCode < 400) { return 14; }  // Drizzle → light rain
        if (owmCode == 500) { return 14; }   // Light rain
        if (owmCode == 501) { return 3; }    // Moderate rain
        if (owmCode >= 502 && owmCode <= 504) { return 15; } // Heavy rain
        if (owmCode == 511) { return 49; }   // Freezing rain
        if (owmCode >= 520 && owmCode < 600) { return 11; }  // Shower → scattered showers
        if (owmCode == 600) { return 16; }   // Light snow
        if (owmCode == 601) { return 4; }    // Snow
        if (owmCode == 602) { return 17; }   // Heavy snow
        if (owmCode == 611 || owmCode == 612 || owmCode == 613) { return 50; } // Sleet
        if (owmCode == 615 || owmCode == 616) { return 21; } // Rain and snow
        if (owmCode == 620) { return 16; }   // Light shower snow
        if (owmCode == 621) { return 4; }    // Shower snow
        if (owmCode == 622) { return 17; }   // Heavy shower snow
        if (owmCode == 711) { return 33; }   // Smoke
        if (owmCode == 721) { return 9; }    // Haze
        if (owmCode == 731 || owmCode == 751 || owmCode == 761) { return 35; } // Dust/sand
        if (owmCode == 771) { return 36; }   // Squall
        if (owmCode == 781) { return 32; }   // Tornado
        if (owmCode >= 700 && owmCode < 800) { return 8; }   // Fog/mist (catch-all)
        if (owmCode == 800) { return 0; }    // Clear
        if (owmCode == 801 || owmCode == 802) { return 1; }  // Partly cloudy
        if (owmCode == 803) { return 2; }    // Mostly cloudy
        if (owmCode == 804) { return 20; }   // Overcast/cloudy
        return 53; // Unknown
    }
}
