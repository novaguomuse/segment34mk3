# Segment34 MkIII Personal Beta

Personal beta fork of [Segment34 Mk3](https://github.com/ludw/segment34mk3) for Forerunner 970.

Beta only, personal use. Not a public release, not supported for other devices or users.

Private beta: https://apps.garmin.com/apps/7336b24b-5fda-400e-aa13-5290cf3df580

Upstream store listing: https://apps.garmin.com/apps/7f69a012-cfba-4519-879c-92fc556e0644

Garmin listing copy source of truth: `docs/LISTING.md`. Description and What's New each max 4000 characters; run `python3 tools/check_listing_copy.py` and sync Garmin metadata with every upload.

## Customizations

- Smart weather tomorrow line, 15 characters: precipitation start/end, otherwise condition.
- Smart weather today line, 17 characters: current condition plus precipitation start/end.
- Precipitation includes rain, snow, hail, sleet, drizzle, and thunderstorm.
- Providers: Garmin, OpenWeatherMap (own key), MET Norway (no key, hourly fetch floor), NWS (US only, no key, 12-hour periods), Pirate Weather (own key). Open-Meteo is listed but unavailable/stubbed E13. WeatherAPI.com removed in v1.0.23; stale selection migrates to OpenWeatherMap.
- Everything One Call by default: current endpoint at configured interval, hourly forecast through tomorrow sleep start, conditional 15-minute refinement. Free current/3-hour endpoints only on One Call failure, unavailable, or 500/day code cap.
- Conditional One Call 15-minute refinement when a precipitation transition is within 2 hours. Fetches only the transition hour, 4 records, 1 call.
- One Call pages use `cnt=4` from measured payloads: cnt3 3,287B, cnt4 4,231B, cnt5 5,167B, cnt20 19,190B.
- Code cap: 500 One Call calls per UTC day, counting every page. Fallback to free 3-hour forecast at cap or on One Call failure.
- Adaptive fetch: no fetch during Garmin sleep schedule, resume 1 hour before wake; clear/no precipitation hourly; low battery at or below 10% hourly; forecast interval adapts to transition distance; current weather at configured/effective interval independent of forecast.
- Failure retry once after 5 minutes, then normal interval.
- Display optimizations: Body Battery, recovery, and stress every 1 minute; date, sunrise, and sunset every 1 hour; hidden fields/icons/graphs skipped; heart rate every 5 seconds.
- Personal defaults: plain black background, Persimmon/Cobalt/Icy day colors, orange night colors sunset to sunrise, large HH:MM, date and battery, feels-like and sunset on top, Body Battery/recovery/heart rate below, Body Battery and stress bars.

## Build

GitHub Actions workflow: `.github/workflows/build-fr970.yml`

Builds Forerunner 970 release PRG, unit-test PRG, and private beta IQ with Connect IQ SDK 9.3.1. Dispatch on branch `personal/fr970-owm-fixed`.

## Changelog

### v1.0.23
- Fix Jan 1 2027 1:25pm TMRW CLEAR / OVERCAST E05: legit no-transition forecast coverage now beats stale forecast E05/E06 on Line2; other root errors still show. Alt-provider Range chunks halved to 4KB to protect background response-conversion memory; Pirate request excludes daily/flags.
- Garmin listing copy synced in `docs/LISTING.md`: Description 3398/4000 characters, What's New 1137/4000 characters, checker `tools/check_listing_copy.py`. Metadata paste/verification pending approval.
- WeatherAPI.com provider removed entirely (selector, key box, parser, tests, docs). Other provider IDs unchanged (Pirate stays 6); a stale WeatherAPI selection (5) migrates safely to OpenWeatherMap, no trap, error clears on fetch/save.

### v1.0.22
- New providers: MET Norway (no key), NWS (US only, no key), WeatherAPI.com (own API key text box), Pirate Weather (own API key text box), alongside Garmin and OpenWeatherMap. Key boxes work like the OWM key box. Blank WeatherAPI/Pirate key keeps that provider selected and shows E01; no silent switch to another provider.
- Compact text parsers and hourly fetch floor for the new providers to protect background memory, battery, and provider quotas. NWS uses 12-hour forecast periods, so its precipitation transition time is period precision, not hourly. Real WeatherAPI (42,645B, days=2) and Pirate (58,545B, 48 hourly) payloads verified Jan 1 2027 via saved-key connectors; chunked parse covers 46h in 6 and 5 chunks. On-watch fetch, Range and TEXT_PLAIN content-type acceptance still need device proof after upload approval.
- Memory trim to keep settings-save headroom: CGM reading/age, VO2 trend arrows, recent-activity distance cache, training-status icon color, civil twilight/golden hour fields, wheelchair pushes, solar intensity, battery days, MGRS/accuracy location, and daily counter, weight, and active-calorie fields are blank in this personal beta.

### v1.0.21
- Fix Line1 E09 with Line2 transition stored (Dec 31 11:48 LT RAIN DRY 4H): that shape is free fallback cnt=8 partial tomorrow coverage after One Call pagination fails. Retained One Call hourly entries after the first 8 are compact arrays instead of full dictionaries to protect background response-conversion memory; full horizon aligns to tomorrow window end even without a usable sleep schedule; preserved forecast failure detail shows as E09 FCST -403 instead of bare E09.

### v1.0.20
- Forecast -403 hardening: E05 FCST -403 is Garmin NETWORK_RESPONSE_OUT_OF_MEMORY converting the forecast response in the background, not HTTP 403. Free fallback capped at proven cnt=8, retained One Call entries freed before fallback, and -403/-402 retries halve payload 8 -> 4 -> 2 before surfacing E05.

### v1.0.19
- Fix One Call hourly pagination: live next URLs use http://, parser required https:// and aborted after page 1, leaving Line1 E09 and Line2 without dry suffix. Accept both schemes for hourly and 15-minute segments.
- Free fallback numeric casts accept integer or float JSON numbers; current success no longer masks forecast E05/E06.
- Date spacing: strict alphaNumeric default ond displays THU DEC 31.
- Line2 abbreviated condition always, never long name; missing transition second part is compact error code (MOD RAIN E09 stored root, MOD RAIN E05 forecast missing). Legit no-transition forecast stays condition only.

### v1.0.18
- Memory trim for settings-save headroom: graph rendering, Open-Meteo provider, and manual next-event title settings removed from personal beta. Gate floor raised to 12288 bytes headroom, aim 15360; settings-change peak probe and structural golden schema tests added.

### v1.0.17
- Strict alphaNumeric settings defaults: every string default is [A-Za-z0-9] only (custom colors concatenated 78 chars, formats/date/tz without space or comma), fresh V3 property IDs for all 11 string settings. v1.0.16 device whole-form save failure (provider reverts, key blank after reinstall) replicated in gate strict-editor model.
- Theme parser accepts concatenated, spaced, and #-prefixed color strings.

### v1.0.16
- Settings-save error simulation in the mandatory gate: editor/sync/SET model against the compiled schema (whole-form poison, blank readback, sync failure, partial sync, corrupted SET types, invalid values, save/reopen), plus settings-change matrix and save-failure outcome unit tests. Simulator property writes bypass the phone editor, so this layer was previously untested.
- Blank OWM key surfaces E01 immediately on settings save; corrupted refresh-interval type/value falls back to 15 minutes instead of crashing the background delegate.

### v1.0.15
- Compact weather error codes on Line1/Line2 instead of blank/UNKNOWN: E01 no key, E02 no location, E03 bad key, E04 current, E05 forecast, E06 parse, E07 no data, E08 stale, E09 tomorrow, E10 Garmin, E13 Open-Meteo, E15 bad location override. Top small fields show short code (E01) when missing; feels-like and sunset both read stored weather, so both blank when no stored weather. HTTP detail shown compactly; last error code/display stored.
- Fresh property IDs for OWM key, location override, and custom colors bypass existing saved settings entries that may still hold rejected characters; re-enter key/location after install.
- Gate: blank-key before/after valid-current simulator proof, all-code display/log test, error scenarios 8-9.

### v1.0.14
- String settings save fix: explicit maxLength on all 11 alphaNumeric settings, baked custom-color defaults without `#` (parser accepts both forms), location override accepts space separator. One invalid alphaNumeric field can reject whole-form save, reverting OWM key/location.
- Gate: compiled string defaults validated save-safe (maxLength covers default, no editor-rejected characters).

### v1.0.13
- Provider switch clears cached weather from previous provider, preventing stale UNKNOWN/blank lines after switching to Garmin or back.
- Gate: all 85 properties roundtrip, provider x Line1/Line2 field combinations, compiled settings schema counts/options.

### v1.0.12
- Fix v1.0.11 Out Of Memory crash on update: compact condition-name mapping (no 54-entry arrays), bitmask wet-condition check, test helpers excluded from release via testonly annotation.
- Mandatory simulator gate `tools/simulator_gate.sh`: fr970 build, all unit tests, 25s simulator startup no crash/OOM, peak memory headroom at least 12288 bytes, before any upload.
- Memory trim, no feature loss: lazy graph renderers, AMOLED palettes in string resource, font dedupe, lazy AOD font/pattern, packed condition tables.
- Seeded Line1/Line2 simulator scenarios `tools/simulator_scenarios.sh` and v1.0.0-v1.0.12 regression matrix `tools/REGRESSION_MATRIX.md`.

### v1.0.11
- Comprehensive Line1/Line2 blank QA: earliest valid transition within 48h, unified wet state (wet flag/amount/condition), error no longer overrides cached line, 15-min refinement cannot store past transition, up to 8 transitions, tomorrow freshness/coverage validation, condition indices 24-53 named, wake-before-01:00 sleep resume, recovery throttle expiry, dead-end rescheduling, settings-save/onShow/background crash guards with safe property types.

### v1.0.10
- Wake/day-rollover recovery: blank or wrong-day tomorrow line forces full-horizon forecast instead of waiting adaptive cadence; face switch rechecks fetch plan; transition display horizon extended to 48 hours, example `HVY RAIN DRY 34H`; mismatch recovery fetches full horizon.
- Low-battery hourly current threshold changed from 20% to 10%.

### v1.0.9
- Fix Line2 suffix disappearing after precipitation starts: store up to 4 transitions, resolve from current wet/dry state, display first future transition matching current condition, example `HVY RAIN DRY 8H`. Current/forecast state mismatch forces a throttled forecast refresh.

### v1.0.8
- Fix smart weather today suffix after evening: precipitation transition scans full horizon beyond tonight sleep, near fetches preserve stored tomorrow transition, example `MIST RAIN 13H`.
- Line2 condition always from current endpoint when available, never stale hourly slot; current via One Call current endpoint at configured interval (15 minutes non-clear, counts 500/day cap) independent of adaptive forecast; free endpoints only failure/cap.

### v1.0.7
- Weather optimizations: adaptive forecast interval, tomorrow segment every 4 hours, current weather hourly, visual-only settings save does not force forecast.
- Display optimizations: Body Battery/recovery/stress every 1 minute, date/sunrise/sunset every 1 hour, skip hidden work.

### v1.0.6
- One Call hourly forecast, `cnt=4` pages, 500/day code cap, free 3-hour fallback.
- Conditional 15-minute transition-hour refinement within 2 hours, minute display.
- Adaptive fetch: sleep suppression, clear/no precipitation hourly, low battery hourly, forecast hourly, retry once.

### v1.0.5
- Top feels-like/sunset pair larger, labels hidden.
- Smart weather tomorrow replaces smart context, rain range when it fits.

### v1.0.4
- Reupload of v1.0.3 build after Garmin registration delay.
- Confirmed calendar complication title is generic `Next Event`.

### v1.0.3
- Calendar longLabel test for next event title.

### v1.0.2
- Smart weather today/tomorrow lines, dynamic condition mapping, 15/17 character caps.
- Tomorrow forecast fetch and top label changes.

### v1.0.1
- Forecast payload fix: `cnt=8` 3-hour forecast.
- Immediate fetch after settings save at earliest allowed time.

### v1.0.0
- Initial private beta for Forerunner 970 with personal defaults.

## Credit

Based on Segment34 Mk3 by ludw: https://github.com/ludw/segment34mk3
