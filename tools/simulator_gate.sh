#!/bin/bash
# Mandatory pre-upload gate. No candidate is ready until this passes.
# Usage: tools/simulator_gate.sh [outdir]
# Env: SDK (default ~/.Garmin/ConnectIQ/Sdks/connectiq-sdk-lin-9.3.1),
#      JAVA_HOME_BIN, DEV_KEY, SIM_LIBS (extra LD_LIBRARY_PATH for simulator)
set -u
cd "$(dirname "$0")/.."
OUT="${1:-/tmp/seg34-gate}"
SDK="${SDK:-$HOME/.Garmin/ConnectIQ/Sdks/connectiq-sdk-lin-9.3.1}"
JAVA="${JAVA_HOME_BIN:-$HOME/workspace/ciq-local/jre/bin}/java"
KEY="${DEV_KEY:-$HOME/workspace/connectiq-toolchain/private/developer_key.der}"
export LD_LIBRARY_PATH="${SIM_LIBS:-/tmp/simlibs/root/usr/lib/x86_64-linux-gnu}:${LD_LIBRARY_PATH:-}"
export PATH="$(dirname "$JAVA"):$PATH"
export TZ=America/Los_Angeles
fail() { echo "GATE FAIL: $1"; exit 1; }
[ -f "$SDK/bin/monkeybrains.jar" ] || fail "SDK missing"
[ -f "$KEY" ] || fail "signing key missing"

# Build in a copy with workflow defaults/beta ID, exactly like CI.
rm -rf "$OUT"; mkdir -p "$OUT"
cp -r . "$OUT/src" 2>/dev/null || fail "copy"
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
echo "build ok: $(stat -c%s out/fixed.prg) prg, $(stat -c%s out/beta.iq) iq"
sha256sum out/fixed.prg out/test.prg out/beta.iq

# Simulator: unit tests must all pass, then watch face must stay up 25s
# with no crash/OOM in console. Screenshot if ImageMagick present.
run_sim() { # $1=prg $2=extra monkeydo args $3=log $4=timeout
  timeout "$4" xvfb-run -a bash -c \
    "'$SDK/bin/simulator' & sleep 8; timeout 90 '$SDK/bin/monkeydo' '$1' fr970 $2; echo MONKEYDO_EXIT=\$?" \
    > "$3" 2>&1
}
run_sim "$OUT/src/out/test.prg" "-t" "$OUT/tests.log" 180
grep -q "FAILED" "$OUT/tests.log" && { grep -E "FAIL$|ERROR$|FAILED" "$OUT/tests.log"; fail "unit tests"; }
grep -E "Ran [0-9]+ tests" "$OUT/tests.log" || fail "unit tests did not run"
echo "unit tests ok"

timeout 70 xvfb-run -a -s "-screen 0 1280x1024x24" bash -c \
  "'$SDK/bin/simulator' & sleep 8; timeout 25 '$SDK/bin/monkeydo' '$OUT/src/out/fixed.prg' fr970 & sleep 18; command -v import >/dev/null && import -window root '$OUT/simulator.png' 2>/dev/null; wait; echo done" \
  > "$OUT/startup.log" 2>&1
grep -qiE "Out Of Memory|app crash|Error:" "$OUT/startup.log" \
  && { cat "$OUT/startup.log"; fail "simulator startup crash/OOM"; }
echo "simulator startup ok (25s, no crash/OOM)"
[ -f "$OUT/simulator.png" ] && echo "screenshot: $OUT/simulator.png"
echo "GATE PASS"
