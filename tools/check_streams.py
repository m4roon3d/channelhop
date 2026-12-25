#!/usr/bin/env python3
"""Tests every stream in channels.json and writes the result back.

4th value of each stream:  1 plays in a browser,  2 alive but the station does
not allow other web pages to play it (fine in a native app),  0 no answer.
A run on a server in one country can't judge local-only streams, so those are
never marked dead."""
import concurrent.futures, datetime, json, sys, urllib.request

F = sys.argv[1] if len(sys.argv) > 1 else "channels.json"
UA = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/140 Safari/537.36"


def test(s):
    if s[0].startswith("yt:"):  # played by YouTube, see check.html
        return None
    try:
        req = urllib.request.Request(s[0], headers={"User-Agent": UA, "Origin": "https://example.org"})
        with urllib.request.urlopen(req, timeout=15) as r:
            if b"#EXTM3U" not in r.read(2048):
                return 0
            return 1 if r.headers.get("Access-Control-Allow-Origin") in ("*", "https://example.org") else 2
    except Exception:
        return None if s[2] else 0


data = json.load(open(F, encoding="utf8"))
streams = [s for c in data[1:] for s in c["s"]]
with concurrent.futures.ThreadPoolExecutor(32) as pool:
    marks = list(pool.map(test, streams))
for s, m in zip(streams, marks):
    s[3:] = [] if m is None else [m]
alive = sum(1 for m in marks if m)
for c in data[1:]:
    if c["c"] == "IN":
        print("IN", c["n"], ",".join(c["l"]), ["yt" if s[0].startswith("yt:") else (s[3] if len(s) > 3 else "?") for s in c["s"]])
print(f"{len(streams)} streams, {alive} answered, {marks.count(1)} play in a browser")
if alive < len(streams) * 0.2:
    sys.exit("Too few answered. The network is probably at fault, so the old file stays.")
data[0]["checked"] = datetime.date.today().isoformat()
with open(F, "w", encoding="utf8") as fh:
    fh.write("[\n" + ",\n".join(json.dumps(r, ensure_ascii=False, separators=(",", ":")) for r in data) + "\n]\n")
