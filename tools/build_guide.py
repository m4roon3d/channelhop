#!/usr/bin/env python3
"""Builds the TV guide for the channels in channels.json.

Schedules come from open TV guides: the sites the iptv-org EPG project keeps grabbers
for (read nightly by .github/workflows/guide.yml, chosen by tools/guide_sites.py), the
ready-made guides it lists in GUIDES.md, and any extra XMLTV guide named below. A guide
is tied to a channel by its iptv-org channel id, or by an exact, unique name in the same
country (see guide_sites.py), so a channel shows no listing rather than someone else's.

Writes, into OUTDIR:
  guide.json             what's on now and over the next hours, titles only, for the
                         channel lists: {"at": minutes since 1970, "from": {source: count},
                         "ch": {id: [[start, length, title], ...]}}, start counted from "at"
  guide/index.json       {"at", "days": ["2026-12-27", ...], "from", "cover": {country:
                         [channels with a guide, channels]}, "n": channels with a guide}
  guide/DAY/CC.json      one UTC day for one country: {"ch": {id: [[start, length, title,
                         episode, category], ...]}}, start in minutes since 1970, empty
                         fields dropped from the end
  guide/DAY/CC.more.K.json the descriptions for the same shows, in the same order:
                         {"ch": {id: ["...", ...]}}, loaded only when a show is opened. K is
                         bucket(id), so one file holds an eighth of a country's channels
Usage:
  build_guide.py [channels.json] [OUTDIR] [plan.json] [grabbed.xml ...]"""
import collections, csv, datetime, gzip, io, json, os, re, shutil, sys, urllib.request
import xml.etree.ElementTree as ET

CAT = sys.argv[1] if len(sys.argv) > 1 else "channels.json"
OUT = sys.argv[2] if len(sys.argv) > 2 else "."
PLAN = sys.argv[3] if len(sys.argv) > 3 else ""
GRABBED = sys.argv[4:]
LIST = "https://raw.githubusercontent.com/iptv-org/epg/master/GUIDES.md"
FEEDS = "https://raw.githubusercontent.com/iptv-org/database/master/data/feeds.csv"
EXTRA = os.environ.get("CHANNELHOP_GUIDES", "").split()  # more XMLTV guides, by address
DAYS = int(os.environ.get("CHANNELHOP_GUIDE_DAYS", "4"))  # UTC days kept, from today
NOW_AHEAD = 14 * 60  # guide.json covers this many minutes, a little more than the time between refreshes
UA = "channelhop guide builder (+https://m4roon3d.github.io/channelhop/)"


def fetch(url, size=300_000_000):
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept-Encoding": "gzip"})
    with urllib.request.urlopen(req, timeout=90) as r:
        body = r.read(size)
    return gzip.decompress(body) if body[:2] == b"\x1f\x8b" else body


def listed():
    """Addresses of the ready-made open guides that were up when GUIDES.md was last checked."""
    if os.environ.get("CHANNELHOP_OFFLINE"):
        return []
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


MORE = 8


def bucket(cid):
    """Which of the MORE description files holds a channel: the sum of its id's character codes."""
    return sum(ord(ch) for ch in cid) % MORE


def clip(s, n):
    s = re.sub(r"\s+", " ", (s or "").strip())
    return s if len(s) <= n else s[: n - 1].rstrip(" ,.;:") + "…"


def episode(el):
    """Season and episode as S2 E5, from xmltv_ns or the broadcaster's own numbering."""
    for e in el.findall("episode-num"):
        t = (e.text or "").strip()
        if e.get("system") == "xmltv_ns":
            parts = [p.split("/")[0].strip() for p in t.split(".")[:2]]
            se = [int(p) + 1 if p.isdigit() else None for p in parts]
            if len(se) == 2 and (se[0] or se[1]):
                return " ".join(x for x in [f"S{se[0]}" if se[0] else "", f"E{se[1]}" if se[1] else ""] if x)
        elif e.get("system") == "onscreen" and t:
            return clip(t, 20)
    for e in el.findall("episode-num"):
        t = (e.text or "").strip()
        if t.isdigit() and int(t) > 0:
            return f"E{int(t)}"
    return ""


