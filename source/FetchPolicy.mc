import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.UserProfile;

(:background)
class FetchPolicy {
    // Current weather at configured/effective interval (Christopher
    // 15 min), independent of adaptive forecast. Clear/no-precipitation
    // or low battery stretches current to hourly; non-clear respects
    // configured. Never shorten configured longer than hourly.
    static function effectiveInterval(configured as Number, battery as Float,
            charging as Boolean, condition as Number, rainWithin24h as Boolean) as Number {
        var hourly = configured > 3600 ? configured : 3600;
        if (!charging && battery <= 10.0f) { return hourly; }
        if (condition == 0 && !rainWithin24h) { return hourly; }
        return configured;
    }

    // Adaptive forecast interval from the next precipitation transition
    // (rain, snow, hail, sleet, thunderstorm, drizzle: wet definition is
    // pop>=50, precipitation amount >0, or OWM id 200-699).
    // transitionAt<=0 means no transition in stored horizon.
    // <=2h: hourly. 2-6h: every 2h, capped so a fetch lands by
    // transition-2h (then hourly takes over). >6h/none: every 4h,
    // capped the same way when a transition is known.
    // Configured interval longer than the adaptive base still wins.
    static function adaptiveForecastInterval(now as Number,
            transitionAt as Number, configured as Number) as Number {
        var base = 14400;
        if (transitionAt > 0) {
            var until = transitionAt - now;
            if (until <= 7200) { base = 3600; }
            else if (until <= 21600) { base = 7200; }
            if (until > 7200) {
                var cap = until - 7200;
                if (cap < base) { base = cap; }
                if (base < 3600) { base = 3600; }
            }
        }
        return configured > base ? configured : base;
    }

    // Earliest future precipitation transition from stored results:
    // today rain_forecast kind 0/1, tomorrow precipitation start/end.
    // 0 when none known. Past transitions are stale, treated as due
    // soon by returning now (hourly) if any stored transition passed.
    static function nextTransitionAt(now as Number) as Number {
        var best = 0;
        var sawPast = false;
        var rf = Application.Storage.getValue("rain_forecast") as Array?;
        if (rf != null) {
            for (var i = 0; i + 2 < rf.size(); i += 3) {
                var kind = rf[i] as Number;
                var at = rf[i + 1] as Number;
                if (kind == 0 || kind == 1) {
                    if (at <= now) { sawPast = true; }
                    else if (best == 0 || at < best) { best = at; }
                }
            }
        }
        var tomorrow = Application.Storage.getValue("tomorrow_weather") as Array?;
        if (tomorrow != null && tomorrow.size() >= 7) {
            var starts = [tomorrow[4] as Number, tomorrow[6] as Number] as Array;
            for (var i = 0; i < starts.size(); i++) {
                var t = starts[i] as Number;
                if (t > now && (best == 0 || t < best)) { best = t; }
            }
        }
        if (best == 0 && sawPast) { return now; }
        return best;
    }

    // True when stored transitions cannot give Line2 a suffix for the
    // current wet/dry state: missing, undecided, all past, or only the
    // wrong kind (e.g. current heavy rain but stored rain-start).
    // Throttled by lastAttempt so a legit no-transition horizon does
    // not force a forecast on every current-weather cycle.
    static function transitionNeedsForecast(rain as Array?,
            currentWet as Number, now as Number,
            lastAttempt as Number) as Boolean {
        if (currentWet < 0) { return false; }
        if (lastAttempt > 0 && lastAttempt <= now
                && now - lastAttempt < 3600) { return false; }
        var wantKind = currentWet == 1 ? 1 : 0;
        if (rain != null) {
            for (var i = 0; i + 2 < rain.size(); i += 3) {
                if (rain[i] instanceof Number && rain[i + 1] instanceof Number
                        && (rain[i] as Number) == wantKind
                        && (rain[i + 1] as Number) > now
                        && (rain[i + 1] as Number) <= now + 48 * 3600) {
                    return false;
                }
            }
        }
        return true;
    }

