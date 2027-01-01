# Garmin listing copy source of truth

Sync rule: before every beta upload, update this file, README changelog, Garmin Description, and Garmin What's New together. Paste the exact fenced text below into Garmin. Each field limit is 4000 characters. Run `python3 tools/check_listing_copy.py` before upload approval. Do not mark copy as live until Garmin metadata is verified after submission.

Current copy version: v1.0.23
Garmin beta: https://apps.garmin.com/apps/7336b24b-5fda-400e-aa13-5290cf3df580
Last verified Garmin metadata before this sync: Description was `Private beta build for personal testing on Forerunner 970.` and What's New was empty. Public page fetch returned 404 because this is a private beta.

## Description (3398 / 4000 characters)

```text
Segment34 MkIII Personal Beta

Private personal beta for Forerunner 970 only. Beta only, personal use. Not a public release and not supported for other devices or users.

Based on Segment34 Mk3 by ludw, customized for a plain black face, large HH:MM time, date and battery, feels-like temperature and sunset on top, and Body Battery, recovery, and heart rate below. Day colors are Persimmon, Cobalt Blue, and Icy Blue, with orange night colors from sunset to sunrise.

Smart weather lines
- Tomorrow line, up to 15 characters: tomorrow condition, or precipitation start/end when forecast.
- Today line, up to 17 characters: current abbreviated condition plus precipitation start/end when forecast.
- Precipitation includes rain, snow, hail, sleet, drizzle, freezing rain, and thunderstorm.
- A legitimate dry or wet forecast with no transition shows the condition only. Missing or failed data shows a compact error code instead of blank or UNKNOWN.

Weather providers
- Garmin: native Garmin weather.
- OpenWeatherMap: bring your own API key. One Call current and hourly forecast by default, conditional 15-minute refinement when a precipitation transition is within 2 hours, and free current/3-hour endpoints only on One Call failure, unavailable service, or the internal 500 One Call calls per UTC day code cap.
- MET Norway: no API key. Fetches are limited to at most hourly to respect provider use and watch memory.
- NWS: United States only, no API key. Uses 12-hour forecast periods, so precipitation transition timing has period precision, not hourly precision.
- Pirate Weather: bring your own API key.
- Open-Meteo remains listed in settings but is unavailable in this personal beta and shows E13. It was stubbed to preserve settings-save memory headroom.
- WeatherAPI.com was removed in v1.0.23. A saved WeatherAPI selection migrates to OpenWeatherMap.
- A blank OpenWeatherMap or Pirate Weather key keeps that provider selected and shows E01. The watch face does not silently switch providers.

Fetch and battery behavior
- Current weather refreshes at the configured or effective interval. Forecast refresh adapts to precipitation-transition distance.
- Clear/no-precipitation weather and battery at or below 10% use hourly current refresh.
- Fetches pause during the Garmin sleep schedule and resume 1 hour before wake.
- A failed fetch retries once after 5 minutes, then returns to the normal interval.
- Location uses the optional location override when set, otherwise Garmin last known location.

Personal-beta limits
- Graph rendering is blank.
- Some fields are blank to preserve memory and settings-save headroom, including CGM reading/age, VO2 trend arrows, recent-activity distance, training-status icon color, civil twilight/golden hour, wheelchair pushes, solar intensity, battery days, MGRS/accuracy location, daily counter, weight, and active calories.
- Calendar support is native Garmin calendar data only. A native next-event title is not available to this watch face.

Error codes include E01 no key, E02 no location, E03 bad key, E04 current fetch failed, E05 forecast failed, E06 parse/no condition, E07 no stored data, E08 stale stored data, E09 tomorrow missing or wrong day, and E13 Open-Meteo unavailable.

API keys are entered in Connect IQ settings. Do not share API keys. Provider terms, quotas, coverage, and forecast accuracy are controlled by each provider.
```

## What's New (1137 / 4000 characters)

```text
v1.0.23

- Fixed OVERCAST E05: a legitimate no-transition forecast now beats a stale stored forecast error. Example: TMRW CLEAR / OVERCAST, without the stale E05 suffix. Root errors such as no key, bad key, or tomorrow missing still show.
- Removed WeatherAPI.com as a provider, including its selector entry, API-key box, parser, and tests. A saved WeatherAPI selection migrates safely to OpenWeatherMap. Other provider selections are preserved, including Pirate Weather.
- Hardened alternate-provider fetching for watch background memory: Range chunks reduced from 8 KB to 4 KB, and Pirate Weather requests exclude daily and flags data.

Providers added in v1.0.22 and retained in v1.0.23:
- MET Norway, no API key, hourly fetch floor.
- NWS, United States only, no API key, 12-hour forecast periods.
- Pirate Weather, bring your own API key.
- Blank OpenWeatherMap or Pirate Weather key shows E01 and does not silently switch providers.

Personal-beta memory limits remain: graphs are blank, Open-Meteo is listed but unavailable with E13, and selected low-priority fields are blank to preserve settings-save headroom on Forerunner 970.
```