def main():
    cat = json.load(open(CAT, encoding="utf8"))[1:]
    country = {c["id"]: c["c"] for c in cat}
    # Guides name channels the iptv-org way, sometimes with @feed on the end. A channel split
    # by language here is matched by the languages of the feed the guide names, or of its main feed.
    tongues, main_feed = {}, {}
    try:
        for f in csv.DictReader(io.StringIO(fetch(FEEDS, 50_000_000).decode("utf8"))):
            tongues[f["channel"], f["id"]] = f["languages"].replace(";", "-")
            if f["is_main"] == "TRUE" or f["channel"] not in main_feed:
                main_feed[f["channel"]] = f["languages"].replace(";", "-")
    except Exception as e:
        print("could not read the feed list, so channels split by language get fewer listings:", e)
    ours = collections.defaultdict(list)
    for c in cat:
        if c.get("own") or not c["s"]:
            continue
        base, _, langs = c["id"].partition("~")
        ours[base].append((c["id"], langs))
    plan = json.load(open(PLAN))["channels"] if PLAN and os.path.exists(PLAN) else {}

    now = int(datetime.datetime.now(datetime.timezone.utc).timestamp() // 60)
    today = datetime.datetime.now(datetime.timezone.utc).date()
    day0 = int(datetime.datetime(today.year, today.month, today.day, tzinfo=datetime.timezone.utc).timestamp() // 60)
    lo, hi = min(now - 6 * 60, day0), day0 + DAYS * 1440

    # Each source's shows, by our channel id: {source: {cid: [(start, stop, title, ep, kind, desc)]}}
    got = {}

    def read(name, data):
        rows = collections.defaultdict(list)
        n = 0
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
                if hits and start is not None and stop is not None and title and lo < stop and start < hi and 0 < stop - start <= 24 * 60:
                    sub = clip(el.findtext("sub-title"), 70)
                    ep = " · ".join(x for x in [episode(el), sub if sub.casefold() != title.casefold() else ""] if x)
                    kind = clip(next((k.text for k in el.findall("category") if (k.text or "").strip()), ""), 30)
                    desc = clip(el.findtext("desc"), 320)
                    for cid, _ in hits:
                        rows[cid].append((start, stop, clip(title, 90), clip(ep, 80), kind, desc))
                        n += 1
                el.clear()
        except ET.ParseError as e:
            print(f"stopped reading {name}: {e}")
        print(f"{name}: {n} shows for {len(rows)} channels")
        if rows:
            got[name] = rows

    for path in GRABBED:
        try:
            raw = open(path, "rb").read()
        except OSError as e:
            print(f"skipped {path}: {e}")
            continue
        read(re.sub(r"\.xml(\.gz)?$", "", os.path.basename(path)), gzip.decompress(raw) if raw[:2] == b"\x1f\x8b" else raw)
    for url in listed():
        try:
            read(re.sub(r"^https://([^/]+).*", r"\1", url), fetch(url))
        except Exception as e:
            print(f"skipped {url}: {e}")

    # Per channel, the source the plan put first that has shows, then any ready-made guide.
    # A channel's shows come from one source only, so two schedules never mix.
    ch, used = {}, collections.Counter()
    for cid in sorted({cid for rows in got.values() for cid in rows}):
        base = cid.partition("~")[0]
        order = [s for s, _ in plan.get(base, [])]
        order += [s for s in got if s not in order]
        for s in order:
            rows = got.get(s, {}).get(cid)
            if not rows:
                continue
            clean = []
            for r in sorted(set(rows)):
                if clean and r[0] < clean[-1][1]:
                    continue  # overlapping entries: keep the earlier one
                clean.append(r)
            if any(r[1] > now for r in clean):
                ch[cid] = clean
                used[s] += 1
                break

    # How each guide site did: channels asked of it, and how many it gave shows for
    asked = collections.Counter(s for v in plan.values() for s, _ in v)
    if asked:
        print("site: answered/asked")
        for s, n in asked.most_common():
            print(f"  {s}: {sum(1 for b, v in plan.items() if any(x == s for x, _ in v) and any(cid.partition('~')[0] == b for cid in got.get(s, {})))}/{n}")
    total = collections.Counter(c["c"] for c in cat if not c.get("own") and c["s"])
    have = collections.Counter(country[cid] for cid in ch)
    india = f", India {have['IN']} of {total['IN']}" if total["IN"] else ""
    print(f"{len(ch)} of {len(cat)} channels have listings{india}", dict(used.most_common()))
    if not ch:
        sys.exit("No listings found, so the last guide stays")

    # guide.json: the hours ahead, for now and next in the channel lists
    soon = {cid: [[s - now, e - s, t] for s, e, t, *_ in rows if e > now and s < now + NOW_AHEAD] for cid, rows in ch.items()}
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, "guide.json"), "w", encoding="utf8") as fh:
        json.dump({"at": now, "from": dict(used), "ch": {k: v for k, v in soon.items() if v}}, fh, ensure_ascii=False, separators=(",", ":"))

    # guide/: a file for each UTC day and country, with the descriptions apart
    root = os.path.join(OUT, "guide")
    shutil.rmtree(root, ignore_errors=True)
    days = []
    for d in range(DAYS):
        a, b = day0 + d * 1440, day0 + (d + 1) * 1440
        name = (today + datetime.timedelta(days=d)).isoformat()
        by_cc, more = collections.defaultdict(dict), collections.defaultdict(dict)
        for cid, rows in ch.items():
            # A show belongs to the day it starts in; one running over midnight also opens the next day
            sel = [r for r in rows if a <= r[0] < b or r[0] < a < r[1]]
            if not sel:
                continue
            cc = country[cid]
            shows = [[s, e - s, t, ep, k] for s, e, t, ep, k, _ in sel]
            for x in shows:
                while x[-1] == "":
                    x.pop()
            by_cc[cc][cid] = shows
            more[cc][cid] = [r[5] for r in sel]
        if not by_cc:
            continue
        os.makedirs(os.path.join(root, name), exist_ok=True)
        for cc in by_cc:
            parts = [("", by_cc[cc])] + [(f".more.{k}", {i: v for i, v in more[cc].items() if bucket(i) == k}) for k in range(MORE)]
            for suffix, body in parts:
                if body:
                    with open(os.path.join(root, name, cc + suffix + ".json"), "w", encoding="utf8") as fh:
                        json.dump({"ch": body}, fh, ensure_ascii=False, separators=(",", ":"))
        days.append(name)
    with open(os.path.join(root, "index.json"), "w", encoding="utf8") as fh:
        json.dump({"at": now, "days": days, "from": dict(used), "n": len(ch), "more": MORE,
                   "cover": {cc: [have[cc], total[cc]] for cc in sorted(have, key=lambda c: -have[c])}},
                  fh, ensure_ascii=False, separators=(",", ":"))


main()
