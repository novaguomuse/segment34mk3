#!/usr/bin/env python3
"""Golden setting-change tests across historical commits (bisect).

For each commit: extract properties.xml/settings.xml/workflow, apply
workflow default seds, then run golden cases:
 G1 provider 1->0 save/reopen
 G2 key save/reopen
 G3 provider+key+location-comma save/reopen
 G4 visual-only save keeps key
Under two editor models: lenient (space/comma ok, # rejected) and
strict alphaNumeric ([A-Za-z0-9] only). Whole-form validation: any
untouched default invalid under model rejects entire save.
"""
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

COMMITS = [
    ("upstream", "origin/main"),
    ("v1.0.0-ish defaults", "0d31d24"),
    ("smart+nextEvent", "ec381f0"),
    ("smart context", "2cd3481"),
    ("v1.0.2 smart lines", "b45de3a"),
    ("v1.0.12", "545912f"),
    ("v1.0.13 casing", "b0949f3"),
    ("v1.0.14 maxLength", "c847f41"),
    ("v1.0.15 fresh IDs", "efcf620"),
    ("v1.0.16", "73df6b5"),
    ("working tree v1.0.17", None),
]
KEY = "0123456789abcdef0123456789abcdef"


def show(commit, path):
    if commit is None:
        try:
            return open(path).read()
        except FileNotFoundError:
            return ""
    r = subprocess.run(["git", "show", f"{commit}:{path}"],
                       capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else ""


def apply_seds(props, workflow):
    for line in workflow.splitlines():
        m = re.search(r"sed -i 's\|(.*)\|(.*)\|' resources/settings/properties\.xml", line)
        if m:
            props = props.replace(m.group(1), m.group(2))
    return props


def schema(commit):
    props = apply_seds(show(commit, "resources/settings/properties.xml"),
                       show(commit, ".github/workflows/build-fr970.yml"))
    settings = show(commit, "resources/settings/settings.xml")
    defaults = {}
    for p in ET.fromstring(props):
        v = p.text or ""
        if p.get("type") == "number":
            v = int(v)
        elif p.get("type") == "boolean":
            v = v == "true"
        defaults[p.get("id")] = v
    configs = {}
    for s in ET.fromstring(settings):
        key = s.get("propertyKey").split(".")[-1]
        cfg = s.find("settingConfig")
        opts = [int(e.get("value")) for e in cfg.findall("listEntry")] \
            if cfg is not None else []
        configs[key] = {
            "type": cfg.get("type") if cfg is not None else None,
            "maxLength": cfg.get("maxLength") if cfg is not None else None,
            "options": opts,
        }
    return defaults, configs


def field_error(defaults, configs, key, value, strict):
    cfg = configs.get(key, {})
    if isinstance(value, str):
        if cfg.get("maxLength") and len(value) > int(cfg["maxLength"]):
            return "maxLength"
        pat = r"[A-Za-z0-9]*" if strict else r"[A-Za-z0-9 ,.-]*"
        if not re.fullmatch(pat, value):
            return "chars"
    elif isinstance(value, int) and not isinstance(value, bool):
        if cfg.get("options") and value not in cfg["options"]:
            return "not-in-list"
    return None


def golden(defaults, configs, strict):
    key_id = next((k for k in defaults if k.startswith("owmApiKey")), None)
    loc_id = next((k for k in defaults
                   if k.startswith("owmLocationOverride")), None)
    cases = {
        "G1 provider": {"weatherProvider": 0},
        "G2 key": {key_id: KEY},
        "G3 prov+key+loc": {"weatherProvider": 0, key_id: KEY,
                             loc_id: "37.66141,-122.41904"},
        "G4 visual": {"colorTheme": 12},
    }
    out = {}
    for name, edits in cases.items():
        form = dict(defaults)
        form.update(edits)
        errors = {k: e for k, v in form.items()
                  if (e := field_error(defaults, configs, k, v, strict))}
        out[name] = "PASS" if not errors else \
            "REJECT:" + ",".join(sorted(errors))
    return out


def main():
    for label, commit in COMMITS:
        defaults, configs = schema(commit)
        strings = {k: v for k, v in defaults.items()
                   if isinstance(v, str) and v}
        print(f"\n== {label} ({commit or 'WT'}) settings={len(configs)} "
              f"maxLengthFields="
              f"{sum(1 for c in configs.values() if c['maxLength'])}")
        print("  string defaults:", strings)
        for strict in (False, True):
            res = golden(defaults, configs, strict)
            print(f"  {'strict' if strict else 'lenient'}: " +
                  " | ".join(f"{k}={v}" for k, v in res.items()))
    return 0


if __name__ == "__main__":
    sys.exit(main())
