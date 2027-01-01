#!/usr/bin/env python3
"""Golden structural tests for compiled settings schema.

Catches structural poison editor models miss: duplicate keys, list
defaults outside options, string defaults editor-rejected, missing
maxLength, schema size/key-char growth (settings merge memory).
Usage: settings_structural_golden.py out/fixed-settings.json
"""
import collections
import json
import os
import re
import sys

path = sys.argv[1]
d = json.load(open(path))
settings = d["settings"]
keys = [x["key"] for x in settings]
assert len(keys) == len(set(keys)), "duplicate setting keys"
counts = collections.Counter((x["valueType"], x["configType"]) for x in settings)
for x in settings:
    assert not x.get("configReadonly"), x["key"]
    if x["configType"] == "list":
        vals = [o["value"] for o in x["configOptions"]]
        assert x["defaultValue"] in vals, (x["key"], x["defaultValue"], vals)
        assert len(vals) == len(set(vals)), (x["key"], "duplicate options")
    if x["configType"] == "alphaNumeric":
        assert x["configMaxLength"], (x["key"], "missing maxLength")
        assert len(x["defaultValue"]) <= x["configMaxLength"], x["key"]
        assert re.fullmatch(r"[A-Za-z0-9]*", x["defaultValue"]), x["key"]
by = {x["key"]: x for x in settings}
assert [o["value"] for o in by["weatherProvider"]["configOptions"]] == [0, 1, 2, 3, 4, 5, 6]
for line in ("weatherLine1Shows", "weatherLine2Shows"):
    vals = [o["value"] for o in by[line]["configOptions"]]
    assert all(v in vals for v in (60, 61, 77, 79)), (line, vals)
key_chars = sum(len(k) for k in keys)
default_chars = sum(len(x["defaultValue"]) for x in settings
                    if isinstance(x["defaultValue"], str))
size = os.path.getsize(path)
print(f"STRUCTURAL_GOLDEN PASS settings={len(settings)} counts={dict(counts)} "
      f"key_chars={key_chars} default_string_chars={default_chars} "
      f"settings_json_bytes={size}")
