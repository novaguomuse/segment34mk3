import Toybox.Application;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;

// Providers 3 MET, 4 NWS, 5 WeatherAPI, 6 Pirate. TEXT_PLAIN
// scanning only: full JSON dictionaries for these payloads exceed
// fr970 background response memory (-403). Range chunks where the
// server honors them; entries normalized compact
// [time, wet, pop, garminCond, tempC, owmId].
(:background)
class ProviderService {
    hidden var _p as Number = 3;
    hidden var _lat as Float = 0.0f;
    hidden var _lon as Float = 0.0f;
    hidden var _key as String = "";
    hidden var _entries as Array = [] as Array;
    hidden var _current as Dictionary? = null;
    hidden var _chunk as Number = 0;
    hidden var _tail as String = "";

    function initialize() {}

    static function keyProperty(p as Number) as String {
        if (p == 5) { return "weatherApiKeyV1"; }
        if (p == 6) { return "pirateApiKeyV1"; }
        return "owmApiKeyV3";
    }
    static function needsKey(p as Number) as Boolean {
        return p == 1 || p == 5 || p == 6;
    }
    static function interval(p as Number) as Number {
        var c = FetchPolicy.configuredInterval();
        return c < 3600 ? 3600 : c;
    }

    function fetchWeather(p as Number, lat as Float, lon as Float,
            key as String) as Void {
        _p = p; _lat = lat; _lon = lon; _key = key;
        _entries = [] as Array; _current = null; _chunk = 0; _tail = "";
        if (p == 4) { fetchNwsPoints(); } else { fetchChunk(); }
    }

    hidden function coord(v as Float) as String {
        return v.format("%.4f");
    }
    hidden function headers(range as Boolean) as Dictionary {
        var h = { "User-Agent" =>
            "Segment34PersonalBeta/1.0 novaguomuse@gmail.com" } as Dictionary;
        if (range) {
            h["Range"] = "bytes=" + (_chunk * 8192).toString()
                + "-" + ((_chunk + 1) * 8192 - 1).toString();
        }
        return h;
    }
    hidden function requestText(url as String, params as Dictionary,
            range as Boolean) as Void {
        Communications.makeWebRequest(url, params,
            { :method => Communications.HTTP_REQUEST_METHOD_GET,
              :headers => headers(range),
              :responseType =>
                Communications.HTTP_RESPONSE_CONTENT_TYPE_TEXT_PLAIN },
            method(:onText));
    }

    hidden function fetchChunk() as Void {
        if (_p == 3) {
            requestText(
              "https://api.met.no/weatherapi/locationforecast/2.0/compact",
              { "lat" => coord(_lat), "lon" => coord(_lon) } as Dictionary,
              true);
        } else if (_p == 5) {
            requestText("https://api.weatherapi.com/v1/forecast.json",
              { "key" => _key,
                "q" => coord(_lat) + "," + coord(_lon),
                "days" => 2, "aqi" => "no", "alerts" => "no" } as Dictionary,
              true);
        } else {
            // Key in URL path per Pirate API; never log URL.
            requestText("https://api.pirateweather.net/forecast/"
              + _key + "/" + coord(_lat) + "," + coord(_lon),
              { "exclude" => "minutely,alerts", "units" => "si" }
                as Dictionary, true);
        }
    }

    hidden function fetchNwsPoints() as Void {
        var loc = coord(_lat) + "," + coord(_lon);
        var cachedLoc = Application.Storage.getValue("nwsLoc") as String?;
        var cachedUrl = Application.Storage.getValue("nwsUrl") as String?;
        var cachedTs = Application.Storage.getValue("nwsUrlTs") as Number?;
        if (cachedLoc != null && cachedUrl != null && cachedTs != null
                && (cachedLoc as String).equals(loc)
                && (cachedUrl as String).length() > 0
                && Time.now().value() - (cachedTs as Number) < 86400) {
            requestText(cachedUrl as String, {} as Dictionary, false);
            return;
        }
        Communications.makeWebRequest(
            "https://api.weather.gov/points/" + loc, {} as Dictionary,
            { :method => Communications.HTTP_REQUEST_METHOD_GET,
              :headers => headers(false),
              :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON },
            method(:onNwsPoints));
    }

