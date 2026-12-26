#!/usr/bin/env python3
"""Builds guide.json, what's on now and next, for the channels in channels.json.

Schedules come from the open TV guides that the iptv-org EPG project lists for
anyone to use (GUIDES.md), and from any extra XMLTV guide named below. A guide
is matched to a channel by its iptv-org channel id, never by a similar name, so
a channel shows no listing rather than someone else's.

guide.json: {"at": build time in minutes since 1970, "from": {source: count},
             "ch": {channel id: [[start, length, title], ...]}}
Start and length are minutes; start counts from "at". Usage:
  build_guide.py [channels.json] [guide.json]"""
import collections, csv, datetime, gzip, io, json, os, re, sys, urllib.request
import xml.etree.ElementTree as ET

CAT = sys.argv[1] if len(sys.argv) > 1 else "channels.json"
OUT = sys.argv[2] if len(sys.argv) > 2 else "guide.json"
LIST = "https://raw.githubusercontent.com/iptv-org/epg/master/GUIDES.md"
FEEDS = "https://raw.githubusercontent.com/iptv-org/database/master/data/feeds.csv"
EXTRA = os.environ.get("CHANNELHOP_GUIDES", "").split()  # more XMLTV guides, by address
AHEAD = 48 * 60  # minutes of listings kept after the build
UA = "channelhop guide builder (+https://m4roon3d.github.io/channelhop/)"


def fetch(url, size=300_000_000):
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept-Encoding": "gzip"})
    with urllib.request.urlopen(req, timeout=90) as r:
        body = r.read(size)
    return gzip.decompress(body) if body[:2] == b"\x1f\x8b" else body


def guides():
    """Addresses of the open guides that were up when GUIDES.md was last checked."""
    try:
        text = fetch(LIST, 2_000_000).decode("utf8")
    except Exception as e:
        print("could not read the list of guides:", e)
        return list(EXTRA)
    out = []
    for row in re.findall(r"<tr>(.*?)</tr>", text):
        if "🟢" not in row:
            continue
        links = re.findall(r'href="(https://[^"]+)"', row)
        host = (re.search(r"https://([^/]+)", links[0]) or [None, ""])[1] if links else ""
        if not links or re.fullmatch(r"[\d.:]+", host):
            continue
        out.append(next((l for l in links if l.endswith(".gz")), links[0]))
    return out + EXTRA


def when(s):
    """XMLTV time, like 20261226153000 +0530, in minutes since 1970."""
    m = re.match(r"(\d{12})(\d\d)?\s*([+-]\d{4})?", s or "")
    if not m:
        return None
    t = datetime.datetime.strptime(m[1], "%Y%m%d%H%M")
    z = m[3] or "+0000"
    off = (int(z[1:3]) * 60 + int(z[3:5])) * (1 if z[0] == "+" else -1)
    return int(t.replace(tzinfo=datetime.timezone.utc).timestamp() // 60) - off


def main():
    cat = json.load(open(CAT, encoding="utf8"))[1:]
    # Guides name channels the iptv-org way, sometimes with @feed on the end. A channel split
    # by language here is matched by the languages of the feed the guide names, or of its main feed.
    tongues, main_feed = {}, {}
    try:
        for f in csv.DictReader(io.StringIO(fetch(FEEDS, 50_000_000).decode("utf8"))):
            tongues[f["channel"], f["id"]] = f["languages"].replace(";", "-")
            if f["is_main"] == "TRUE" or f["channel"] not in main_feed:
                main_feed[f["channel"]] = f["languages"].replace(";", "-")
    except Exception as e:
        print("could not read the feed list, so channels split by language get no listings:", e)
    ours = collections.defaultdict(list)
    for c in cat:
        if c.get("own") or not c["s"]:
            continue
        base, _, langs = c["id"].partition("~")
        ours[base].append((c["id"], langs))
    now = int(datetime.datetime.now(datetime.timezone.utc).timestamp() // 60)
    found, used = {}, collections.Counter()
    for url in guides():
        try:
            data = fetch(url)
        except Exception as e:
            print(f"skipped {url}: {e}")
            continue
        got = 0
        try:
            for _, el in ET.iterparse(io.BytesIO(data)):
                if el.tag == "channel":
                    el.clear()
                    continue
                if el.tag != "programme":
                    continue
                gid = el.get("channel", "")
                base, _, feed = gid.partition("@")
                hits = ours.get(base, [])
                if len(hits) > 1 or hits and hits[0][1]:
                    lang = tongues.get((base, feed)) if feed else main_feed.get(base)
                    hits = [h for h in hits if h[1] == lang]
                start, stop = when(el.get("start")), when(el.get("stop"))
                title = (el.findtext("title") or "").strip()
                el.clear()
                if not hits or start is None or stop is None or not title or stop <= now or start > now + AHEAD or stop - start > 24 * 60:
                    continue
                for cid, _ in hits:
                    # The first guide to list a channel keeps it
                    if found.get(cid, (url,))[0] != url:
                        continue
                    found.setdefault(cid, (url, []))[1].append((start, stop, title[:90]))
                    got += 1
        except ET.ParseError as e:
            print(f"stopped reading {url}: {e}")
        print(f"{url}: {got} listings")
    ch = {}
    for cid, (url, rows) in found.items():
        rows = sorted(set(rows))
        clean = []
        for s, e, t in rows:
            if clean and s < clean[-1][1]:
                continue  # overlapping entries: keep the earlier one
            clean.append((s, e, t))
        if clean:
            ch[cid] = [[s - now, e - s, t] for s, e, t in clean]
            used[re.sub(r"^https://([^/]+).*", r"\1", url)] += 1
    print(f"{len(ch)} of {len(cat)} channels have listings", dict(used))
    if not ch:
        sys.exit("No listings found, so the last guide stays")
    with open(OUT, "w", encoding="utf8") as fh:
        json.dump({"at": now, "from": dict(used), "ch": ch}, fh, ensure_ascii=False, separators=(",", ":"))


main()
