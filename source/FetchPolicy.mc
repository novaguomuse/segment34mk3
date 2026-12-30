import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.UserProfile;

(:background)
class FetchPolicy {
    // Pure interval decision. Hourly floor only stretches, never shortens
    // a configured interval longer than an hour.
    static function effectiveInterval(configured as Number, battery as Float,
            charging as Boolean, condition as Number, rainWithin24h as Boolean) as Number {
        var hourly = 3600;
        if (configured > hourly) { hourly = configured; }
        if (!charging && battery <= 20.0f) { return hourly; }
        // Garmin condition 0 is clear. Anything else respects settings.
        if (condition == 0 && !rainWithin24h) { return hourly; }
        return configured;
    }

    // Resume epoch if now is in [sleepTime, wakeTime - 1h), else 0.
    // sleepSec/wakeSec are seconds from local midnight.
    static function sleepResumeTime(now as Number, tzOffsetSec as Number,
            sleepSec as Number, wakeSec as Number) as Number {
        if (sleepSec < 0 || wakeSec < 0 || sleepSec == wakeSec) { return 0; }
        var localNow = now + tzOffsetSec;
        var localMidnight = (localNow / 86400) * 86400;
        var resumeSec = wakeSec - 3600;
        if (sleepSec > wakeSec) {
            // Overnight, e.g. 22:00 to 07:00, resume 06:00.
            if (localNow >= localMidnight + sleepSec) {
                return localMidnight + 86400 + resumeSec - tzOffsetSec;
            }
            if (localNow < localMidnight + resumeSec) {
                return localMidnight + resumeSec - tzOffsetSec;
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
    static function estimatedForecastBytes(cnt as Number) as Number {
        return 298 + 478 * cnt;
    }

    // One fallback to proven cnt=8, never loop.
    static function shouldFallbackToEight(cnt as Number,
            alreadyRetried as Boolean) as Boolean {
        return cnt > 8 && !alreadyRetried;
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
        if (rf != null && rf.size() >= 2) {
            var kind = rf[0] as Number;
            var at = rf[1] as Number;
            if (kind == 3) { return true; }
            if (kind == 0 && at > now && at <= now + 86400) { return true; }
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

    // Hourly slots now through tomorrow sleep, cap 40.
    static function hourlySlotCount(now as Number, tzOffsetSec as Number,
            sleepSec as Number, wakeSec as Number) as Number {
        if (sleepSec < 0 || wakeSec < 0 || sleepSec == wakeSec) { return 24; }
        var horizon = tomorrowSleepStart(now, tzOffsetSec, sleepSec) - now;
        if (horizon <= 0) { return 24; }
        var slots = (horizon + 3599) / 3600;
        if (slots > 40) { slots = 40; }
        return slots;
    }

    // Measured Dec 29, 2026 One Call hourly payloads: cnt3 3287B,
    // cnt4 4231B, cnt5 5167B, cnt20 19190B. Proven device payload
    // 4120B works, 11764B fails, so pages are cnt4. Formula fits
    // measured points; weather fields can change actual bytes.
    static function oneCallPageCnt() as Number { return 4; }
    static function oneCallPageCount(slots as Number) as Number {
        if (slots <= 0) { return 0; }
        return (slots + 3) / 4;
    }
    static function estimatedOneCallBytes(cnt as Number) as Number {
        if (cnt == 3) { return 3287; }
        if (cnt == 4) { return 4231; }
        if (cnt == 5) { return 5167; }
        if (cnt == 20) { return 19190; }
        return 455 + 944 * cnt;
    }

    // Forecast 3h slots only hourly: max(configured, 3600), unless
    // effective interval (clear / low battery) is longer.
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
        return Application.Properties.getValue("owmRefreshInterval") as Number;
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