    function onNwsPoints(code as Number, data as Dictionary?) as Void {
        var url = null as String?;
        if (code == 200 && data != null) {
            var props = (data as Dictionary).get("properties") as Dictionary?;
            if (props != null) {
                url = (props as Dictionary).get("forecast") as String?;
            }
        }
        if (url == null) { fail(code == 0 ? 4 : code, true); return; }
        Application.Storage.setValue("nwsUrl", url as String);
        Application.Storage.setValue("nwsUrlTs", Time.now().value());
        Application.Storage.setValue("nwsLoc",
            coord(_lat) + "," + coord(_lon));
        requestText(url as String, {} as Dictionary, false);
    }

    function onText(code as Number, data as String?) as Void {
        try { onTextInner(code, data); } catch (e) { fail(6, false); }
    }
    hidden function onTextInner(code as Number, data as String?) as Void {
        if ((code != 200 && code != 206) || data == null) {
            if (_p == 4 && code == 404 && _chunk == 0) {
                // Stale cached grid URL: re-resolve once.
                _chunk = 1;
                Application.Storage.deleteValue("nwsUrl");
                Application.Storage.deleteValue("nwsUrlTs");
                fetchNwsPoints();
                return;
            }
            fail(code, false);
            return;
        }
        var text = _tail + (data as String);
        parseText(_p, text, Time.now().value(), _entries,
            _chunk == 0 ? self : null);
        // Keep overlap so an entry split across chunks reparses whole;
        // addEntry dedupes by time.
        _tail = text.length() > 1600
            ? text.substring(text.length() - 1600, text.length()) : text;
        var needUntil = Time.now().value() + 46 * 3600;
        var covered = _entries.size() > 0
            && ((_entries[_entries.size() - 1] as Array)[0] as Number)
                >= needUntil;
        if (code == 206 && !covered && _chunk < 5) {
            _chunk++;
            fetchChunk();
            return;
        }
        finish();
    }

    function setCurrent(d as Dictionary) as Void { _current = d; }
    function hasCurrent() as Boolean { return _current != null; }

    hidden function finish() as Void {
        if (_current == null || _entries.size() == 0) { fail(6, false); return; }
        var now = Time.now().value();
        var cc = _current as Dictionary;
        cc["observationLocationPosition"] = [_lat, _lon];
        cc["timestamp"] = now;
        if (cc.get("observationTime") == null) { cc["observationTime"] = now; }
        // Hourly dictionaries first 8, compact tail already normalized.
        var hf = [] as Array;
        var high = null as Number?; var low = null as Number?;
        for (var i = 0; i < _entries.size(); i++) {
            var e = _entries[i] as Array;
            if (i < 24) {
                var t = e[4] as Number;
                if (high == null || t > (high as Number)) { high = t; }
                if (low == null || t < (low as Number)) { low = t; }
            }
            if (i < 8) {
                hf.add({ "forecastTime" => e[0], "wet" => e[1],
                    "precipitationChance" => e[2], "condition" => e[3],
                    "temperature" => e[4], "owmConditionId" => e[5] }
                    as Dictionary);
            }
        }
        if (high != null) { cc["highTemperature"] = high; }
        if (low != null) { cc["lowTemperature"] = low; }
        if ((_entries[0] as Array)[2] != null) {
            cc["precipitationChance"] = (_entries[0] as Array)[2];
        }
        Application.Storage.setValue("current_conditions", cc);
        Application.Storage.setValue("hourly_forecast", hf);
        Application.Storage.setValue("wx_last_update", now);
        var slot = _p == 4 ? 43200 : 3600;
        var rain = OpenWeatherService.resolveTransition(_entries, null, null,
            now, slot, (cc.get("wet") as Number?) == null ? -1
                : cc.get("wet") as Number);
        if (rain != null) {
            Application.Storage.setValue("rain_forecast", rain);
        }
        var tz = System.getClockTime().timeZoneOffset;
        var schedule = FetchPolicy.currentSchedule();
        var tomorrow = schedule == null
            ? RainForecast.tomorrowFromEntries(_entries, now, tz)
            : RainForecast.tomorrowFromEntriesInWindow(_entries,
                RainForecast.tomorrowWindowForSchedule(now, tz,
                    schedule[0] as Number, schedule[1] as Number));
        if (tomorrow != null) {
            Application.Storage.setValue("tomorrow_weather", tomorrow);
            Application.Storage.setValue("owm_tomorrow_last_update", now);
            Application.Storage.deleteValue("wx_fcst_diag");
        } else {
            Application.Storage.deleteValue("tomorrow_weather");
        }
        Application.Storage.setValue("owm_forecast_last_update", now);
        Application.Storage.deleteValue("wx_retry_used");
        WeatherError.clear();
        Background.registerForTemporalEvent(
            new Time.Moment(now + interval(_p)));
    }