    // Forecast plan: [due, fullHorizon].
    // Full horizon (through tomorrow sleep) refreshes the tomorrow
    // segment; it runs when forced, on first run, when no transition
    // is known or it is >6h away (the 4h cadence, so tomorrow tail
    // refreshes about 4x per 16h awake day), or when the stored
    // tomorrow segment is stale/wrong-day (tomorrowFresh false).
    // Near segment (today only) runs on the faster 1h/2h cadence
    // while the tomorrow segment is fresh, preserving stored
    // tomorrow_weather instead of refetching its tail hourly.
    static function forecastPlan(now as Number, lastForecast as Number,
            transitionAt as Number, configured as Number,
            tomorrowFresh as Boolean, force as Boolean) as Array {
        if (force || lastForecast <= 0) { return [true, true] as Array; }
        // Wake/day-rollover recovery: blank or wrong-day tomorrow must
        // not wait out adaptive cadence. Full fetch now; attempt
        // throttling lives in fetchPlan via last full attempt.
        if (!tomorrowFresh) { return [true, true] as Array; }
        var interval = adaptiveForecastInterval(now, transitionAt, configured);
        if (!forecastDue(now, lastForecast, interval)) {
            return [false, false] as Array;
        }
        var until = transitionAt > 0 ? transitionAt - now : 0;
        var full = !tomorrowFresh || transitionAt <= 0 || until > 21600;
        return [true, full] as Array;
    }


    static function tomorrowSegmentFresh(now as Number) as Boolean {
        if (!RainForecast.isSmartTomorrowEnabled()) { return true; }
        var storedAt = Application.Storage.getValue(
            "owm_tomorrow_last_update") as Number?;
        if (storedAt == null || (storedAt as Number) > now
                || now - (storedAt as Number) >= 14400) {
            return false;
        }
        var tomorrow = Application.Storage.getValue("tomorrow_weather") as Array?;
        if (tomorrow == null || tomorrow.size() < 6
                || !(tomorrow[0] instanceof Number)
                || !(tomorrow[4] instanceof Number)
                || !(tomorrow[5] instanceof Number)) { return false; }
        var tz = System.getClockTime().timeZoneOffset;
        var schedule = currentSchedule();
        var window = (schedule == null)
            ? RainForecast.tomorrowWindow(now, tz)
            : RainForecast.tomorrowWindowForSchedule(now, tz,
                schedule[0] as Number, schedule[1] as Number);
        return (tomorrow[0] as Number) == (window[0] as Number);
    }

    // Independent current/forecast due plan:
    // [currentDue, forecastDue, fullHorizon, nextDelaySec].
    // Current free endpoint at configured/effective interval,
    // independent of adaptive forecast cadence up to 4h. Forecast
    // only when adaptive plan due. nextDelay is time until whichever
    // piece is due next (0 if either due now).
    static function fetchPlan(now as Number, lastCurrent as Number,
            lastForecast as Number, transitionAt as Number,
            configured as Number, currentIntervalSec as Number,
            tomorrowFresh as Boolean, force as Boolean) as Array {
        var currentDue = force || lastCurrent <= 0 || now < lastCurrent
            || now - lastCurrent >= currentIntervalSec;
        var fPlan = forecastPlan(now, lastForecast, transitionAt,
            configured, tomorrowFresh, force);
        var forecastDue = fPlan[0] as Boolean;
        // Throttle repeated full-horizon recovery attempts (blank
        // tomorrow/undecided transition) to hourly. Near forecast
        // success does not clear this; full success updates attempt
        // and tomorrow freshness, so wake recovery still fires once.
        var throttleUntil = 0;
        if (forecastDue && (fPlan[1] as Boolean) && !force) {
            var attempt = Application.Storage.getValue(
                "owm_full_forecast_attempt") as Number?;
            if (attempt != null && (attempt as Number) <= now
                    && now - (attempt as Number) < 3600) {
                forecastDue = false;
                throttleUntil = (attempt as Number) + 3600;
            }
        }
        var currentDueAt = lastCurrent <= 0 ? now
            : lastCurrent + currentIntervalSec;
        var forecastIntervalSec = adaptiveForecastInterval(
            now, transitionAt, configured);
        var forecastDueAt = lastForecast <= 0 ? now
            : lastForecast + forecastIntervalSec;
        var nextDelay = 0;
        if (!currentDue && !forecastDue) {
            var nextAt = currentDueAt < forecastDueAt
                ? currentDueAt : forecastDueAt;
            if (throttleUntil > 0 && throttleUntil < nextAt) {
                nextAt = throttleUntil;
            }
            nextDelay = nextAt - now;
            if (nextDelay < 0) { nextDelay = 0; }
        }
        return [currentDue, forecastDue, fPlan[1] as Boolean,
            nextDelay] as Array;
    }

