#!/bin/bash
# Mandatory pre-upload gate. No candidate is ready until this passes.
# Usage: tools/simulator_gate.sh [outdir]
# Env: SDK (default ~/.Garmin/ConnectIQ/Sdks/connectiq-sdk-lin-9.3.1),
#      JAVA_HOME_BIN, DEV_KEY, SIM_LIBS (extra LD_LIBRARY_PATH for simulator),
#      GATE_MIN_HEADROOM (bytes, default 12288, aim 15360)
set -u
cd "$(dirname "$0")/.."
OUT="${1:-/tmp/seg34-gate}"
SDK="${SDK:-$HOME/.Garmin/ConnectIQ/Sdks/connectiq-sdk-lin-9.3.1}"
JAVA="${JAVA_HOME_BIN:-$HOME/workspace/ciq-local/jre/bin}/java"
KEY="${DEV_KEY:-$HOME/workspace/connectiq-toolchain/private/developer_key.der}"
MIN_HEADROOM="${GATE_MIN_HEADROOM:-12288}"
SIM_LIBS="${SIM_LIBS:-$HOME/workspace/ciq-local/simlibs/root/usr/lib/x86_64-linux-gnu}"
[ -d "$SIM_LIBS" ] && export LD_LIBRARY_PATH="$SIM_LIBS:${LD_LIBRARY_PATH:-}"
export PATH="$(dirname "$JAVA"):$PATH"
export TZ=America/Los_Angeles
fail() { echo "GATE FAIL: $1"; exit 1; }
case "$OUT" in /|"$HOME"|"$HOME/workspace") fail "unsafe outdir $OUT";; esac
[ -f "$SDK/bin/monkeybrains.jar" ] || fail "SDK missing"
[ -x "$SDK/bin/simulator" ] || fail "simulator missing"
[ -f "$KEY" ] || fail "signing key missing"
command -v xvfb-run >/dev/null || fail "xvfb-run missing"
command -v import >/dev/null || command -v ffmpeg >/dev/null \
  || fail "import or ffmpeg missing (screenshot evidence)"
missing_libs=$(ldd "$SDK/bin/simulator" 2>/dev/null | grep 'not found' || true)
[ -z "$missing_libs" ] || fail "simulator libraries missing: $missing_libs"

# Build in a copy with workflow defaults/beta ID, exactly like CI.
rm -rf "$OUT"; mkdir -p "$OUT"
cp -r . "$OUT/src" 2>/dev/null || fail "copy"
rm -rf "$OUT/src/.git"
cd "$OUT/src"
sed -n '71,106p' .github/workflows/build-fr970.yml | sed 's/^ *//' > /tmp/gate-seds.sh
bash /tmp/gate-seds.sh || fail "defaults seds"
mkdir -p out
J() { "$JAVA" -Duser.home="$HOME" -Xms1g -Xmx8g -Dfile.encoding=UTF-8 \
  -jar "$SDK/bin/monkeybrains.jar" "$@"; }
J -o out/fixed.prg -f monkey.jungle -y "$KEY" -d fr970 -w -r >../build.log 2>&1 \
  || { tail -20 ../build.log; fail "release build"; }
sed -i 's/testonly;//g' monkey.jungle
J -o out/test.prg -f monkey.jungle -y "$KEY" -d fr970 -w --unit-test >>../build.log 2>&1 \
  || { tail -20 ../build.log; fail "test build"; }
sed -i 's/\.excludeAnnotations = /.excludeAnnotations = testonly;/' monkey.jungle
sed -i 's/455e8e12-100c-47b5-821d-2d3061bfa853/9ac5d852-e4a4-4d52-b709-a5db34e62711/' manifest.xml
python3 -c "import re; s=open('manifest.xml').read(); s=re.sub(r'\s*<iq:product id=\"(?!fr970\")[^\"]+\"/>', '', s); open('manifest.xml','w').write(s)"
grep -E '^project\.|^fr970\.' monkey.jungle > monkey-fr970.jungle
J -o out/beta.iq -f monkey-fr970.jungle -y "$KEY" -e -w -r >>../build.log 2>&1 \
  || { tail -20 ../build.log; fail "beta iq export"; }
python3 - <<'PYEOF' || fail "owmApiKeyV3 settings schema"
import json
d=json.load(open('out/fixed-settings.json'))
m=[x for x in d['settings'] if x.get('key')=='owmApiKeyV3']
assert len(m)==1, m
x=m[0]
assert x['valueType']=='string' and x['configType']=='alphaNumeric', x
assert x['defaultValue']=='' and x['configRequired']==False, x
print('owmApiKeyV3 schema ok: string alphaNumeric default blank')
import collections
assert len(d['settings']) == 85, len(d['settings'])
assert len({x['key'] for x in d['settings']}) == 85
counts = collections.Counter((x['valueType'], x['configType']) for x in d['settings'])
assert counts == {('number','list'):62, ('string','alphaNumeric'):11,
                  ('boolean','boolean'):11, ('number','numeric'):1}, counts