    hidden function fail(detail as Number, currentStep as Boolean) as Void {
        var code = 5;
        if (detail == 401 || detail == 403) { code = 3; }
        else if (detail == 6) { code = 6; }
        else if (currentStep) { code = 4; }
        WeatherError.set(code, detail == 6 ? 0 : detail);
        Application.Storage.setValue("wx_fcst_diag", detail);
        var used = Application.Storage.getValue("wx_retry_used") as Boolean?;
        var delay = interval(_p);
        if (used == null || !(used as Boolean)) {
            Application.Storage.setValue("wx_retry_used", true);
            delay = 300;
        } else {
            Application.Storage.deleteValue("wx_retry_used");
        }
        Background.registerForTemporalEvent(
            new Time.Moment(Time.now().value() + delay));
    }

    // ---- text scanning helpers ----
    static function findFrom(t as String, needle as String,
            from as Number) as Number {
        if (from < 0) { from = 0; }
        if (from >= t.length()) { return -1; }
        var r = t.substring(from, t.length()).find(needle);
        return r == null ? -1 : from + (r as Number);
    }
    // Number x10 after "key": within [a,b), -999999 missing.
    static function numX10(t as String, key as String, a as Number,
            b as Number) as Number {
        var p = findFrom(t, "\"" + key + "\"", a);
        if (p < 0 || p >= b) { return -999999; }
        var i = p + key.length() + 2;
        while (i < b && i < t.length()) {
            var c = t.substring(i, i + 1);
            if (c.equals(":") || c.equals(" ")) { i++; } else { break; }
        }
        var sign = 1;
        if (i < t.length() && t.substring(i, i + 1).equals("-")) {
            sign = -1; i++;
        }
        var whole = 0; var frac = 0; var seen = false; var dot = false;
        var digits = 0;
        while (i < b && i < t.length() && digits < 12) {
            var c2 = t.substring(i, i + 1);
            var d = "0123456789".find(c2);
            if (d != null) {
                seen = true;
                if (dot) { if (frac < 10) { frac = frac * 10 + (d as Number); } }
                else { whole = whole * 10 + (d as Number); }
                digits++;
            } else if (c2.equals(".") && !dot) { dot = true; }
            else { break; }
            i++;
        }
        if (!seen) { return -999999; }
        var f = frac > 9 ? frac / 10 : frac;
        return sign * (whole * 10 + f);
    }
    static function num(t as String, key as String, a as Number,
            b as Number) as Number {
        var v = numX10(t, key, a, b);
        return v == -999999 ? -999999 : (v >= 0 ? (v + 5) / 10 : (v - 5) / 10);
    }
    static function strAfter(t as String, key as String, a as Number,
            b as Number) as String? {
        var p = findFrom(t, "\"" + key + "\"", a);
        if (p < 0 || p >= b) { return null; }
        var q = findFrom(t, "\"", p + key.length() + 2);
        if (q < 0) { return null; }
        // Skip colon/space: first quote after key may be value start.
        var i = p + key.length() + 2;
        while (i < t.length() && !t.substring(i, i + 1).equals("\"")) {
            if (t.substring(i, i + 1).equals("n")) { return null; }
            i++;
        }
        if (i >= b) { return null; }
        var e = findFrom(t, "\"", i + 1);
        if (e < 0 || e > b) { return null; }
        return t.substring(i + 1, e);
    }
    static function isoEpoch(s as String) as Number {
        if (s.length() < 19) { return -1; }
        var yy = s.substring(0, 4).toNumber();
        var mo = s.substring(5, 7).toNumber();
        var dd = s.substring(8, 10).toNumber();
        var hh = s.substring(11, 13).toNumber();
        var mi = s.substring(14, 16).toNumber();
        var ss = s.substring(17, 19).toNumber();
        if (yy == null || mo == null || dd == null || hh == null
                || mi == null || ss == null) { return -1; }
        var y = (yy as Number) - ((mo as Number) <= 2 ? 1 : 0);
        var era = (y >= 0 ? y : y - 399) / 400;
        var yoe = y - era * 400;
        var mp = ((mo as Number) + 9) % 12;
        var doy = (153 * mp + 2) / 5 + (dd as Number) - 1;
        var doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
        var days = era * 146097 + doe - 719468;
        var epoch = days * 86400 + (hh as Number) * 3600
            + (mi as Number) * 60 + (ss as Number);
        if (s.length() >= 25) {
            var sign = s.substring(19, 20);
            if (sign.equals("+") || sign.equals("-")) {
                var oh = s.substring(20, 22).toNumber();
                var om = s.substring(23, 25).toNumber();
                if (oh != null && om != null) {
                    var off = (oh as Number) * 3600 + (om as Number) * 60;
                    epoch += sign.equals("+") ? -off : off;
                }
            }
        }
        return epoch;
    }

