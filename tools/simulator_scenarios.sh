#!/bin/bash
# Seeded Line1/Line2 simulator scenarios (gate-only copy, never uploaded).
# Rotates 13 storage scenarios every 7s, prints rendered Line1/Line2/top,
# screenshots each. Usage: tools/simulator_scenarios.sh [outdir]
set -u
cd "$(dirname "$0")/.."
OUT="${1:-/tmp/seg34-scenarios}"
SDK="${SDK:-$HOME/.Garmin/ConnectIQ/Sdks/connectiq-sdk-lin-9.3.1}"
JAVA="${JAVA_HOME_BIN:-$HOME/workspace/ciq-local/jre/bin}/java"
KEY="${DEV_KEY:-$HOME/workspace/connectiq-toolchain/private/developer_key.der}"
SIM_LIBS="${SIM_LIBS:-$HOME/workspace/ciq-local/simlibs/root/usr/lib/x86_64-linux-gnu}"
[ -d "$SIM_LIBS" ] && export LD_LIBRARY_PATH="$SIM_LIBS:${LD_LIBRARY_PATH:-}"
export PATH="$(dirname "$JAVA"):$PATH"
export TZ=America/Los_Angeles
fail() { echo "SCENARIOS FAIL: $1"; exit 1; }
case "$OUT" in /|"$HOME"|"$HOME/workspace") fail "unsafe outdir";; esac
rm -rf "$OUT"; mkdir -p "$OUT"
cp -r . "$OUT/src" || fail copy
rm -rf "$OUT/src/.git"
cd "$OUT/src"
sed -n '71,106p' .github/workflows/build-fr970.yml | sed 's/^ *//' > /tmp/scen-seds.sh
bash /tmp/scen-seds.sh || fail seds
python3 - <<'PY' || fail inject
s = open('source/Segment34View.mc').read()
s = s.replace('hidden var cachedValues as Dictionary = {};',
  'hidden var cachedValues as Dictionary = {};\n'
  '    hidden var _gateStart as Number = 0;\n'
  '    hidden var _gateIdx as Number = -1;\n'
  '    hidden var _gatePrinted as Boolean = false;')
