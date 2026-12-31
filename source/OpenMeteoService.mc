// Personal beta memory trim v1.0.18: Open-Meteo provider removed.
// Provider 2 surfaces E13; OWM provider never called Open-Meteo.
import Toybox.Lang;

(:background)
class OpenMeteoService {
    function initialize() {}
    function fetchWeather(lat as Float, lon as Float) as Void {
        WeatherError.set(13, 0);
    }
}