    static function addEntry(entries as Array, e as Array) as Void {
        for (var i = 0; i < entries.size(); i++) {
            if (((entries[i] as Array)[0] as Number) == (e[0] as Number)) {
                entries[i] = e; return;
            }
        }
        entries.add(e);
    }
    static function entry(time as Number, owmId as Number, pop as Number,
            amountX10 as Number, tempC as Number) as Array {
        var wet = (owmId >= 200 && owmId < 700) || pop >= 50
            || amountX10 > 0;
        return [time, wet ? 1 : 0, pop < 0 ? 0 : pop,
            OpenWeatherService.owmCodeToGarmin(owmId), tempC, owmId] as Array;
    }
    static function currentDict(owmId as Number, tempX10 as Number,
            feelsX10 as Number, humidity as Number, windX10 as Number,
            bearing as Number, amountX10 as Number, uvX10 as Number,
            obs as Number) as Dictionary {
        var d = { "condition" => OpenWeatherService.owmCodeToGarmin(owmId),
            "owmConditionId" => owmId,
            "wet" => (owmId >= 200 && owmId < 700) || amountX10 > 0 ? 1 : 0,
            "temperature" => (tempX10 + 5) / 10,
            "feelsLikeTemperature" =>
                (feelsX10 == -999999 ? tempX10 : feelsX10) / 10.0f,
            "observationTime" => obs } as Dictionary;
        if (humidity >= 0) { d["relativeHumidity"] = humidity; }
        if (windX10 >= 0) { d["windSpeed"] = windX10 / 10.0f; }
        if (bearing >= 0) { d["windBearing"] = bearing; }
        if (amountX10 >= 0) { d["precipitationAmount"] = amountX10 / 10.0f; }
        if (uvX10 >= 0) { d["uvIndex"] = uvX10 / 10.0f; }
        return d;
    }