seed = '''
    // Gate-only seeded scenarios (injected into a copy, never shipped).
    hidden function gateSeed(idx as Number, now as Number) as Void {
        var tz = System.getClockTime().timeZoneOffset;
        var dayStart = RainForecast.tomorrowWindow(now, tz)[0] as Number;
        var cc = {"timestamp" => now, "observationTime" => now,
            "temperature" => 13, "feelsLikeTemperature" => 12.8f,
            "highTemperature" => 15, "lowTemperature" => 8,
            "relativeHumidity" => 80, "windSpeed" => 2.0f,
            "windBearing" => 180, "uvIndex" => 1.0f,
            "precipitationChance" => 80,
            "observationLocationPosition" => [37.66f, -122.42f]} as Dictionary;
        Application.Storage.deleteValue("wx_error");
        Application.Storage.deleteValue("wx_error_code");
        Application.Storage.deleteValue("wx_fcst_diag");
        Application.Storage.deleteValue("hourly_forecast");
        if (idx == 0) { // tomorrow rain range + heavy rain dry 8h
            cc["condition"] = 15; cc["owmConditionId"] = 502; cc["wet"] = 1;
            Application.Storage.setValue("rain_forecast", [1, now + 8 * 3600, 0]);
            Application.Storage.setValue("tomorrow_weather",
                [dayStart, 15, 8, 80, dayStart + 5 * 3600, 3, dayStart + 9 * 3600]);
        } else if (idx == 1) { // clear, rain in 2h, tomorrow clear
            cc["condition"] = 0; cc["owmConditionId"] = 800; cc["wet"] = 0;
            Application.Storage.setValue("rain_forecast", [0, now + 2 * 3600, 80]);
            Application.Storage.setValue("tomorrow_weather",
                [dayStart, 16, 9, 0, 0, 0]);
        } else if (idx == 2) { // mist, past dry triple, rain in 13h, tmrw rain 7am
            cc["condition"] = 29; cc["owmConditionId"] = 701; cc["wet"] = 0;
            Application.Storage.setValue("rain_forecast",
                [1, now - 3600, 0, 0, now + 13 * 3600, 80]);
            Application.Storage.setValue("tomorrow_weather",
                [dayStart, 15, 8, 80, dayStart + 7 * 3600, 3]);
        } else if (idx == 3) { // error override: cached line beats wx_error
            cc["condition"] = 15; cc["owmConditionId"] = 502; cc["wet"] = 1;
            Application.Storage.setValue("wx_error", "ERR");
            Application.Storage.setValue("rain_forecast", [1, now + 8 * 3600, 0]);
            Application.Storage.setValue("tomorrow_weather",
                [dayStart, 15, 8, 80, dayStart + 5 * 3600, 3, dayStart + 9 * 3600]);
        } else if (idx == 4) { // wrong-day tomorrow (historical blank Line1 guard)
            cc["condition"] = 15; cc["owmConditionId"] = 502; cc["wet"] = 1;
            Application.Storage.setValue("rain_forecast", [1, now + 8 * 3600, 0]);
            Application.Storage.setValue("tomorrow_weather",
                [dayStart - 86400, 15, 8, 80, dayStart - 86400 + 5 * 3600, 3]);
        } else if (idx == 5) { // past rain-start, dry in 34h
            cc["condition"] = 14; cc["owmConditionId"] = 501; cc["wet"] = 1;
            Application.Storage.setValue("rain_forecast",
                [0, now - 3600, 80, 1, now + 34 * 3600, 0]);
            Application.Storage.setValue("tomorrow_weather",
                [dayStart, 15, 8, 80, 0, 20]);
        } else if (idx == 6) { // all clear, no transition
            cc["condition"] = 0; cc["owmConditionId"] = 800; cc["wet"] = 0;
            Application.Storage.setValue("rain_forecast",
                [2, now + 40 * 3600, 0]);
            Application.Storage.setValue("tomorrow_weather",
                [dayStart, 17, 10, 0, 0, 0]);
        } else if (idx == 8) { // blank OWM key, no stored weather: E01 both lines
            Application.Properties.setValue("weatherProvider", 1);
            Application.Properties.setValue("owmApiKeyV3", "");
            Application.Storage.deleteValue("current_conditions");
            Application.Storage.deleteValue("tomorrow_weather");
            Application.Storage.deleteValue("rain_forecast");
            Application.Storage.setValue("wx_error_code", 1);
            Application.Storage.setValue("wx_error", "ERR E01 NOKEY");
            weatherStorage.invalidate();
            lastUpdate = null;
            lastSlowUpdate = null;
            return;
        } else if (idx == 9) { // valid today, tomorrow missing: E09 Line1
            cc["condition"] = 2; cc["owmConditionId"] = 803; cc["wet"] = 0;
            Application.Storage.setValue("rain_forecast", [0, now + 13 * 3600, 80]);
            Application.Storage.deleteValue("tomorrow_weather");
        } else if (idx == 10) { // Dec31 fixed: moderate rain dry 4h, tmrw rain 11am
            cc["condition"] = 3; cc["owmConditionId"] = 501; cc["wet"] = 1;
            Application.Storage.setValue("rain_forecast", [1, now + 4 * 3600, 0]);
            Application.Storage.setValue("tomorrow_weather",
                [dayStart, 15, 8, 80, dayStart + 11 * 3600, 3]);
        } else if (idx == 11) { // Dec31 missing transition: MOD RAIN E09
            cc["condition"] = 3; cc["owmConditionId"] = 501; cc["wet"] = 1;
            Application.Storage.deleteValue("rain_forecast");
            Application.Storage.deleteValue("tomorrow_weather");
            Application.Storage.setValue("wx_error_code", 9);
            Application.Storage.setValue("wx_error", "ERR E09 TMRW");
        } else if (idx == 12) { // Dec31 11:48 fallback: E09 detail, LT dry 4h
            cc["condition"] = 14; cc["owmConditionId"] = 500; cc["wet"] = 1;
            Application.Storage.setValue("rain_forecast", [1, now + 4 * 3600, 0]);
            Application.Storage.deleteValue("tomorrow_weather");
            Application.Storage.setValue("wx_fcst_diag", -403);
        } else { // snow dry 5h, tomorrow overcast
            cc["condition"] = 16; cc["owmConditionId"] = 600; cc["wet"] = 1;
            Application.Storage.setValue("rain_forecast", [1, now + 5 * 3600, 0]);
            Application.Storage.setValue("tomorrow_weather",
                [dayStart, 6, 0, 20, 0, 20]);
        }
        Application.Storage.setValue("current_conditions", cc);
        weatherStorage.invalidate();
        lastUpdate = null;
        lastSlowUpdate = null;
    }

'''
needle = '    // === UPDATE ENTRY POINTS ==='
assert s.count(needle) == 1
s = s.replace(needle, seed + needle)
hook = '        var unix_timestamp = nowMoment.value();\n'
assert s.count(hook) == 1
s = s.replace(hook, hook + '''        if (_gateStart == 0) { _gateStart = unix_timestamp; }
        var _gateNow = ((unix_timestamp - _gateStart) / 7) % 13;
        if (_gateNow != _gateIdx) {
            _gateIdx = _gateNow;
            _gatePrinted = false;
            gateSeed(_gateIdx, unix_timestamp);
        }
''')
draw = '        if(isSleeping and canBurnIn) {\n            drawAOD(dc, now, cachedValues);'
assert s.count(draw) == 1
s = s.replace(draw, '''        if (!_gatePrinted && unix_timestamp - _gateStart >= _gateIdx * 7 + 3) {
            _gatePrinted = true;
            System.println("SCENARIO " + _gateIdx
                + " L1=[" + cachedValues[:dataAboveLine1] + "]"
                + " L2=[" + cachedValues[:dataAboveLine2] + "]"
                + " TOP=[" + cachedValues[:dataTopLeft] + " " + cachedValues[:dataTopRight] + "]");
        }
''' + draw)
open('source/Segment34View.mc', 'w').write(s)
print('injected')
PY
mkdir -p out
"$JAVA" -Duser.home="$HOME" -Xms1g -Xmx8g -Dfile.encoding=UTF-8 \
  -jar "$SDK/bin/monkeybrains.jar" -o out/scen.prg -f monkey.jungle \
  -y "$KEY" -d fr970 -w -r >../build.log 2>&1 \
  || { tail -20 ../build.log; fail build; }
