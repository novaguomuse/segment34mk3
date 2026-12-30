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
    hidden var _forecastCnt as Number = 8;
    hidden var _fallbackTried as Boolean = false;
    hidden var _forecastDue as Boolean = true;
    hidden var _fullHorizon as Boolean = true;
    hidden var _oneCallEntries as Array<Dictionary> = [] as Array<Dictionary>;
    hidden var _oneCallStart as Number = 0;
    hidden var _oneCallNeeded as Number = 0;
    hidden var _oneCallPage as Number = 0;
    hidden var _oneCallLastT as Number = 0;
    hidden var _oneCallNextStart as Number = 0;
    hidden var _oneCallNextCnt as Number = 4;
    hidden var _refineEntries as Array<Dictionary> = [] as Array<Dictionary>;
    hidden var _refineStart as Number = 0;
    hidden var _refineNeeded as Number = 0;
    hidden var _refinePage as Number = 0;
    hidden var _refineLastT as Number = 0;
    hidden var _refineNextStart as Number = 0;
    hidden var _refineNextCnt as Number = 4;
    hidden var _hourlyRainResult as Array? = null;

    function initialize() {}

    // Chain the forecast request from the current-conditions callback.
    // Firing both in parallel leaves forecast failure silent and can lose
    // the forecast callback when the background process ends first.
    function fetchWeather(lat as Float, lon as Float, apiKey as String,
            currentDue as Boolean, forecastDue as Boolean,
            fullHorizon as Boolean) as Void {
        _lat = lat;
        _lon = lon;
        _apiKey = apiKey;
        _forecastDue = forecastDue;
        _fullHorizon = fullHorizon;
        if (!currentDue) {
            if (forecastDue) { fetchForecast(); } else { scheduleNext(true); }
            return;
        }
        fetchOneCallCurrent();
    }


    // Everything One Call by default. Current condition from One Call
    // current endpoint at configured interval, counts 500/day cap.
    // Free current endpoint only on cap/failure/unavailable.
    hidden function fetchOneCallCurrent() as Void {
        if (!reserveOneCall()) { fetchFreeCurrentFallback(); return; }
        Communications.makeWebRequest(
            "https://api.openweathermap.org/data/4.0/onecall/current",
            { "lat" => _lat, "lon" => _lon, "appid" => _apiKey,
              "units" => "metric" },
            { :method => Communications.HTTP_REQUEST_METHOD_GET,
              :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON },
            method(:onOneCallCurrentResponse)
        );
    }

    hidden function fetchFreeCurrentFallback() as Void {
        Communications.makeWebRequest(
            "https://api.openweathermap.org/data/2.5/weather",
            { "lat" => _lat, "lon" => _lon, "appid" => _apiKey,
              "units" => "metric" },
            { :method => Communications.HTTP_REQUEST_METHOD_GET,
              :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON },
            method(:onCurrentResponse)
        );
    }

    static function parseOneCallCurrent(data as Dictionary) as Dictionary? {
        var list = data.get("data") as Array?;
        if (list == null || list.size() == 0) { return null; }
        var e = list[0] as Dictionary;
        var cc = {} as Dictionary;
        if (e.get("temp") != null) {
            cc["temperature"] = Math.round(
                (e.get("temp") as Numeric).toFloat()).toNumber();
        }
        if (e.get("feels_like") != null) {
            cc["feelsLikeTemperature"] =
                (e.get("feels_like") as Numeric).toFloat();
        }
        if (e.get("humidity") != null) {
            cc["relativeHumidity"] = (e.get("humidity") as Numeric).toNumber();
        }
        if (e.get("wind_speed") != null) {
            cc["windSpeed"] = (e.get("wind_speed") as Numeric).toFloat();
        }
        if (e.get("wind_deg") != null) {
            cc["windBearing"] = (e.get("wind_deg") as Numeric).toNumber();
        }
        if (e.get("wind_gust") != null) {
            cc["windGust"] = (e.get("wind_gust") as Numeric).toFloat();
        }
        if (e.get("uvi") != null) {
            cc["uvIndex"] = (e.get("uvi") as Numeric).toFloat();
        }
        var precip = 0.0f;
        var rain = e.get("rain") as Dictionary?;
        if (rain != null && rain.get("1h") != null) {
            precip += (rain.get("1h") as Numeric).toFloat();
        }
        var snow = e.get("snow") as Dictionary?;
        if (snow != null && snow.get("1h") != null) {
            precip += (snow.get("1h") as Numeric).toFloat();
        }
        if (precip > 0.0f) { cc["precipitationAmount"] = precip; }
        var weather = e.get("weather") as Array?;
        if (weather != null && weather.size() > 0) {
            var id = (weather[0] as Dictionary).get("id");
            if (id != null) {
                cc["owmConditionId"] = (id as Numeric).toNumber();
                cc["condition"] = owmCodeToGarmin((id as Numeric).toNumber());
            }
        }
        if (e.get("dt") != null) {
            cc["observationTime"] = (e.get("dt") as Numeric).toNumber();
        }
        return cc.get("owmConditionId") == null ? null : cc;
    }

    function onOneCallCurrentResponse(responseCode as Number,
            data as Dictionary?) as Void {
        if (responseCode != 200 || data == null) {
            fetchFreeCurrentFallback(); return;
        }
        var cc = parseOneCallCurrent(data as Dictionary);
        if (cc == null) { fetchFreeCurrentFallback(); return; }
        storeCurrent(cc as Dictionary);
    }

    hidden function storeCurrent(cc_data as Dictionary) as Void {
        var now = Time.now().value();
        var fHigh = Application.Storage.getValue("owm_forecast_high");
        var fLow = Application.Storage.getValue("owm_forecast_low");
        if (fHigh != null) { cc_data["highTemperature"] = fHigh as Number; }
        if (fLow != null) { cc_data["lowTemperature"] = fLow as Number; }
        var oldCc = Application.Storage.getValue("current_conditions") as Dictionary?;
        if (oldCc != null && oldCc.get("precipitationChance") != null) {
            cc_data["precipitationChance"] =
                oldCc.get("precipitationChance") as Number;
        }
        cc_data["observationLocationPosition"] = [_lat, _lon];
        cc_data["timestamp"] = now;
        Application.Storage.deleteValue("wx_error");
        Application.Storage.setValue("current_conditions", cc_data);
        Application.Storage.setValue("wx_last_update", now);
        if (_forecastDue) { fetchForecast(); } else { scheduleNext(true); }
    }

    hidden function fetchForecast() as Void {
        // One Call hourly first, 4 records/page. Measured cnt4 is
        // 4231B, near proven 4120B; cnt10 would be about 9.9KB.
        // Full horizon 31-40 slots = 8-10 pages on the 4h cadence;
        // near segment 12-16 slots = 3-4 pages on 1h/2h cadence
        // while tomorrow segment is fresh. Any failure/cap falls
        // back to free 3h forecast fallback below.
        _oneCallEntries = [] as Array<Dictionary>;
        _oneCallPage = 0;
        _oneCallLastT = 0;
        _oneCallNextCnt = FetchPolicy.oneCallPageCnt();
        var now = Time.now().value();
        _oneCallStart = (now / 3600) * 3600;
        _oneCallNextStart = _oneCallStart;
        var sched = FetchPolicy.currentSchedule();
        if (sched == null) {
            _oneCallNeeded = 24;
        } else if (_fullHorizon) {
            _oneCallNeeded = FetchPolicy.hourlySlotCount(
                now, System.getClockTime().timeZoneOffset,
                sched[0] as Number, sched[1] as Number);
        } else {
            _oneCallNeeded = FetchPolicy.nearSlotCount(
                now, System.getClockTime().timeZoneOffset,
                sched[0] as Number, sched[1] as Number);
        }
        fetchOneCallPage();
    }

    hidden function reserveOneCall() as Boolean {
        var day = Application.Storage.getValue("onecall_day") as Number?;
        var count = Application.Storage.getValue("onecall_count") as Number?;
        var d = FetchPolicy.oneCallDecision(
            day == null ? 0 : (day as Number),
            count == null ? 0 : (count as Number), Time.now().value());
        Application.Storage.setValue("onecall_day", d[1] as Number);
        Application.Storage.setValue("onecall_count", d[2] as Number);
        return d[0] as Boolean;
    }

    hidden function fetchOneCallPage() as Void {
        var remaining = _oneCallNeeded - _oneCallEntries.size();
        if (remaining <= 0) { finishOneCall(); return; }
        if (_oneCallPage >= 12) { fetchFreeForecastFallback(); return; }
        if (!reserveOneCall()) { fetchFreeForecastFallback(); return; }
        var cnt = _oneCallNextCnt;
        if (cnt > remaining) { cnt = remaining; }
        if (cnt > 4) { cnt = 4; }
        if (cnt <= 0) { cnt = remaining < 4 ? remaining : 4; }
        Communications.makeWebRequest(
            "https://api.openweathermap.org/data/4.0/onecall/timeline/1h",
            { "lat" => _lat, "lon" => _lon, "appid" => _apiKey,
              "units" => "metric", "start" => _oneCallNextStart,
              "cnt" => cnt },
            { :method => Communications.HTTP_REQUEST_METHOD_GET,
              :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON },
            method(:onOneCallResponse)
        );
    }

    // Parse one official One Call 4.0 hourly page:
    // {lat, lon, timezone, timezone_offset, data:[{dt,temp,pop,weather,
    // wind_speed,wind_deg,wind_gust,uvi,rain:{1h},snow:{1h}}], prev, next}
    // next/prev are fully prepared URLs; only start/cnt are extracted
    // from next (appid in URL is never reused or logged).
    // Returns [ok, entries, nextStart, nextCnt, lastDt].
    // Duplicate boundary slot is skipped; any gap, out-of-order slot,
    // malformed record, or non-progressing next makes ok=false so the
    // caller falls back to the free 3h forecast fallback.
    static function parseOneCallPage(data as Dictionary, expectedStart as Number,
            lastDt as Number, maxEntries as Number) as Array {
        return parseOneCallPageStep(data, expectedStart, lastDt, maxEntries,
            3600, "1h");
    }

    static function parseOneCallPageStep(data as Dictionary, expectedStart as Number,
            lastDt as Number, maxEntries as Number, stepSec as Number,
            segment as String) as Array {
        var fail = [false, [] as Array<Dictionary>, 0, 0, lastDt] as Array;
        var list = data.get("data") as Array?;
        if (list == null || list.size() == 0) { return fail; }
        var entries = [] as Array<Dictionary>;
        var expected = expectedStart;
        var last = lastDt;
        for (var i = 0; i < list.size() && entries.size() < maxEntries; i++) {
            var e = list[i] as Dictionary?;
            if (e == null) { return fail; }
            var dtObj = (e as Dictionary).get("dt");
            if (dtObj == null) { return fail; }
            var dt = (dtObj as Numeric).toNumber();
            if (dt == last) { continue; }
            // First record may be current hour or next hour if start is
            // rounded by the API; after that slots must be contiguous.
            if (last == 0 && entries.size() == 0) {
                if (dt < expectedStart || dt > expectedStart + stepSec) { return fail; }
                expected = dt;
            }
            if (dt != expected) { return fail; }
            var tmp = {} as Dictionary;
            tmp["forecastTime"] = dt;
            var weather = (e as Dictionary).get("weather") as Array?;
            if (weather != null && weather.size() > 0) {
                var id = (weather[0] as Dictionary).get("id");
                if (id != null) {
                    tmp["condition"] = owmCodeToGarmin((id as Numeric).toNumber());
                    tmp["owmConditionId"] = (id as Numeric).toNumber();
                }
            }
            var temp = (e as Dictionary).get("temp");
            if (temp != null) { tmp["temperature"] = Math.round((temp as Numeric).toFloat()).toNumber(); }
            var ws = (e as Dictionary).get("wind_speed");
            if (ws != null) { tmp["windSpeed"] = (ws as Numeric).toFloat(); }
            var wd = (e as Dictionary).get("wind_deg");
            if (wd != null) { tmp["windBearing"] = (wd as Numeric).toNumber(); }
            var wg = (e as Dictionary).get("wind_gust");
            if (wg != null) { tmp["windGust"] = (wg as Numeric).toFloat(); }
            var pop = (e as Dictionary).get("pop");
            if (pop != null) {
                var p = (pop as Numeric).toFloat();
                if (p < 0.0f) { p = 0.0f; }
                if (p > 1.0f) { p = 1.0f; }
                tmp["precipitationChance"] = Math.round(p * 100).toNumber();
            }
            var uvi = (e as Dictionary).get("uvi");
            if (uvi != null) { tmp["uvIndex"] = (uvi as Numeric).toFloat(); }
            var precip = 0.0f;
            var rain = (e as Dictionary).get("rain") as Dictionary?;
            if (rain != null && (rain as Dictionary).get("1h") != null) {
                precip += ((rain as Dictionary).get("1h") as Numeric).toFloat();
            }
            var snow = (e as Dictionary).get("snow") as Dictionary?;
            if (snow != null && (snow as Dictionary).get("1h") != null) {
                precip += ((snow as Dictionary).get("1h") as Numeric).toFloat();
            }
            if (precip > 0.0f) { tmp["precipitationAmount"] = precip; }
            var wet = precip > 0.0f;
            if (tmp.get("precipitationChance") != null
                    && (tmp.get("precipitationChance") as Number) >= 50) { wet = true; }
            if (tmp.get("owmConditionId") != null) {
                var oid = tmp.get("owmConditionId") as Number;
                if (oid >= 200 && oid < 700) { wet = true; }
            }
            tmp["wet"] = wet ? 1 : 0;
            entries.add(tmp);
            last = dt;
            expected = dt + stepSec;
        }
        if (entries.size() == 0) { return fail; }
        var nextStart = 0;
        var nextCnt = 0;
        var next = data.get("next") as String?;
        if (next != null) {
            var parsed = parseOneCallNextSegment(next as String, segment);
            nextStart = parsed[0] as Number;
            nextCnt = parsed[1] as Number;
            // A next link must advance exactly to the next needed slot.
            if (nextStart != 0 && nextStart != expected) { return fail; }
        }
        return [true, entries, nextStart, nextCnt, last] as Array;
    }

    // [start, cnt] from an official next URL, [0,0] if absent/invalid.
    static function parseOneCallNext(url as String) as Array {
        return parseOneCallNextSegment(url, "1h");
    }

    static function parseOneCallNextSegment(url as String, segment as String) as Array {
        var prefix = "https://api.openweathermap.org/data/4.0/onecall/timeline/"
            + segment + "?";
        if (url.length() <= prefix.length()
                || !url.substring(0, prefix.length()).equals(prefix)) {
            return [0, 0] as Array;
        }
        return [queryParamNumber(url, "start"),
            queryParamNumber(url, "cnt")] as Array;
    }

    static function queryParamNumber(url as String, name as String) as Number {
        var needle = name + "=";
        var idx = url.find(needle);
        if (idx == null) { return 0; }
        var start = (idx as Number) + needle.length();
        var value = 0;
        var seen = false;
        for (var i = start; i < url.length(); i++) {
            var ch = url.substring(i, i + 1);
            if (ch.equals("&")) { break; }
            var digit = "0123456789".find(ch);
            if (digit == null) { return 0; }
            value = value * 10 + (digit as Number);
            seen = true;
        }
        return seen ? value : 0;
    }

    // First wet/dry transition from parsed One Call entries, or null.
    // Wet includes rain and snow condition ids, precip amount, pop>=50.
    static function transitionFromEntries(entries as Array<Dictionary>,
            horizonEnd as Number) as Array? {
        var startWet = null as Boolean?;
        for (var i = 0; i < entries.size(); i++) {
            var e = entries[i] as Dictionary;
            var t = e.get("forecastTime") as Number?;
            if (t == null) { continue; }
            if (horizonEnd != 0 && (t as Number) >= horizonEnd) { break; }
            var wet = entryWet(e);
            if (startWet == null) { startWet = wet; continue; }
            if (wet != (startWet as Boolean)) {
                var pop = e.get("precipitationChance");
                return [wet ? 0 : 1, t as Number,
                    pop == null ? 0 : pop as Number] as Array;
            }
        }
        return null;
    }

    static function entryWet(e as Dictionary) as Boolean {
        if (e.get("wet") != null) { return (e.get("wet") as Number) == 1; }
        if (e.get("owmConditionId") != null) {
            var id = e.get("owmConditionId") as Number;
            if (id >= 200 && id < 700) { return true; }
        }
        if (e.get("precipitationAmount") != null
                && (e.get("precipitationAmount") as Float) > 0.0f) { return true; }
        return e.get("precipitationChance") != null
            && (e.get("precipitationChance") as Number) >= 50;
    }

    // Resolve Line2 transition through full fetched horizon. Near
    // fetches may end before transition: preserve existing full-horizon
    // transition beyond near coverage, else use stored tomorrow
    // precipitation start/end. No sleep cutoff.
    static function resolveTransition(entries as Array<Dictionary>, tomorrow as Array?,
            existing as Array?, now as Number, slotSec as Number) as Array? {
        var found = transitionFromEntries(entries, 0);
        if (found != null) { return found; }
        if (entries.size() == 0) { return null; }
        var first = entries[0] as Dictionary;
        var startWet = entryWet(first);
        var lastT = 0;
        for (var i = 0; i < entries.size(); i++) {
            var t = (entries[i] as Dictionary).get("forecastTime") as Number?;
            if (t != null && (t as Number) > lastT) { lastT = t as Number; }
        }
        var wantKind = startWet ? 1 : 0;
        if (existing != null && existing.size() >= 2
                && (existing[0] as Number) == wantKind) {
            var at = existing[1] as Number;
            if (at > now && at > lastT) { return existing; }
        }
        if (tomorrow != null && tomorrow.size() >= 7) {
            var at2 = (tomorrow[startWet ? 6 : 4] as Number);
            if (at2 > now && at2 > lastT) {
                var pop = startWet ? 0 : tomorrow[3] as Number;
                return [wantKind, at2, pop] as Array;
            }
        }
        return [startWet ? 3 : 2, lastT + slotSec, 0] as Array;
    }

    static function shouldRefine15(transition as Array?, now as Number) as Boolean {
        if (transition == null) { return false; }
        var kind = transition[0] as Number;
        var at = transition[1] as Number;
        return (kind == 0 || kind == 1) && at > now && at - now <= 7200;
    }

    // Hourly data identifies transition hour [transitionAt-3600,
    // transitionAt). Refine only that hour: 4 records, 1 call.
    static function refineStart(transitionAt as Number) as Number {
        return transitionAt - 3600;
    }

    static function refineSlotCount() as Number { return 4; }

    // First 15min slot flipped from hourly start state. No flip in
    // transition hour means transition remains at hourly boundary.
    static function refinedTransition(entries as Array<Dictionary>,
            hourly as Array) as Array {
        var kind = hourly[0] as Number;
        var startWet = kind == 1;
        for (var i = 0; i < entries.size(); i++) {
            var e = entries[i] as Dictionary;
            var wet = false;
            if (e.get("wet") != null) {
                wet = (e.get("wet") as Number) == 1;
            } else if (e.get("precipitationChance") != null) {
                wet = (e.get("precipitationChance") as Number) >= 50;
            }
            if (wet != startWet) {
                var pop = e.get("precipitationChance");
                return [kind, e.get("forecastTime") as Number,
                    pop == null ? hourly[2] as Number : pop as Number] as Array;
            }
        }
        return hourly;
    }

    function onOneCallResponse(responseCode as Number, data as Dictionary?) as Void {
        if (responseCode != 200 || data == null) { fetchFreeForecastFallback(); return; }
        var remaining = _oneCallNeeded - _oneCallEntries.size();
        var expected = (_oneCallLastT == 0) ? _oneCallStart : _oneCallLastT + 3600;
        var parsed = parseOneCallPage(data as Dictionary, expected,
            _oneCallLastT, remaining);
        if (!(parsed[0] as Boolean)) { fetchFreeForecastFallback(); return; }
        var entries = parsed[1] as Array<Dictionary>;
        for (var i = 0; i < entries.size(); i++) { _oneCallEntries.add(entries[i]); }
        _oneCallLastT = parsed[4] as Number;
        _oneCallPage++;
        if (_oneCallEntries.size() >= _oneCallNeeded) { finishOneCall(); return; }
        var nextStart = parsed[2] as Number;
        if (nextStart == 0) { fetchFreeForecastFallback(); return; }
        _oneCallNextStart = nextStart;
        _oneCallNextCnt = parsed[3] as Number;
        fetchOneCallPage();
    }

    hidden function finishOneCall() as Void {
        if (_oneCallEntries.size() < _oneCallNeeded) { fetchFreeForecastFallback(); return; }
        // Full horizon: scan through tomorrow sleep, no today-sleep
        // cutoff. Near horizon: preserve stored tomorrow/existing
        // transition beyond near coverage for Line2 suffix.
        var tomorrow = _fullHorizon ? null
            : Application.Storage.getValue("tomorrow_weather") as Array?;
        var existing = _fullHorizon ? null
            : Application.Storage.getValue("rain_forecast") as Array?;
        _hourlyRainResult = resolveTransition(_oneCallEntries, tomorrow,
            existing, Time.now().value(), 3600);
        var now = Time.now().value();
        if (RainForecast.isEnabled() && shouldRefine15(_hourlyRainResult, now)) {
            _refineEntries = [] as Array<Dictionary>;
            _refinePage = 0;
            _refineLastT = 0;
            _refineStart = refineStart(
                (_hourlyRainResult as Array)[1] as Number);
            _refineNextStart = _refineStart;
            _refineNeeded = refineSlotCount();
            _refineNextCnt = FetchPolicy.oneCallPageCnt();
            fetchRefinePage();
            return;
        }
        storeOneCall(_hourlyRainResult);
    }

    // Conditional 15min refinement: transition hour only,
    // 4 records, exactly 1 call, reserves against 500/day cap.
    // At most 1 extra call per forecast cycle, still under 500 cap.
    // Failure or cap keeps hourly result; no retry loop.
    hidden function fetchRefinePage() as Void {
        var remaining = _refineNeeded - _refineEntries.size();
        if (remaining <= 0) { finishRefine(); return; }
        if (_refinePage >= 1) { storeOneCall(_hourlyRainResult); return; }
        if (!reserveOneCall()) { storeOneCall(_hourlyRainResult); return; }
        var cnt = _refineNextCnt;
        if (cnt > remaining) { cnt = remaining; }
        if (cnt > 4) { cnt = 4; }
        if (cnt <= 0) { cnt = remaining < 4 ? remaining : 4; }
        Communications.makeWebRequest(
            "https://api.openweathermap.org/data/4.0/onecall/timeline/15min",
            { "lat" => _lat, "lon" => _lon, "appid" => _apiKey,
              "units" => "metric", "start" => _refineNextStart,
              "cnt" => cnt },
            { :method => Communications.HTTP_REQUEST_METHOD_GET,
              :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON },
            method(:onRefineResponse)
        );
    }

    function onRefineResponse(responseCode as Number, data as Dictionary?) as Void {
        if (responseCode != 200 || data == null) {
            storeOneCall(_hourlyRainResult); return;
        }
        var remaining = _refineNeeded - _refineEntries.size();
        var expected = (_refineLastT == 0) ? _refineStart : _refineLastT + 900;
        var parsed = parseOneCallPageStep(data as Dictionary, expected,
            _refineLastT, remaining, 900, "15min");
        if (!(parsed[0] as Boolean)) { storeOneCall(_hourlyRainResult); return; }
        var entries = parsed[1] as Array<Dictionary>;
        for (var i = 0; i < entries.size(); i++) { _refineEntries.add(entries[i]); }
        _refineLastT = parsed[4] as Number;
        _refinePage++;
        finishRefine();
    }

    hidden function finishRefine() as Void {
        var refined = (_hourlyRainResult == null) ? null
            : refinedTransition(_refineEntries, _hourlyRainResult as Array);
        // Accept only a transition in the approved 2h window, with
        // one slot tolerance for the hourly boundary.
        if (refined != null
                && (refined[1] as Number) <= Time.now().value() + 7200 + 900) {
            storeOneCall(refined);
        } else {
            storeOneCall(_hourlyRainResult);
        }
    }

    hidden function storeOneCall(rainResult as Array?) as Void {
        var hf = [] as Array<Dictionary>;
        var high = null as Number?; var low = null as Number?;
        for (var i = 0; i < _oneCallEntries.size(); i++) {
            if (i < 8) { hf.add(_oneCallEntries[i]); }
            if (i < 24 && _oneCallEntries[i].get("temperature") != null) {
                var t = _oneCallEntries[i].get("temperature") as Number;
                if (high == null || t > (high as Number)) { high = t; }
                if (low == null || t < (low as Number)) { low = t; }
            }
        }
        Application.Storage.setValue("hourly_forecast", hf);
        // Near segment preserves full-horizon high/low and tomorrow.
        if (_fullHorizon) {
            if (high != null) { Application.Storage.setValue("owm_forecast_high", high); }
            if (low != null) { Application.Storage.setValue("owm_forecast_low", low); }
        } else {
            high = Application.Storage.getValue("owm_forecast_high") as Number?;
            low = Application.Storage.getValue("owm_forecast_low") as Number?;
        }
        var schedule = FetchPolicy.currentSchedule();
        if (RainForecast.isEnabled() && rainResult != null) {
            Application.Storage.setValue("rain_forecast", rainResult);
        }
        if (_fullHorizon && RainForecast.isSmartTomorrowEnabled()) {
            var now = Time.now().value(); var tz = System.getClockTime().timeZoneOffset;
            var tomorrow = (schedule == null)
                ? RainForecast.tomorrowFromEntries(_oneCallEntries, now, tz)
                : RainForecast.tomorrowFromEntriesInWindow(_oneCallEntries,
                    RainForecast.tomorrowWindowForSchedule(now, tz,
                        schedule[0] as Number, schedule[1] as Number));
            if (tomorrow != null) {
                Application.Storage.setValue("tomorrow_weather", tomorrow);
                Application.Storage.setValue("owm_tomorrow_last_update", now);
            }
        }
        var cc = Application.Storage.getValue("current_conditions") as Dictionary?;
        if (cc != null && hf.size() > 0) {
            if (hf[0].get("precipitationChance") != null) { cc["precipitationChance"] = hf[0].get("precipitationChance"); }
            if (high != null) { cc["highTemperature"] = high; }
            if (low != null) { cc["lowTemperature"] = low; }
            Application.Storage.setValue("current_conditions", cc);
        }
        Application.Storage.deleteValue("wx_error");
        Application.Storage.setValue("owm_forecast_last_update", Time.now().value());
        scheduleNext(true);
    }

    hidden function fetchFreeForecastFallback() as Void {
        _fallbackTried = false;
        var cnt = 8;
        var schedule = FetchPolicy.currentSchedule();
        if (schedule != null) {
            cnt = FetchPolicy.forecastSlotCount(Time.now().value(),
                System.getClockTime().timeZoneOffset,
                schedule[0] as Number, schedule[1] as Number);
        }
        fetchForecastWithCount(cnt);
    }

    // Dynamic cnt covers now through tomorrow sleep start, typically
    // 11-14 slots (estimated 5.6-7.0KB). 24 entries (~11.8KB) failed on
    // device; 8 entries (~4.1KB) is proven. On dynamic failure, retry
    // once at cnt=8. Normal cycle is exactly 2 requests: current plus
    // this forecast. Fallback is a third request only after failure.
    hidden function fetchForecastWithCount(cnt as Number) as Void {
        if (_apiKey.length() == 0) { return; }
        _forecastCnt = cnt;
        Communications.makeWebRequest(
            "https://api.openweathermap.org/data/2.5/forecast",
            { "lat" => _lat, "lon" => _lon, "appid" => _apiKey, "units" => "metric", "cnt" => cnt },
            { :method => Communications.HTTP_REQUEST_METHOD_GET,
              :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON },
            method(:onForecastResponse)
        );
    }

    hidden function forecastFailed(responseCode as Number) as Void {
        if (FetchPolicy.shouldFallbackToEight(_forecastCnt, _fallbackTried)) {
            _fallbackTried = true;
            fetchForecastWithCount(8);
            return;
        }
        Application.Storage.setValue("wx_error", "OWM FCST " + responseCode.toString());
        scheduleNext(false);
    }

    hidden function scheduleNext(success as Boolean) as Void {
        var now = Time.now().value();
        var lastCurrent = Application.Storage.getValue("wx_last_update") as Number?;
        var lastForecast = Application.Storage.getValue(
            "owm_forecast_last_update") as Number?;
        var plan = FetchPolicy.fetchPlan(now,
            lastCurrent == null ? 0 : (lastCurrent as Number),
            lastForecast == null ? 0 : (lastForecast as Number),
            FetchPolicy.nextTransitionAt(now),
            FetchPolicy.configuredInterval(), FetchPolicy.currentInterval(),
            FetchPolicy.tomorrowSegmentFresh(now), false);
        var delay = plan[3] as Number;
        if (delay <= 0) { delay = FetchPolicy.currentInterval(); }
        if (success) {
            Application.Storage.deleteValue("wx_retry_used");
        } else {
            var retryUsed = Application.Storage.getValue("wx_retry_used") as Boolean?;
            var decision = FetchPolicy.failureDecision(
                retryUsed != null && (retryUsed as Boolean), delay);
            delay = decision[0] as Number;
            if (decision[1] as Boolean) {
                Application.Storage.setValue("wx_retry_used", true);
            } else {
                Application.Storage.deleteValue("wx_retry_used");
            }
        }
        // scheduleAt defers out of sleep to wake-1h.
        FetchPolicy.scheduleAt(now + delay);
    }

    // Receives current-conditions JSON from OWM and stores it in Application.Storage
    // using the same format as Segment34View.storeWeatherData().
    function onCurrentResponse(responseCode as Number, data as Dictionary?) as Void {
        //System.println(["OWM onCurrentResponse", responseCode, data]);
        if (responseCode == 401 || responseCode == 403) {
            Application.Storage.setValue("wx_error", "OWM: INVALID API KEY");
            if (_forecastDue) { fetchForecast(); } else { scheduleNext(false); }
            return;
        }
        if (responseCode != 200 || data == null) {
            // Keep cached data, surface the failure, still try forecast.
            Application.Storage.setValue("wx_error", "OWM: CURRENT FAILED");
            if (_forecastDue) { fetchForecast(); } else { scheduleNext(false); }
            return;
        }
        Application.Storage.deleteValue("wx_error");

        var now = Time.now().value();
        var cc_data = {} as Dictionary;

        var main = data.get("main") as Dictionary?;
        if (main != null) {
            var temp = main.get("temp");
            if (temp != null) { cc_data["temperature"] = Math.round(temp as Float).toNumber(); }
            var feelsLike = main.get("feels_like");
            if (feelsLike != null) { cc_data["feelsLikeTemperature"] = (feelsLike as Numeric).toFloat(); }
            var humidity = main.get("humidity");
            if (humidity != null) { cc_data["relativeHumidity"] = humidity as Number; }
            // High/low come from forecast aggregation (owm_forecast_high/low), not
            // from the current-conditions endpoint whose temp_max/temp_min only
            // reflect the current 3-hour observation window.
            var fHigh = Application.Storage.getValue("owm_forecast_high");
            var fLow  = Application.Storage.getValue("owm_forecast_low");
            if (fHigh != null) { cc_data["highTemperature"] = fHigh as Number; }
            if (fLow  != null) { cc_data["lowTemperature"]  = fLow  as Number; }
            // Precipitation chance also only comes from the forecast. Carry
            // the previous forecast's value over so "p" does not blank out
            // until the chained forecast fetch lands and patches it.
            var oldCc = Application.Storage.getValue("current_conditions") as Dictionary?;
            if (oldCc != null) {
                var oldPop = oldCc.get("precipitationChance");
                if (oldPop != null) { cc_data["precipitationChance"] = oldPop as Number; }
            }
        }

        var wind = data.get("wind") as Dictionary?;
        if (wind != null) {
            var speed = wind.get("speed");
            if (speed != null) { cc_data["windSpeed"] = (speed as Float).toFloat(); }
            var deg = wind.get("deg");
            if (deg != null) { cc_data["windBearing"] = deg as Number; }
            var gust = wind.get("gust");
            if (gust != null) { cc_data["windGust"] = (gust as Float).toFloat(); }
        }

        var rain = data.get("rain") as Dictionary?;
        var snow = data.get("snow") as Dictionary?;
        var precipMmh = 0.0f;
        if (rain != null) {
            var r1h = rain.get("1h");
            if (r1h != null) { precipMmh += (r1h as Float).toFloat(); }
        }
        if (snow != null) {
            var s1h = snow.get("1h");
            if (s1h != null) { precipMmh += (s1h as Float).toFloat(); }
        }
        if (precipMmh > 0.0f) { cc_data["precipitationAmount"] = precipMmh; }

        var weather = data.get("weather") as Array?;
        if (weather != null && weather.size() > 0) {
            var w0 = weather[0] as Dictionary;
            var id = w0.get("id");
            if (id != null) {
                cc_data["condition"] = owmCodeToGarmin(id as Number);
                cc_data["owmConditionId"] = id as Number;
            }
        }

        // Grab UV index from Garmin's live data if available (OWM free tier lacks it).
        if ((Weather has :getCurrentConditions)) {
            var garminCc = Weather.getCurrentConditions();
            if (garminCc != null && (garminCc has :uvIndex) && garminCc.uvIndex != null) {
                cc_data["uvIndex"] = garminCc.uvIndex;
            }
        }

        var cityName = data.get("name");
        if (cityName != null) { cc_data["cityName"] = cityName as String; }

        cc_data["observationLocationPosition"] = [_lat, _lon];
        var dt = data.get("dt");
        if (dt != null) { cc_data["observationTime"] = dt as Number; }
        cc_data["timestamp"] = now;
        Application.Storage.setValue("current_conditions", cc_data);
        Application.Storage.setValue("wx_last_update", now);
        // Forecast slots hourly only; most cycles are current-only.
        if (_forecastDue) { fetchForecast(); } else { scheduleNext(true); }
    }

    // Receives 3-hour forecast JSON from OWM and stores it in Application.Storage.
    function onForecastResponse(responseCode as Number, data as Dictionary?) as Void {
        //System.println(["OWM onForecastResponse", responseCode, data]);
        if (responseCode != 200 || data == null) {
            forecastFailed(responseCode);
            return;
        }

        var list = data.get("list") as Array?;
        if (list == null || list.size() == 0) {
            forecastFailed(responseCode);
            return;
        }

        var size = list.size();
        var hfCount = (size < 8) ? size : 8;
        var hf_data = [] as Array<Dictionary>;
        var allEntries = [] as Array<Dictionary>;
        for (var i = 0; i < size; i++) {
            var entry = list[i] as Dictionary;
            var tmp = {} as Dictionary;

            var dt = entry.get("dt");
            if (dt != null) { tmp["forecastTime"] = dt as Number; }

            var weather = entry.get("weather") as Array?;
            if (weather != null && weather.size() > 0) {
                var w0 = weather[0] as Dictionary;
                var id = w0.get("id");
                if (id != null) { tmp["condition"] = owmCodeToGarmin(id as Number); tmp["owmConditionId"] = id as Number; }
            }

            var main = entry.get("main") as Dictionary?;
            if (main != null) {
                var temp = main.get("temp");
                if (temp != null) { tmp["temperature"] = Math.round(temp as Float).toNumber(); }
            }

            var wind = entry.get("wind") as Dictionary?;
            if (wind != null) {
                var speed = wind.get("speed");
                if (speed != null) { tmp["windSpeed"] = (speed as Float).toFloat(); }
                var deg = wind.get("deg");
                if (deg != null) { tmp["windBearing"] = deg as Number; }
                var gust = wind.get("gust");
                if (gust != null) { tmp["windGust"] = (gust as Float).toFloat(); }
            }

            var pop = entry.get("pop");
            if (pop != null) { tmp["precipitationChance"] = Math.round((pop as Float) * 100).toNumber(); }

            var rain = entry.get("rain") as Dictionary?;
            var snow = entry.get("snow") as Dictionary?;
            var precipMm = 0.0f;
            if (rain != null) {
                var r3h = rain.get("3h");
                if (r3h != null) { precipMm += (r3h as Float).toFloat(); }
            }
            if (snow != null) {
                var s3h = snow.get("3h");
                if (s3h != null) { precipMm += (s3h as Float).toFloat(); }
            }
            if (precipMm > 0.0f) { tmp["precipitationAmount"] = precipMm; }
            var owmId = tmp.get("owmConditionId") as Number?;
            var popPct = tmp.get("precipitationChance") as Number?;
            tmp["wet"] = ((owmId != null && (owmId as Number) >= 200
                    && (owmId as Number) < 700)
                || precipMm > 0.0f
                || (popPct != null && (popPct as Number) >= 50)) ? 1 : 0;

            allEntries.add(tmp);
            if (i < hfCount) { hf_data.add(tmp); }
        }

        Application.Storage.setValue("hourly_forecast", hf_data);

        // Aggregate daily high/low across first 8 forecast periods.
        var dailyHigh = null as Number?;
        var dailyLow  = null as Number?;
        var schedule = FetchPolicy.currentSchedule();
        for (var i = 0; i < size && i < 8; i++) {
            var entry = list[i] as Dictionary;
            var fMain = entry.get("main") as Dictionary?;
            if (fMain != null) {
                var tMax = fMain.get("temp_max");
                var tMin = fMain.get("temp_min");
                if (tMax != null) {
                    var v = Math.round(tMax as Float).toNumber();
                    if (dailyHigh == null || v > (dailyHigh as Number)) { dailyHigh = v; }
                }
                if (tMin != null) {
                    var v2 = Math.round(tMin as Float).toNumber();
                    if (dailyLow == null || v2 < (dailyLow as Number)) { dailyLow = v2; }
                }
            }
        }
        if (dailyHigh != null) { Application.Storage.setValue("owm_forecast_high", dailyHigh); }
        if (dailyLow  != null) { Application.Storage.setValue("owm_forecast_low",  dailyLow); }

        var firstPop = (hf_data.size() > 0) ? hf_data[0].get("precipitationChance") : null;
        var cc = Application.Storage.getValue("current_conditions") as Dictionary?;
        if (cc != null) {
            if (firstPop  != null) { cc["precipitationChance"] = firstPop; }
            if (dailyHigh != null) { cc["highTemperature"] = dailyHigh as Number; }
            if (dailyLow  != null) { cc["lowTemperature"]  = dailyLow  as Number; }
            Application.Storage.setValue("current_conditions", cc);
        }
        Application.Storage.deleteValue("wx_error");
        var now = Time.now().value();
        var tz = System.getClockTime().timeZoneOffset;
        var tomorrow = null as Array?;
        if (RainForecast.isSmartTomorrowEnabled()) {
            if (schedule != null) {
                tomorrow = RainForecast.tomorrowFromEntriesInWindow(allEntries,
                    RainForecast.tomorrowWindowForSchedule(now, tz,
                        schedule[0] as Number, schedule[1] as Number));
            } else {
                tomorrow = RainForecast.tomorrowFromEntries(allEntries, now, tz);
            }
            if (tomorrow != null) {
                Application.Storage.setValue("tomorrow_weather", tomorrow);
                Application.Storage.setValue("owm_tomorrow_last_update", now);
            }
        }
        if (RainForecast.isEnabled()) {
            // Full free-fallback horizon, no today-sleep cutoff. Stored
            // tomorrow/existing only beyond fetched coverage.
            var storedTomorrow = tomorrow != null ? tomorrow
                : Application.Storage.getValue("tomorrow_weather") as Array?;
            var existing = Application.Storage.getValue("rain_forecast") as Array?;
            var rfRes = resolveTransition(allEntries, storedTomorrow,
                existing, now, 10800);
            if (rfRes != null) {
                Application.Storage.setValue("rain_forecast", rfRes);
            }
        }
        Application.Storage.setValue("owm_forecast_last_update",
            Time.now().value());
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