    // Near-segment hourly slots: through today sleep start, clamped
    // 12-16 so hourly graph/high-low inputs stay useful in the
    // evening without fetching the tomorrow tail.
    static function nearSlotCount(now as Number, tzOffsetSec as Number,
            sleepSec as Number, wakeSec as Number) as Number {
        if (sleepSec < 0 || wakeSec < 0 || sleepSec == wakeSec) { return 16; }
        var horizon = todaySleepStart(now, tzOffsetSec, sleepSec) - now;
        var slots = (horizon + 3599) / 3600;
        if (slots < 12) { slots = 12; }
        if (slots > 16) { slots = 16; }
        return slots;
    }

    // Resume epoch if now is in [sleepTime, wakeTime - 1h), else 0.
    // sleepSec/wakeSec are seconds from local midnight.
    static function sleepResumeTime(now as Number, tzOffsetSec as Number,
            sleepSec as Number, wakeSec as Number) as Number {
        if (sleepSec < 0 || wakeSec < 0 || sleepSec == wakeSec) { return 0; }
        var localNow = now + tzOffsetSec;
        var localMidnight = (localNow / 86400) * 86400;
        var resumeSec = wakeSec - 3600;
        if (resumeSec < 0) { resumeSec += 86400; }
        if (sleepSec > wakeSec) {
            // Overnight, e.g. 22:00 to 07:00, resume 06:00.
            if (localNow >= localMidnight + sleepSec) {
                if (wakeSec < 3600) {
                    return localNow < localMidnight + resumeSec
                        ? localMidnight + resumeSec - tzOffsetSec : 0;
                }
                return localMidnight + 86400 + resumeSec - tzOffsetSec;
            }
            if (wakeSec >= 3600 && localNow < localMidnight + resumeSec) {
                return localMidnight + resumeSec - tzOffsetSec;
            }
            if (wakeSec < 3600 && localNow < localMidnight + wakeSec) {
                return localMidnight + resumeSec - 86400 - tzOffsetSec > now
                    ? localMidnight + resumeSec - 86400 - tzOffsetSec : 0;
            }
            return 0;
        }
        if (localNow >= localMidnight + sleepSec
                && localNow < localMidnight + resumeSec) {
            return localMidnight + resumeSec - tzOffsetSec;
        }
        return 0;
    }


    // Upcoming sleep start epoch. If today's sleep start already passed,
    // returns tomorrow's.
    static function todaySleepStart(now as Number, tzOffsetSec as Number,
            sleepSec as Number) as Number {
        var localNow = now + tzOffsetSec;
        var localMidnight = (localNow / 86400) * 86400;
        var start = localMidnight + sleepSec - tzOffsetSec;
        if (start <= now) { start += 86400; }
        return start;
    }

    // Sleep start on the next local day relative to now. Before today's
    // sleep start that is today+24h; after it, the upcoming start already
    // falls tomorrow.
    static function tomorrowSleepStart(now as Number, tzOffsetSec as Number,
            sleepSec as Number) as Number {
        var localNow = now + tzOffsetSec;
        var localMidnight = (localNow / 86400) * 86400;
        return localMidnight + 86400 + sleepSec - tzOffsetSec;
    }