echo "scenario prg $(stat -c%s out/scen.prg)"
timeout 145 xvfb-run -a -s "-screen 0 1280x1024x24" bash -c \
  "'$SDK/bin/simulator' & sleep 8; timeout 125 '$SDK/bin/monkeydo' '$OUT/src/out/scen.prg' fr970 & \
   sleep 16; for i in 0 1 2 3 4 5 6 7 8 9 10 11 12; do ffmpeg -y -loglevel error -f x11grab -video_size 1280x1024 -i \"\$DISPLAY\" -frames:v 1 \"$OUT/scenario-\$i.png\"; sleep 7; done; wait; echo done" \
  > "$OUT/scenarios.log" 2>&1
grep -E '^SCENARIO' "$OUT/scenarios.log" || fail "no scenario log"
grep -qiE 'Out Of Memory|app crash' "$OUT/scenarios.log" && fail "crash/OOM"
python3 - "$OUT/scenarios.log" <<'PY' || fail "expected text mismatch"
import re, sys
log = open(sys.argv[1], errors='replace').read()
got = {int(i): (l1, l2) for i, l1, l2 in
       re.findall(r'SCENARIO (\d+) L1=\[(.*?)\] L2=\[(.*?)\]', log)}
expected = {
 0: ('TMRW RAIN 5-9AM', 'HVY RAIN DRY 8H'),
 1: ('TMRW CLEAR', 'CLEAR RAIN 120M'),
 2: ('TMRW RAIN 7AM', 'MIST RAIN 13H'),
 3: ('TMRW RAIN 5-9AM', 'HVY RAIN DRY 8H'),
 4: ('ERR E09 TMRW', 'HVY RAIN DRY 8H'),
 5: ('TMRW OVERCAST', 'MOD RAIN DRY 34H'),
 6: ('TMRW CLEAR', 'CLEAR'),
 7: ('TMRW OVERCAST', 'LT SNOW DRY 5H'),
 8: ('ERR E01 NOKEY', 'ERR E01 NOKEY'),
 9: ('ERR E09 TMRW', 'BRKN CLD RAIN 13H'),
 10: ('TMRW RAIN 11AM', 'MOD RAIN DRY 4H'),
 11: ('ERR E09 TMRW', 'MOD RAIN E09'),
 12: ('E09 FCST -403', 'LT RAIN DRY 4H'),
}
for i, exp in expected.items():
    assert got.get(i) == exp, (i, got.get(i), exp)
    print(f'scenario {i} ok: L1={exp[0]!r} L2={exp[1]!r}')
PY
ls -la "$OUT"/scenario-*.png
echo "SCENARIOS PASS"
