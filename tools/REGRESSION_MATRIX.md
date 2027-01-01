# Segment34 regression matrix v1.0.0 to v1.0.14 pending

No beta upload until `tools/simulator_gate.sh` (build + all unit tests +
25s startup, peak headroom >= 12288) and `tools/simulator_scenarios.sh`
(8 seeded Line1/Line2 storage scenarios, rendered text + screenshots) pass
on the exact candidate.

| Ver | Issue (before) | Fix | After evidence |
|---|---|---|---|
| 1.0.0 | Forecast cnt too large / no dry suffix | cnt8 forecast | Device photo Dec 29: `100% DRY IN 10H`; `testDynamicForecastSlotCount` |
| 1.0.1 | No smart today/tomorrow lines | Fields 77/79 smart lines | Device photo; `testSmartWeatherDynamicMapping`, `testTomorrowWeatherRainStart` |
| 1.0.2 | Top pair clipped, labels shown | Hide FL/SET labels, larger top pair | Device photo; `testTopPairString` |
| 1.0.3/4 | Calendar title hunt: native longLabel generic `Next Event` | Field 78 time only, manual title fallback, smart context removed | Device photo `04:00 NEXT EVEN`; `testCalendarEventTitleTruncates`, `testParseNextEventStart` |
| 1.0.5 | Top font clipped at 27px, gap at 20px | 24px top pair | Device photo Dec 29 14:48; scenario TOP log |
| 1.0.6 | 3-hour slots, fixed horizon, repeated retries | One Call hourly cnt4 pages, dynamic horizon, conditional 15-min transition hour (1 call), retry once 5min | `testOneCallPageFixture`, `testRefine15TriggerBoundaries`, `testFailureRetryOnceThenNormalInterval`, `testOneCallCap500` |
| 1.0.7 | Forecast every cycle, color save refetch, redraw waste | Adaptive forecast, tomorrow segment cadence, settings signature, minute/hourly display refresh, skip hidden | `testAdaptiveForecastInterval`, `testForecastPlanSegments`, `testVisualSettingsSaveKeepsSchedule`, `testHiddenFieldCodes`, `testMinuteRefreshBoundary` |
| 1.0.8 | Evening `MIST` no suffix: scan stopped at sleep, stale hourly condition | Full-horizon transition scan, One Call current wins, independent current 15min, everything One Call, free fallback only | `testEveningMistRainTomorrowTransition`; scenario 2 `MIST RAIN 13H` |
| 1.0.9 | `HEAVY RAIN` no suffix after rain started: only first transition stored | Store transition sequence, resolve by current wet/dry, mismatch recovery | `testRainForecastTransitionSequence`; scenario 0 `HVY RAIN DRY 8H`, scenario 5 past-start `MOD RAIN DRY 34H` |
| 1.0.10 | Line1 blank wrong-day tomorrow, stale top, battery threshold 20% | Wrong-day/blank forces full forecast, face-show recheck, 48h suffix, battery 10% hourly | `testTomorrowWeatherStaleDayBlank`, `testFetchPolicyIntervals` (10/11/charging); scenario 4 wrong-day guard |
| 1.0.11 | Blank Line1/Line2 matrix, settings key-save IQ error, then OOM crash on update | Blank QA matrix, unified wet, error no override, crash guards, safe property getters; OOM root cause: release bytecode over 128KB watch-face limit | `testLineBlankQaMatrix`, `testSafePropertyGetters`, `testGateCorruptStorageNoCrash`; scenario 3 error override; before: v1.0.11 simulator/device OOM, after: gate headroom |
| 1.0.12 | Compile-only proof insufficient; headroom 4,704 bytes | Mandatory simulator gate, memory trim: lazy graph renderers, AMOLED palettes to string resource, font dedupe, lazy AOD font/pattern, packed condition tables | Gate: all unit tests pass, startup peak headroom >= 12288, screenshot; scenarios 0-9 rendered text verified |

## E2E coverage areas