    static function symbolId(s as String) as Number {
        var base = s;
        var u = s.find("_");
        if (u != null) { base = s.substring(0, u as Number); }
        if (base.equals("clearsky")) { return 800; }
        if (base.equals("fair")) { return 801; }
        if (base.equals("partlycloudy")) { return 802; }
        if (base.equals("cloudy")) { return 804; }
        if (base.equals("fog")) { return 741; }
        if (base.find("thunder") != null) { return 211; }
        if (base.find("snow") != null) {
            return base.find("heavy") != null ? 602
                : base.find("light") != null ? 600 : 601;
        }
        if (base.find("sleet") != null) { return 611; }
        if (base.find("rain") != null || base.find("drizzle") != null) {
            return base.find("heavy") != null ? 502
                : base.find("light") != null ? 500 : 501;
        }
        return 803;
    }
    static function iconId(s as String) as Number {
        if (s.equals("clear-day") || s.equals("clear-night")) { return 800; }
        if (s.equals("partly-cloudy-day")
                || s.equals("partly-cloudy-night")) { return 802; }
        if (s.equals("cloudy")) { return 804; }
        if (s.equals("fog")) { return 741; }
        if (s.equals("rain")) { return 501; }
        if (s.equals("snow")) { return 601; }
        if (s.equals("sleet")) { return 611; }
        if (s.equals("thunderstorm")) { return 211; }
        if (s.equals("hail")) { return 511; }
        if (s.equals("wind")) { return 801; }
        return 803;
    }
    static function waWind(t as String, a as Number, b as Number) as Number {
        var w = numX10(t, "wind_kph", a, b);
        return w < 0 ? -1 : w * 10 / 36;
    }
    static function waId(code as Number) as Number {
        if (code == 1000) { return 800; }
        if (code == 1003) { return 801; }
        if (code == 1006) { return 803; }
        if (code == 1009) { return 804; }
        if (code == 1030 || code == 1135 || code == 1147) { return 741; }
        if (code >= 1273) { return 211; }
        if ((code >= 1204 && code <= 1237) || code >= 1255) { return 601; }
        if (code >= 1063) { return 501; }
        return 803;
    }
    static function nwsId(s as String, pop as Number) as Number {
        var t = s.toLower();
        var wetWord = t.find("rain") != null || t.find("shower") != null
            || t.find("drizzle") != null;
        if (t.find("thunder") != null && pop >= 50) { return 211; }
        if ((t.find("snow") != null || t.find("flurr") != null)
                && pop >= 50) { return 601; }
        if (t.find("sleet") != null && pop >= 50) { return 611; }
        if (wetWord && pop >= 50) {
            return t.find("heavy") != null ? 502
                : t.find("light") != null ? 500 : 501;
        }
        if (t.find("fog") != null) { return 741; }
        if (t.find("sunny") != null || t.find("clear") != null) {
            return t.find("mostly") != null || t.find("partly") != null
                ? 801 : 800;
        }
        if (t.find("partly") != null) { return 802; }
        if (t.find("mostly cloudy") != null
                || t.find("cloudy") != null) { return 804; }
        return 803;
    }

