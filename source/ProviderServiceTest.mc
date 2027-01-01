import Toybox.Lang;
import Toybox.Test;

(:test)
function testProviderKeysAndInterval(logger as Test.Logger) as Boolean {
    return ProviderService.needsKey(1) && !ProviderService.needsKey(3)
        && !ProviderService.needsKey(4) && ProviderService.needsKey(5)
        && ProviderService.needsKey(6)
        && ProviderService.keyProperty(5).equals("weatherApiKeyV1")
        && ProviderService.keyProperty(6).equals("pirateApiKeyV1")
        && ProviderService.interval(3) >= 3600;
}

(:test)
function testProviderMetParse(logger as Test.Logger) as Boolean {
    var entries = [] as Array;
    var svc = new ProviderService();
    ProviderService.parseText(3,
        "{\"timeseries\":[{\"time\":\"2027-01-01T08:00:00Z\",\"data\":{\"instant\":{\"details\":{\"air_temperature\":9.6,\"relative_humidity\":90,\"wind_speed\":3.0,\"wind_from_direction\":100}},\"next_12_hours\":{\"summary\":{\"symbol_code\":\"lightrain\"}},\"next_1_hours\":{\"summary\":{\"symbol_code\":\"cloudy\"},\"details\":{\"precipitation_amount\":0.0}}}},"
        + "{\"time\":\"2027-01-01T09:00:00Z\",\"data\":{\"instant\":{\"details\":{\"air_temperature\":9.0}},\"next_1_hours\":{\"summary\":{\"symbol_code\":\"lightrain\"},\"details\":{\"precipitation_amount\":0.4}}}}]}",
        1798790000, entries, svc);
    return entries.size() == 2
        && ((entries[0] as Array)[1] as Number) == 0
        && ((entries[1] as Array)[1] as Number) == 1
        && ((entries[1] as Array)[5] as Number) == 500;
}

(:test)
function testProviderNwsParse(logger as Test.Logger) as Boolean {
    var entries = [] as Array;
    var svc = new ProviderService();
    ProviderService.parseText(4,
        "{\"periods\":[{\"startTime\":\"2026-12-31T23:00:00-08:00\",\"temperature\":43,\"probabilityOfPrecipitation\":{\"value\":19},\"windSpeed\":\"6 mph\",\"shortForecast\":\"Mostly Cloudy then Slight Chance Light Rain\"},"
        + "{\"startTime\":\"2027-01-01T06:00:00-08:00\",\"temperature\":50,\"probabilityOfPrecipitation\":{\"value\":80},\"windSpeed\":\"8 mph\",\"shortForecast\":\"Light Rain\"}]}",
        1798790000, entries, svc);
    return entries.size() == 2
        && ((entries[0] as Array)[1] as Number) == 0
        && ((entries[1] as Array)[1] as Number) == 1
        && ((entries[0] as Array)[4] as Number) == 6;
}

(:test)
function testProviderWeatherApiParse(logger as Test.Logger) as Boolean {
    var entries = [] as Array;
    var svc = new ProviderService();
    ProviderService.parseText(5,
        "{\"current\":{\"temp_c\":10.0,\"feelslike_c\":9.0,\"humidity\":80,\"wind_kph\":18,\"wind_degree\":90,\"precip_mm\":0,\"uv\":1,\"condition\":{\"code\":1009}},"
        + "\"forecast\":{\"forecastday\":[{\"date_epoch\":1798761600,\"hour\":[{\"time_epoch\":1798790400,\"temp_c\":10.0,\"chance_of_rain\":10,\"precip_mm\":0,\"condition\":{\"code\":1009}},"
        + "{\"time_epoch\":1798794000,\"temp_c\":11.0,\"chance_of_rain\":90,\"precip_mm\":1.2,\"condition\":{\"code\":1183}}]}]}}",
        1798790000, entries, svc);
    return entries.size() == 2
        && ((entries[0] as Array)[1] as Number) == 0
        && ((entries[1] as Array)[1] as Number) == 1;
}

(:test)
function testProviderPirateParse(logger as Test.Logger) as Boolean {
    var entries = [] as Array;
    var svc = new ProviderService();
    ProviderService.parseText(6,
        "{\"currently\":{\"time\":1798790400,\"temperature\":10.0,\"apparentTemperature\":9.0,\"humidity\":0.8,\"windSpeed\":5.0,\"windBearing\":90,\"precipIntensity\":0,\"uvIndex\":1,\"icon\":\"cloudy\"},"
        + "\"hourly\":{\"data\":[{\"time\":1798790400,\"temperature\":10.0,\"precipProbability\":0.1,\"precipIntensity\":0,\"icon\":\"cloudy\"},"
        + "{\"time\":1798794000,\"temperature\":11.0,\"precipProbability\":0.9,\"precipIntensity\":0.5,\"icon\":\"rain\"}]},\"daily\":{\"data\":[]}}",
        1798790000, entries, svc);
    return entries.size() == 2
        && ((entries[0] as Array)[1] as Number) == 0
        && ((entries[1] as Array)[1] as Number) == 1
        && ((entries[1] as Array)[2] as Number) == 90;
}

(:test)
function testProviderIsoAndMalformed(logger as Test.Logger) as Boolean {
    var entries = [] as Array;
    ProviderService.parseText(3, "{}", 0, entries, null);
    return entries.size() == 0
        && ProviderService.isoEpoch("2027-01-01T08:00:00Z") == 1798790400
        && ProviderService.isoEpoch("2027-01-01T00:00:00-08:00")
            == 1798790400;
}