| Area | Evidence |
|---|---|
| API keys / settings save | `testGateAllPropertiesRoundtrip`, `testGateSettingsChangeMatrix` (provider/key/location/lines/colors/formats/interval/visual, save/readback/onSettingsChanged), `testGateSettingsSaveFailureOutcomes` (poison/blank/sync-fail/partial/corrupt-types/invalid-list -> E01, no crash), `tools/settings_save_sim.py` editor+sync+SET model vs compiled schema (whole-form poison, blank readback, sync fail/partial, corrupt SET, invalid values) in gate. Simulator Properties.setValue bypasses phone editor/sync/SET: model is not Garmin proof |
| OWM APIs | One Call current/hourly/15-min fixtures, pagination gap/duplicate/bad-next, cap 500, free fallback decision tests |
| Battery optimizations | Adaptive forecast, clear/low-battery hourly current, sleep suppression wake-1h, retry once, minute/hourly refresh, skip hidden, lazy graph/AOD resources |
| Weather today permutations | `testGateTodayMatrixPermutations`: 12 conditions x 9 transition shapes |
| Weather tomorrow permutations | `testGateTomorrowMatrixPermutations`: 8 conditions x plain/wrong-day/range/PM |
| Time of day | `testGateFetchTimeOfDayMatrix`: awake, before sleep, sleep, wake-1h, wake before 01:00 |
| Rendered face | `tools/simulator_scenarios.sh` scenarios 0-9 screenshots + L1/L2/TOP log assertions |
| Memory | Gate GATE_MEM probe, peak headroom floor 12288 bytes |
| 1.0.13 | OWM key blank readback; provider Garmin + weather-data fields UNKNOWN/blank from stale cross-provider storage | Provider switch clears cached weather; all-property roundtrip + provider/field combo gate tests; compiled schema check | Gate tests + schema; device settings-sync proof pending |
| 1.0.14 pending | OWM key + location override blank after save on device; upstream saved | Explicit maxLength all alphaNumeric, `#`-free baked color defaults (dual-format parser), space-separator location, gate save-safe default validation | Gate tests + compiled schema; device save proof pending |
| 1.0.15 | Line2 `UNKNOWN`, Line1 blank, no root cause visible | Compact error codes both lines, compact detail + stored last-error log, fresh key/location/color property IDs bypass old SET entries, blank-key simulator before/after proof | `testGateBlankOwmKeyUnknownThenValidCurrent`, `testGateWeatherErrorCodesAndDebugLog`; scenarios 8 E01, 9 E09 |
| 1.0.16 pending | v1.0.15 device E01, key blank after save despite fresh IDs; simulator never simulated editor save errors | Settings save simulator in gate + settings-change/failure-outcome gate tests; blank key surfaces E01 at onSettingsChanged; corrupted interval type falls back 900 | Gate settings-sim log + tests; device editor/sync behavior still unverified |
| 1.0.19 pending | Dec 31 device E09 + MODERATE RAIN no dry suffix; date THUDEC31 | Accept live http One Call next URLs, numeric-safe free fallback, forecast error not masked by current, ond date spacing fallback; Line2 abbreviated always, missing transition error suffix | `testDec31HttpNextTomorrowAndDrySuffix`, `testGateDateCustomFormatSpacing`, `testSmartWeatherMissingTransitionErrorSuffix`; scenarios 10-11 |
| 1.0.20 pending | Dec 31 device E05 FCST -403 + MODERATE RAIN + THUDEC31 (pre-v1.0.19 display markers) | -403 = NETWORK_RESPONSE_OUT_OF_MEMORY background response conversion; free fallback cnt cap 8, free retained One Call entries, -403/-402 halving retry 8->4->2 | `testOwmForecastMinus403IsSurfaced`, `testForecastFallbackDecision` ladder; gate |
| 1.0.21 pending | Dec 31 11:48 Line1 E09, Line2 LT RAIN DRY 4H, date fixed: free cnt8 fallback shape, tomorrow coverage to 10:00 rejected | Compact One Call tail entries after first 8, full horizon to tomorrow window end schedule-null, preserve wx_fcst_diag as E09 FCST detail | `testDec31FallbackDry4TomorrowE09CompactOneCall`; scenario 12 |
| 1.0.22 | Providers MET/NWS/WeatherAPI/Pirate + 2 key boxes; headroom fell to 8072B (settings-save danger zone) | Compact text parsers, hourly alt fetch floor, blank-key E01 selection preserved, no silent switch, memory trims (CGM/VO2 trend/activity dist/icon color/twilight/golden/obscure fields blank) | ProviderServiceTest fixtures, settings sim 85/provider 0-6/blank-key cases, gate headroom; device fetch/save proof pending upload approval |
| 1.0.23 pending | Jan 1 1:25pm TMRW CLEAR / OVERCAST E05; WeatherAPI removal requested | Legit no-transition coverage beats stale E05/E06; alt chunks 8KB->4KB, Pirate exclude daily/flags; WeatherAPI selector/key/parser removed, ID5 migrates OWM, Pirate ID6 preserved | testSmartWeatherMissingTransitionErrorSuffix legitDryErr, testProviderKeysAndInterval normalize, settings sim 84/provider [0,1,2,3,4,6], gate |