by = {x['key']: x for x in d['settings']}
assert [o['value'] for o in by['weatherProvider']['configOptions']] == [0,1,2,3,4,5,6]
for line in ('weatherLine1Shows','weatherLine2Shows'):
    vals = [o['value'] for o in by[line]['configOptions']]
    assert all(v in vals for v in (60,61,77,79)), (line, vals)
assert all(not x['configReadonly'] for x in d['settings'])
print('settings schema ok: 85 unique, 62 list, 11 alphaNumeric, 11 boolean, 1 numeric')
# v1.0.14: string settings save poison check. Every alphaNumeric field
# needs explicit maxLength covering its default, and defaults must not
# contain characters alphaNumeric editors reject ('#', '\\', '<', '>',
# '&', '%', '+', space, comma): strict alphaNumeric editor model.
# v1.0.16 device: provider reverted + key blank after reinstall,
# whole-form reject symptom; defaults must be [A-Za-z0-9] only.
import re
for x in d['settings']:
    if x['configType'] != 'alphaNumeric': continue
    assert x['configMaxLength'], (x['key'], 'missing maxLength')
    assert len(x['defaultValue']) <= x['configMaxLength'], x['key']
    assert re.fullmatch(r'[A-Za-z0-9]*', x['defaultValue']), (x['key'], x['defaultValue'])
print('string defaults save-safe: maxLength explicit, no rejected chars')
PYEOF
# Settings editor/save/sync failure simulation. Simulator
# Properties.setValue bypasses the phone editor, whole-form
# validation, sync, and the .SET file (v1.0.15 E01 device failure
# lived in that layer), so model it against the compiled schema:
# whole-form poison, blank readback, sync failure, partial sync,
# corrupted SET types, invalid values, save/reopen readback.
python3 tools/settings_save_sim.py out/fixed-settings.json \
  > ../settings-sim.log 2>&1 \
  || { cat ../settings-sim.log; fail "settings save simulator"; }
grep -E "SETTINGS_SIM FAIL" ../settings-sim.log \
  && fail "settings save simulator failures"
tail -1 ../settings-sim.log
python3 tools/settings_structural_golden.py out/fixed-settings.json > ../settings-structural.log 2>&1 || { cat ../settings-structural.log; fail "settings structural golden"; }
cat ../settings-structural.log
echo "build ok: $(stat -c%s out/fixed.prg) prg, $(stat -c%s out/beta.iq) iq"
sha256sum out/fixed.prg out/test.prg out/beta.iq

# Startup memory probe: gate-copy only, after shipped artifacts are built.
# Inject one println at onUpdate entry; probe.prg is never uploaded.
python3 - <<'PY' || fail "probe inject"
s = open('source/Segment34View.mc').read()
needle = "    function onUpdate(dc as Dc) as Void {\n"
probe = needle + ('        var _gs = System.getSystemStats(); '
  'System.println("GATE_MEM used=" + _gs.usedMemory + " total=" + _gs.totalMemory'
  ' + " free=" + _gs.freeMemory); '
  '_gateCount++; if (_gateCount == 5) { getApp().onSettingsChanged(); '
  'var _gp = System.getSystemStats(); '
  'System.println("SETTINGS_PEAK phase=postChange free=" + _gp.freeMemory); }\n')
assert s.count(needle) == 1, s.count(needle)
s = s.replace(needle, probe)
anchor = "    hidden var visible as Boolean = true;\n"
assert s.count(anchor) == 1
s = s.replace(anchor, anchor + "    hidden var _gateCount as Number = 0;\n")
open('source/Segment34View.mc', 'w').write(s)
# Settings-change peak probe (gate only): print free memory at entry/exit
# of app onSettingsChanged. Simulator cannot inject phone editor/sync/
# SET merge, so this measures app-side reload peak only.
a = open('source/Segment34App.mc').read()
old = "    function onSettingsChanged() as Void {\n"
new = old + '      var _ss = System.getSystemStats(); System.println("SETTINGS_PEAK phase=entry free=" + _ss.freeMemory);\n'
assert a.count(old) == 1
a = a.replace(old, new)
old2 = "      }\n    }\n\n    // Provider prefix"
new2 = '      }\n      var _se = System.getSystemStats(); System.println("SETTINGS_PEAK phase=exit free=" + _se.freeMemory);\n    }\n\n    // Provider prefix'
assert a.count(old2) == 1, a.count(old2)
open('source/Segment34App.mc', 'w').write(a.replace(old2, new2))
PY
J -o out/probe.prg -f monkey.jungle -y "$KEY" -d fr970 -w -r >>../build.log 2>&1 \
  || { tail -20 ../build.log; fail "probe build"; }
echo "probe build ok: $(stat -c%s out/probe.prg) prg (gate only, not uploaded)"