    // 3h slots needed from now through tomorrow sleep start.
    // Floor 8 (proven 24h payload), cap 16 to bound payload size.
    // Invalid schedule falls back to proven 8.
    (:testonly)
    static function forecastSlotCount(now as Number, tzOffsetSec as Number,
            sleepSec as Number, wakeSec as Number) as Number {
        if (sleepSec < 0 || wakeSec < 0 || sleepSec == wakeSec) { return 8; }
        var horizon = tomorrowSleepStart(now, tzOffsetSec, sleepSec) - now;
        if (horizon <= 0) { return 8; }
        var slots = (horizon + 10799) / 10800;
        if (slots < 8) { slots = 8; }
        if (slots > 16) { slots = 16; }
        return slots;
    }

    // Linear estimate from measured cnt=8 (4,120B) and cnt=24 (11,764B):
    // about 478B per slot plus about 298B envelope.
    (:testonly)
    static function estimatedForecastBytes(cnt as Number) as Number {
        return 298 + 478 * cnt;
    }

    // One fallback to proven cnt=8, never loop.
    static function shouldFallbackToEight(cnt as Number,
            alreadyRetried as Boolean) as Boolean {
        return cnt > 8 && !alreadyRetried;
    }

    // Next free-fallback cnt after a failure, 0 = give up.
    // -403 NETWORK_RESPONSE_OUT_OF_MEMORY / -402 response too large
    // (Garmin Communications error codes, not HTTP): halve the
    // payload 8 -> 4 -> 2 instead of repeating a size the background
    // process already failed to convert. Other failures keep the
    // single dynamic -> cnt=8 fallback.
    static function nextFreeFallbackCnt(cnt as Number,
            responseCode as Number, alreadyRetried as Boolean) as Number {
        if (responseCode == -403 || responseCode == -402) {
            return cnt > 2 ? cnt / 2 : 0;
        }
        return shouldFallbackToEight(cnt, alreadyRetried) ? 8 : 0;
    }


    // [delaySec, retryUsedNext]. First failure: one retry in 300s.
    // Retry failure: normal effective interval, state reset so next
    // regular cycle may again retry once. No repeated 5-min retries.
    static function failureDecision(retryUsed as Boolean,
            normalInterval as Number) as Array {
        if (!retryUsed) { return [300, true]; }
        return [normalInterval, false];
    }

    // [sleepSec, wakeSec] from Garmin profile, or null if unavailable.
    static function currentSchedule() as Array? {
        try {
            var profile = UserProfile.getProfile();
            if (profile == null || profile.sleepTime == null || profile.wakeTime == null) {
                return null;
            }
            return [(profile.sleepTime as Time.Duration).value(),
                (profile.wakeTime as Time.Duration).value()];
        } catch (e) {
            return null;
        }
    }

    static function currentSleepResumeTime(now as Number) as Number {
        try {
            var profile = UserProfile.getProfile();
            if (profile == null || profile.sleepTime == null || profile.wakeTime == null) {
                return 0;
            }
            return sleepResumeTime(now, System.getClockTime().timeZoneOffset,
                (profile.sleepTime as Time.Duration).value(),
                (profile.wakeTime as Time.Duration).value());
        } catch (e) {
            return 0;
        }
    }

    static function rainWithin24h(now as Number) as Boolean {
        var rf = Application.Storage.getValue("rain_forecast") as Array?;
        if (rf != null) {
            for (var i = 0; i + 2 < rf.size(); i += 3) {
                var kind = rf[i] as Number;
                var at = rf[i + 1] as Number;
                if (kind == 3) { return true; }
                if (kind == 0 && at > now && at <= now + 86400) { return true; }
            }
        }
        var tomorrow = Application.Storage.getValue("tomorrow_weather") as Array?;
        if (tomorrow != null && tomorrow.size() >= 5) {
            var rainStart = tomorrow[4] as Number;
            if (rainStart > now && rainStart <= now + 86400) { return true; }
        }
        return false;
    }

