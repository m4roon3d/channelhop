#!/usr/bin/env python3
"""Cuts guide.json, the next hours of shows used for now and next in the channel lists,
from the day files in guide/ (see build_guide.py). The site refreshes more often than the
guide is grabbed, so each refresh cuts a fresh one.

Usage: guide_now.py GUIDE_DIR OUT.json"""
import datetime, glob, json, os, sys

ROOT, OUT = sys.argv[1], sys.argv[2]
AHEAD = 14 * 60

now = int(datetime.datetime.now(datetime.timezone.utc).timestamp() // 60)
index = json.load(open(os.path.join(ROOT, "index.json"), encoding="utf8"))
ch = {}
for day in index["days"]:
    for f in glob.glob(os.path.join(ROOT, day, "*.json")):
        if f.endswith(".more.json"):
            continue
        for cid, shows in json.load(open(f, encoding="utf8"))["ch"].items():
            have = ch.setdefault(cid, {})
            for s in shows:
                if s[0] + s[1] > now and s[0] < now + AHEAD:
                    have[s[0]] = [s[0] - now, s[1], s[2]]
ch = {cid: [v[k] for k in sorted(v)] for cid, v in ch.items() if v}
if not ch:
    sys.exit("The guide has nothing on now, so guide.json stays as it was")
json.dump({"at": now, "from": index.get("from", {}), "ch": ch}, open(OUT, "w", encoding="utf8"), ensure_ascii=False, separators=(",", ":"))
print(f"guide.json: {len(ch)} channels with shows in the next {AHEAD // 60} hours")
