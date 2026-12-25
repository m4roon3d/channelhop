#!/usr/bin/env python3
"""Tests every stream in channels.json the way a browser would play it: the
playlist, one quality inside it, then the start of a real piece of video.

4th value of each stream:
  1  plays in a browser
  0  no answer, or nothing new is being broadcast
  2  on air, but the station's settings stop other web pages playing it
  3  refused us: usually only open to viewers in some countries
  4  uses a video format or copy protection that browsers can't open
Streams marked local-only are left unmarked, as one server can't judge them."""
import collections, concurrent.futures, datetime, json, re, sys, time, urllib.error, urllib.request
from urllib.parse import urljoin

F = sys.argv[1] if len(sys.argv) > 1 else "channels.json"
SITE = "https://m4roon3d.github.io"
UA = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140 Mobile Safari/537.36"


class Bad(Exception):
    pass


def get(url, size):
    if not url.startswith("https://"):
        raise Bad(2, "insecure link")
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Origin": SITE, "Referer": SITE + "/"})
    try:
        with urllib.request.urlopen(req, timeout=12) as r:
            body = r.read(size)
            if not r.url.startswith("https://"):
                raise Bad(2, "insecure link")
            if r.headers.get("Access-Control-Allow-Origin") not in ("*", SITE):
                raise Bad(2, "closed to other sites")
            return body, r.url
    except urllib.error.HTTPError as e:
        raise Bad(3, f"refused {e.code}") if e.code in (401, 403, 451) else Bad(0, f"error {e.code}")
    except Bad:
        raise
    except Exception as e:
        raise Bad(0, "timeout" if "timed out" in str(e) else type(e).__name__)


def formats(ts):
    """Stream types listed in an MPEG-TS segment, or None if it isn't one."""
    start = next((i for i in range(0, 189) if ts[i:i + 1] == b"G" and ts[i + 188:i + 189] == b"G"), None)
    if start is None:
        return None
    pmt = None
    for i in range(start, len(ts) - 188, 188):
        p = ts[i:i + 188]
        pid = (p[1] & 31) << 8 | p[2]
        if not p[1] & 64 or (pid != 0 and pid != pmt):
            continue
        o = 4 + (p[4] + 1 if p[3] & 32 else 0)
        if o >= 187:
            continue
        o += p[o] + 1
        if pid == 0 and o + 12 <= 188:
            pmt = (p[o + 10] & 31) << 8 | p[o + 11]
        elif pid == pmt and o + 12 <= 188:
            end = min(188, o + 3 + ((p[o + 1] & 15) << 8 | p[o + 2]) - 4)
            o += 12 + ((p[o + 10] & 15) << 8 | p[o + 11])
            found = []
            while o + 5 <= end:
                found.append(p[o])
                o += 5 + ((p[o + 3] & 15) << 8 | p[o + 4])
            return found
    return []


def lines(text):
    return [l.strip() for l in text.splitlines() if l.strip()]


def last_piece(text):
    return next((l for l in reversed(lines(text)) if not l.startswith("#")), "")


def test(s):
    """Returns (mark, reason, media playlist url, its last piece)."""
    if s[0].startswith("yt:"):  # played by YouTube, see check.html
        return None, "youtube", "", ""
    try:
        body, url = get(s[0], 400_000)
        text = body.decode("utf8", "replace")
        if "#EXTM3U" not in text[:3000]:
            raise Bad(0, "not a stream")
        if "#EXT-X-STREAM-INF" in text:
            ls, options = lines(text), []
            for a, b in zip(ls, ls[1:]):
                if a.startswith("#EXT-X-STREAM-INF") and not b.startswith("#"):
                    m = re.search(r"[:,]BANDWIDTH=(\d+)", a)
                    options.append((int(m[1]) if m else 0, b))
            if not options:
                raise Bad(0, "empty playlist")
            body, url = get(urljoin(url, min(options)[1]), 2_000_000)
            text = body.decode("utf8", "replace")
        if re.search(r"METHOD=SAMPLE-AES|urn:uuid|com\.(apple|widevine|microsoft)", text):
            raise Bad(4, "copy protected")
        piece = last_piece(text)
        if not piece:
            raise Bad(0, "empty playlist")
        key = re.search(r'METHOD=AES-128,.*?URI="([^"]+)"', text)
        if key:
            get(urljoin(url, key[1]), 64)
        data, _ = get(urljoin(url, piece), 188 * 700)
        kinds = None if key else formats(data)
        if kinds and (set(kinds) & {1, 2, 0x10} or not set(kinds) & {0x1B, 0x24, 0x0F, 0x11, 3, 4}):
            raise Bad(4, "old video format")
        return 1, "plays", "" if "#EXT-X-ENDLIST" in text else url, piece
    except Bad as e:
        return e.args[0], e.args[1], "", ""


def moving(r):
    """Second look a minute later: a live playlist must have gained new pieces."""
    if not r[2]:
        return r
    try:
        now = last_piece(get(r[2], 2_000_000)[0].decode("utf8", "replace"))
    except Bad:
        return r
    return r if now != r[3] else (0, "frozen", "", "")


data = json.load(open(F, encoding="utf8"))
streams = [s for c in data[1:] for s in c["s"]]
t0 = time.time()
with concurrent.futures.ThreadPoolExecutor(48) as pool:
    results = list(pool.map(test, streams))
    time.sleep(max(0, 75 - (time.time() - t0)))
    results = list(pool.map(moving, results))
for s, r in zip(streams, results):
    s[3:] = [] if r[0] is None or (s[2] and r[0] != 1) else [r[0]]
plays = sum(1 for r in results if r[0] == 1)
for reason, n in collections.Counter(r[1] for r in results).most_common():
    print(f"{n:5} {reason}")
for c in data[1:]:
    if c["c"] == "IN":
        print("IN", c["n"], [r[1] for s, r in zip(streams, results) if any(s is x for x in c["s"])])
marks = [max((x[3] == 1 for x in c["s"] if len(x) > 3), default=False) for c in data[1:]]
print(f"{len(streams)} streams tested in {time.time() - t0:.0f}s, {plays} play; {sum(marks)} of {len(marks)} channels have one that plays")
if plays < len(streams) * 0.2:
    sys.exit("Too few played. The network is probably at fault, so the old file stays.")
data[0]["checked"] = datetime.date.today().isoformat()
with open(F, "w", encoding="utf8") as fh:
    fh.write("[\n" + ",\n".join(json.dumps(r, ensure_ascii=False, separators=(",", ":")) for r in data) + "\n]\n")