    // Parse one text chunk into entries; svc non-null on first chunk
    // receives current. Public static for tests.
    static function parseText(p as Number, text as String, now as Number,
            entries as Array, svc as ProviderService?) as Void {
        var end = text.length();
        if (p == 3) {
            var pos = 0;
            while (true) {
                pos = findFrom(text, "\"time\":\"", pos);
                if (pos < 0) { break; }
                var next = findFrom(text, "\"time\":\"", pos + 8);
                var segEnd = next < 0 ? end : next;
                var tStr = strAfter(text, "time", pos, segEnd);
                var temp = numX10(text, "air_temperature", pos, segEnd);
                if (tStr != null && temp != -999999) {
                    var epoch = isoEpoch(tStr as String);
                    var n1 = findFrom(text, "\"next_1_hours\"", pos);
                    var sym = null as String?;
                    var amt = -1;
                    if (n1 >= 0 && n1 < segEnd) {
                        sym = strAfter(text, "symbol_code", n1, segEnd);
                        amt = numX10(text, "precipitation_amount", n1, segEnd);
                    }
                    if (sym == null) {
                        var n6 = findFrom(text, "\"next_6_hours\"", pos);
                        if (n6 >= 0 && n6 < segEnd) {
                            sym = strAfter(text, "symbol_code", n6, segEnd);
                        }
                    }
                    var id = symbolId(sym == null ? "cloudy" : sym as String);
                    if (epoch > 0) {
                        addEntry(entries, entry(epoch, id, 0, amt,
                            (temp + 5) / 10));
                        if (svc != null && epoch >= now - 3600
                                && !(svc as ProviderService).hasCurrent()) {
                            (svc as ProviderService).setCurrent(currentDict(
                                id, temp, -999999,
                                num(text, "relative_humidity", pos, segEnd),
                                numX10(text, "wind_speed", pos, segEnd),
                                num(text, "wind_from_direction", pos, segEnd),
                                amt, -999999, epoch));
                        }
                    }
                }
                pos += 8;
            }
        } else if (p == 4) {
            var pos2 = 0;
            while (true) {
                pos2 = findFrom(text, "\"startTime\"", pos2);
                if (pos2 < 0) { break; }
                var next2 = findFrom(text, "\"startTime\"", pos2 + 11);
                var seg2 = next2 < 0 ? end : next2;
                var start = strAfter(text, "startTime", pos2, seg2);
                var tempF = num(text, "temperature", pos2, seg2);
                var pop = num(text, "value", pos2, seg2);
                var shortF = strAfter(text, "shortForecast", pos2, seg2);
                if (start != null && tempF != -999999) {
                    var epoch2 = isoEpoch(start as String);
                    var tempC = (tempF - 32) * 5 / 9;
                    var id2 = nwsId(shortF == null ? "" : shortF as String,
                        pop < 0 ? 0 : pop);
                    if (epoch2 > 0) {
                        addEntry(entries, entry(epoch2, id2,
                            pop < 0 ? 0 : pop, -1, tempC));
                        if (svc != null
                                && !(svc as ProviderService).hasCurrent()) {
                            var windMph = strAfter(text, "windSpeed",
                                pos2, seg2);
                            var mph = 0;
                            if (windMph != null) {
                                var wn = (windMph as String).toNumber();
                                mph = wn == null ? 0 : wn as Number;
                            }
                            (svc as ProviderService).setCurrent(currentDict(
                                id2, tempC * 10, -999999, -1,
                                mph * 45 / 10, -1, -1, -999999, epoch2));
                        }
                    }
                }
                pos2 += 11;
            }
        } else if (p == 5) {
            if (svc != null) {
                var cp = findFrom(text, "\"current\"", 0);
                if (cp >= 0) {
                    var temp3 = numX10(text, "temp_c", cp, end);
                    if (temp3 != -999999) {
                        (svc as ProviderService).setCurrent(currentDict(
                            waId(num(text, "code", cp, end)), temp3,
                            numX10(text, "feelslike_c", cp, end),
                            num(text, "humidity", cp, end),
                            waWind(text, cp, end),
                            num(text, "wind_degree", cp, end),
                            numX10(text, "precip_mm", cp, end),
                            numX10(text, "uv", cp, end), now));
                    }
                }
            }
            var pos3 = 0;
            while (true) {
                pos3 = findFrom(text, "\"time_epoch\"", pos3);
                if (pos3 < 0) { break; }
                var next3 = findFrom(text, "\"time_epoch\"", pos3 + 12);
                var seg3 = next3 < 0 ? end : next3;
                var epoch3 = num(text, "time_epoch", pos3, seg3);
                var temp4 = numX10(text, "temp_c", pos3, seg3);
                if (epoch3 > 0 && temp4 != -999999) {
                    addEntry(entries, entry(epoch3,
                        waId(num(text, "code", pos3, seg3)),
                        num(text, "chance_of_rain", pos3, seg3),
                        numX10(text, "precip_mm", pos3, seg3),
                        (temp4 + 5) / 10));
                }
                pos3 += 12;
            }
        } else {
            if (svc != null) {
                var cp2 = findFrom(text, "\"currently\"", 0);
                if (cp2 >= 0) {
                    var temp5 = numX10(text, "temperature", cp2, end);
                    var icon = strAfter(text, "icon", cp2, end);
                    if (temp5 != -999999) {
                        (svc as ProviderService).setCurrent(currentDict(
                            iconId(icon == null ? "" : icon as String), temp5,
                            numX10(text, "apparentTemperature", cp2, end),
                            numX10(text, "humidity", cp2, end) * 10,
                            numX10(text, "windSpeed", cp2, end),
                            num(text, "windBearing", cp2, end),
                            numX10(text, "precipIntensity", cp2, end),
                            numX10(text, "uvIndex", cp2, end), now));
                    }
                }
            }
            var hp = findFrom(text, "\"hourly\"", 0);
            var pos4 = hp < 0 ? 0 : hp;
            var daily = findFrom(text, "\"daily\"", pos4);
            var limit = daily < 0 ? end : daily;
            while (true) {
                pos4 = findFrom(text, "\"time\"", pos4);
                if (pos4 < 0 || pos4 >= limit) { break; }
                var next4 = findFrom(text, "\"time\"", pos4 + 6);
                var seg4 = next4 < 0 || next4 > limit ? limit : next4;
                var epoch4 = num(text, "time", pos4, seg4);
                var temp6 = numX10(text, "temperature", pos4, seg4);
                var icon2 = strAfter(text, "icon", pos4, seg4);
                if (epoch4 > 0 && temp6 != -999999) {
                    addEntry(entries, entry(epoch4,
                        iconId(icon2 == null ? "" : icon2 as String),
                        numX10(text, "precipProbability", pos4, seg4) * 10,
                        numX10(text, "precipIntensity", pos4, seg4),
                        (temp6 + 5) / 10));
                }
                pos4 += 6;
            }
        }
    }
}