# Simulator unit tests. Known SDK 9.x quirk: monkeydo -t exits 1 even
# when the summary is PASSED with 0 failed/0 errors (also reported on
# fr970, Garmin forum 431493). Exit code alone is therefore not proof
# either way: require a complete, internally consistent summary and
# accept only exit 0 or 1. Timeout (124), other exits, missing or
# truncated summary, and any FAIL/ERROR line all fail the gate.
timeout 180 xvfb-run -a bash -c \
  "'$SDK/bin/simulator' & sleep 8; timeout 120 '$SDK/bin/monkeydo' '$OUT/src/out/test.prg' fr970 -t; echo MONKEYDO_EXIT=\$?" \
  > "$OUT/tests.log" 2>&1
python3 - "$OUT/tests.log" <<'PY' || fail "unit tests (see $OUT/tests.log)"
import re, sys
log = open(sys.argv[1], errors='replace').read()
ran = re.search(r'^Ran (\d+) tests?\s*$', log, re.M)
summ = re.search(r'^PASSED \(passed=(\d+), failed=(\d+), errors=(\d+)\)\s*$', log, re.M)
exitm = re.search(r'^MONKEYDO_EXIT=(\d+)\s*$', log, re.M)
bad_lines = re.findall(r'^(?:FAIL|ERROR)\s*$|FAILED', log, re.M)
assert ran, 'missing Ran line (truncated?)'
assert summ, 'missing PASSED summary (truncated or failed?)'
assert exitm, 'missing MONKEYDO_EXIT'
n, passed, failed, errors = int(ran.group(1)), *map(int, summ.groups())
code = int(exitm.group(1))
assert n > 0 and passed == n and failed == 0 and errors == 0, (n, passed, failed, errors)
assert not bad_lines, bad_lines[:3]
assert code in (0, 1), f'monkeydo exit {code} (124=timeout)'
print(f'unit tests ok: {passed}/{n} passed, 0 failed, 0 errors, '
      f'MONKEYDO_EXIT={code}' + (' (known SDK quirk, summary verified)' if code == 1 else ''))
PY

# Watch face startup: probe must report memory every onUpdate for 25s,
# peak headroom must clear the floor, screenshot must exist.
timeout 70 xvfb-run -a -s "-screen 0 1280x1024x24" bash -c \
  "'$SDK/bin/simulator' & sleep 8; timeout 25 '$SDK/bin/monkeydo' '$OUT/src/out/probe.prg' fr970; echo STARTUP_MONKEYDO_EXIT=\$? & sleep 18; if command -v import >/dev/null; then import -window root '$OUT/simulator.png' 2>/dev/null; else ffmpeg -y -loglevel error -f x11grab -video_size 1280x1024 -i \"\$DISPLAY\" -frames:v 1 '$OUT/simulator.png' 2>/dev/null; fi; wait; echo done" \
  > "$OUT/startup.log" 2>&1
grep -qiE "Out Of Memory|app crash|Error:" "$OUT/startup.log" \
  && { cat "$OUT/startup.log"; fail "simulator startup crash/OOM"; }
python3 - "$OUT/startup.log" "$MIN_HEADROOM" <<'PY' || fail "startup memory evidence (see $OUT/startup.log)"
import re, sys
log = open(sys.argv[1], errors='replace').read()
floor = int(sys.argv[2])
samples = [(int(u), int(t), int(f)) for u, t, f in
           re.findall(r'GATE_MEM used=(\d+) total=(\d+) free=(\d+)', log)]
assert len(samples) >= 10, f'only {len(samples)} GATE_MEM samples (face not updating?)'
peak = max(u for u, t, f in samples)
total = samples[0][1]
assert all(t == total for u, t, f in samples), 'totalMemory changed between samples'
headroom = total - peak
print(f'simulator startup ok: {len(samples)} memory samples, '
      f'peak used={peak} total={total} headroom={headroom} bytes '
      f'({headroom * 100 // total}% free at peak)')
assert headroom >= floor, f'headroom {headroom} < floor {floor}'
peaks = re.findall(r'SETTINGS_PEAK phase=(\w+) free=(\d+)', log)
assert [p for p, f in peaks] == ['entry', 'exit', 'postChange'], peaks
min_free = min(int(f) for p, f in peaks)
print(f'settings-change probe ok: phases={peaks} minFree={min_free}')
assert min_free >= floor, f'settings peak free {min_free} < floor {floor}'
PY
[ -s "$OUT/simulator.png" ] || fail "screenshot missing/empty"
[ "$(stat -c%s "$OUT/simulator.png")" -gt 10000 ] \
  || fail "screenshot suspiciously small: $(stat -c%s "$OUT/simulator.png") bytes"
echo "screenshot: $OUT/simulator.png ($(stat -c%s "$OUT/simulator.png") bytes)"
echo "GATE PASS"