    // One Call code cap: 500/day UTC, half account cap 1000.
    // [allowed, dayToStore, countToStore]; increment before request.
    // Clock backwards keeps stored day/count, never resets early.
    static function oneCallDecision(storedDay as Number,
            storedCount as Number, now as Number) as Array {
        var day = now / 86400;
        if (storedDay < day) { return [true, day, 1]; }
        if (storedCount < 0 || storedCount >= 500) {
            return [false, storedDay, storedCount < 0 ? 500 : storedCount];
        }
        return [true, storedDay, storedCount + 1];
    }

    // Hourly slots from current hour through tomorrow window end,
    // cap 48. Window end is tomorrow sleep start, or 22:00 when no
    // usable schedule: the old schedule-null 24 slots ended tomorrow
    // morning, tomorrow coverage validation rejected it, and Line1
    // stayed E09 while the transition stored fine.
    static function hourlySlotCount(now as Number, tzOffsetSec as Number,
            sleepSec as Number, wakeSec as Number) as Number {
        var window = (sleepSec < 0 || wakeSec < 0 || sleepSec == wakeSec)
            ? RainForecast.tomorrowWindow(now, tzOffsetSec)
            : RainForecast.tomorrowWindowForSchedule(
                now, tzOffsetSec, sleepSec, wakeSec);
        var start = (now / 3600) * 3600;
        var slots = ((window[2] as Number) - start + 3599) / 3600;
        if (slots < 24) { slots = 24; }
        if (slots > 48) { slots = 48; }
        return slots;
    }

    // Measured Dec 29, 2026 One Call hourly payloads: cnt3 3287B,
    // cnt4 4231B, cnt5 5167B, cnt20 19190B. Proven device payload
    // 4120B works, 11764B fails, so pages are cnt4. Formula fits
    // measured points; weather fields can change actual bytes.
    static function oneCallPageCnt() as Number { return 4; }
    (:testonly)
    static function oneCallPageCount(slots as Number) as Number {
        if (slots <= 0) { return 0; }
        return (slots + 3) / 4;
    }
    (:testonly)
    static function estimatedOneCallBytes(cnt as Number) as Number {
        if (cnt == 3) { return 3287; }
        if (cnt == 4) { return 4231; }
        if (cnt == 5) { return 5167; }
        if (cnt == 20) { return 19190; }
        return 455 + 944 * cnt;
    }

    // Legacy hourly floor, test-only. Adaptive cadence: forecastPlan.
    (:testonly)
    static function forecastInterval(configured as Number,
            effective as Number) as Number {
        var interval = 3600;
        if (configured > interval) { interval = configured; }
        if (effective > interval) { interval = effective; }
        return interval;
    }

    // Due on first run (last<=0, incl. settings save clearing it),
    // at/after interval, or if clock moved backwards past last.
    static function forecastDue(now as Number, lastForecast as Number,
            interval as Number) as Boolean {
        if (lastForecast <= 0) { return true; }
        if (now < lastForecast) { return true; }
        return now - lastForecast >= interval;
    }

    static function configuredInterval() as Number {
        // Corrupted SET (wrong type / non-positive) must not crash
        // the background delegate: fall back to 15 minutes.
        var v = Application.Properties.getValue("owmRefreshInterval");
        return v instanceof Number && v > 0 ? v : 900;
    }

    static function currentInterval() as Number {
        var configured = configuredInterval();
        var stats = System.getSystemStats();
        var condition = -1;
        var cc = Application.Storage.getValue("current_conditions") as Dictionary?;
        if (cc != null && cc.get("condition") != null) {
            condition = cc.get("condition") as Number;
        }
        return effectiveInterval(configured, stats.battery, stats.charging,
            condition, rainWithin24h(Time.now().value()));
    }

    // Register next fetch, pushed out of sleep window to resume time.
    static function scheduleAt(next as Number) as Void {
        var resume = currentSleepResumeTime(Time.now().value());
        if (resume > next) { next = resume; }
        try {
            Background.registerForTemporalEvent(new Time.Moment(next));
        } catch (e) {}
    }
}
