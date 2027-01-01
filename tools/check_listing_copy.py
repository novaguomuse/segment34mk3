#!/usr/bin/env python3
import re
import sys
from pathlib import Path

text = Path("docs/LISTING.md").read_text()
blocks = re.findall(r"```text\n(.*?)\n```", text, re.S)
if len(blocks) != 2:
    print(f"FAIL expected 2 listing blocks, found {len(blocks)}")
    sys.exit(1)
names = ["Description", "What's New"]
ok = True
for name, block in zip(names, blocks):
    count = len(block)
    print(f"{name}: {count} / 4000 characters")
    if count > 4000:
        ok = False
if not ok:
    sys.exit(1)
print("PASS listing copy within Garmin 4000-character limits")
