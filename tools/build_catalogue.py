#!/usr/bin/env python3
"""Builds channels.json for channelhop from the open iptv-org database.

A stream is kept only when it is served by the broadcaster itself:
  own  - the stream host is on the broadcaster's own website domain
  cdn  - the host is a CDN whose customer name is the broadcaster's name
  hand - the host is on the short HAND list below, checked by a person
Re-streams, bare IP addresses, expiring tokens, blocklisted, adult and closed
channels are dropped.  Usage: build_catalogue.py [cache_dir] [out.json]
"""
import collections, concurrent.futures, csv, io, json, os, re, sys, urllib.request
from urllib.parse import urlparse

CACHE = sys.argv[1] if len(sys.argv) > 1 else None
OUT = sys.argv[2] if len(sys.argv) > 2 else "channels.json"
RAW = "https://raw.githubusercontent.com/iptv-org/"

CDN = set("""akamaized.net akamaihd.net mncdn.com ercdn.net daioncdn.net cdnvideo.ru kwikmotion.com
edgenextcdn.net cdn77.org fastly.net azureedge.net b-cdn.net msvdn.net 5centscdn.com streamlock.net
mdstrm.com vidgyor.com rudo.video wmncdn.net gcdn.co llnwd.net vgcdn.net infomaniak.com""".split())
STOP = set("""tv www live the news media online web stream play radio television gov info blogspot facebook
youtube google wixsite wordpress sites twitter instagram channel""".split())
HAND = {  # text found in the host -> channel id prefix
    "dwamdstream": "DW", "hls.nhkworld.jp": "NHKWorld", "medya.trt.com.tr": "TRT",
    "ctnd-com.akamaized.net": "Arirang", "getaj.net": "AlJazeera", "thehlive.com": "AlJazeera",
    "vrtcdn.be": "", "abc-news-dmd-streams-1.akamaized.net": "ABCNews.au",
    "playhls.media.nic.in": "",  # National Informatics Centre, Government of India
    # Indian broadcasters whose own servers carry another name
    "livestream.rajtv.tv": "Raj", "aasthaott": "Aastha", "mmtvlive3": "ManoramaNews",
    "mmtv-vglivessai": "MazhavilManorama", "live-dangal": "Dangal", "bharatvarshnews9": "", "vg-republictvlive": "Republic",
    "pl-indiatvnews": "IndiaTV", "aajtaklive.vgcdn.net": "GoodNewsToday", "feeds.intoday.in": "", "guaranteenews.in": "GuaranteeNews",
    "powertvkannada.com": "PowerTV", "rbmn-live.akamaized.net": "RedBullTV",
    "gtcnews.akamaized.net": "GTCNews", "gtcpunjabi.akamaized.net": "GTCPunjabi", "punjabishorts.akamaized.net": "PunjabiShorts",
    "vg-pitaaratvlive": "Pitaara.in",
    # Film and show channels served by their own networks: Enterr10 (Dangal's owner), Wayanad Vision,
    # Odisha Television (which runs Tarang and OTV), Punjab Plus and Diya TV
    "live-bhojpuri.akamaized.net": "BhojpuriCinema", "online.wayanadvision.in": "WayanadVision",
    "livetv.tarangplus.in": "OdishaTV", "punjabplustv.akamaized.net": "PunjabPlus", "stream.diyatvinc.com": "DiyaTV",
    # Food, travel and documentary channels from their owners: PBS's Create and World, Peer TV (South Tyrol),
    # Fun Roads, Maldives TV (Public Service Media) and Antena's Chefi channels on its own Antena Play
    "create.lls.pbs.org": "Create.us", "world.lls.pbs.org": "WorldChannel", "iptv.peer.biz": "PeerTV",
    "www.funroads-hls1.com": "FunRoads", "lana.psm.mv": "MaldivesTV", "live77cdn2.antenaplay.ro": "Chefi",
}
LANG_FIX = {"NHKWorldJapan.jp": ("eng",)}  # the open list has these wrong
# Feeds a broadcaster makes for one licensed partner, not for the public
PARTNER = re.compile(r"ptnr|partner|syndicat|yupp|samsung|xiaomi|abpmitv|tatasky|tataplay|airtel|jiotv|rakuten|roku|firetv|plutotv|waves|prasar", re.I)
GENRE = {
    "news": "News", "weather": "News", "business": "Business", "music": "Music", "religious": "Faith",
    "entertainment": "Entertainment", "comedy": "Entertainment", "interactive": "Entertainment",
    "education": "Learning", "science": "Learning", "documentary": "Learning",
    "legislative": "Parliament", "public": "Parliament", "movies": "Film and series",
    "series": "Film and series", "classic": "Film and series", "kids": "Kids", "animation": "Kids",
    "family": "Kids", "sports": "Sport", "auto": "Sport", "outdoor": "Sport", "culture": "Culture",
    "lifestyle": "Lifestyle", "cooking": "Lifestyle", "travel": "Lifestyle", "relax": "Lifestyle",
    "shop": "Shopping",
}
REGION = {"AFR": "Africa", "AMER": "Americas", "ASIA": "Asia", "EUR": "Europe", "OCE": "Oceania"}
TWO = set("co com org net gov gob edu ac or go ne tv gouv nic in".split())


def get(repo, path):
    if CACHE:
        local = os.path.join(CACHE, path.replace("data/", ""))
        return open(local, encoding="utf8").read() if os.path.exists(local) else ""
    try:
        return urllib.request.urlopen(f"{RAW}{repo}/master/{path}", timeout=60).read().decode("utf8")
    except Exception:
        return ""


def table(name):
    rows = list(csv.DictReader(io.StringIO(get("database", f"data/{name}.csv"))))
    if not rows:
        sys.exit(f"could not load {name}.csv")
    return rows


def root(host):
    p = (host or "").lower().split(".")
    if len(p) >= 3 and p[-2] in TWO and len(p[-1]) == 2:
        return ".".join(p[-3:])
    return ".".join(p[-2:])


def source(url, ch):
    host = urlparse(url).hostname or ""
    site = urlparse(ch["website"]).hostname or ""
    for part, prefix in HAND.items():
        if part in host and ch["id"].startswith(prefix):
            return "hand"
    if not site or re.fullmatch(r"[\d.]+", host):
        return None
    brand = root(site).split(".")[0]
    if brand in STOP:
        return None
    if root(host) == root(site):
        return "own"
    plain = re.sub(r"[^a-z0-9]", "", brand)
    if root(host) in CDN and len(plain) >= 3:
        label = re.sub(r"[^a-z0-9]", "", host[: -len(root(host)) - 1])
        if label.startswith(plain) or (len(plain) >= 4 and plain in label):
            return "cdn"
    return None


def playlist(text):
    info = None
    for line in text.splitlines():
        line = line.strip()
        if line.startswith("#EXTINF"):
            m = re.search(r'tvg-id="([^"]*)"', line)
            info = [m.group(1) if m else "", line.split('",', 1)[-1], "http-user-agent" in line or "http-referrer" in line]
        elif line.startswith("#EXTVLCOPT") and info:
            info[2] = True
        elif line and not line.startswith("#") and info:
            yield (*info, line)
            info = None


def main():
    channels = {r["id"]: r for r in table("channels")}
    feeds, main_feed = {}, {}
    for f in table("feeds"):
        feeds[f["channel"], f["id"]] = f
        if f["is_main"] == "TRUE" or f["channel"] not in main_feed:
            main_feed[f["channel"]] = f
    zones = collections.defaultdict(collections.Counter)
    for f in feeds.values():
        ch, z = channels.get(f["channel"]), f["timezones"].split(";")
        if ch and len(z) == 1 and z[0]:
            zones[ch["country"]][z[0]] += 1
    home = {c: z.most_common(1)[0][0] for c, z in zones.items()}
    region = {"HK": "Asia", "MO": "Asia", "TW": "Asia", "BQ": "Americas"}
    for r in table("regions"):
        if r["code"] in REGION:
            region.update({c: REGION[r["code"]] for c in r["countries"].split(";")})
    blocked = {r["channel"] for r in table("blocklist")}
    lang_name = {r["code"]: r["name"] for r in table("languages")}
    countries = {r["code"]: r for r in table("countries")}
    codes = [c.lower() for c in countries]
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        texts = list(pool.map(lambda c: get("iptv", f"streams/{c}.m3u"), codes))

    seen, groups = 0, collections.OrderedDict()
    for text in texts:
        for tvg, title, headers, url in playlist(text):
            seen += 1
            cid, _, fid = tvg.partition("@")
            ch = channels.get(cid)
            if not ch or cid in blocked or ch["is_nsfw"] == "TRUE" or ch["closed"] or "xxx" in ch["categories"]:
                continue
            if headers or not url.startswith("https://"):
                continue
            if re.search(r"[?&][^=]*(token|hdnts|exp|hmac|sig|auth|key)[^=]*=", url, re.I):
                continue
            if PARTNER.search(url.split("?")[0]):
                continue
            how = source(url, ch)
            if not how:
                continue
            feed = feeds.get((cid, fid)) or main_feed.get(cid) or {}
            langs = LANG_FIX.get(cid) or tuple(x for x in feed.get("languages", "").split(";") if x)
            q = re.search(r"\((\d{3,4})[pi]\)", title)
            item = [url, int(q.group(1)) if q else 0, 1 if "Geo-blocked" in title else 0, how]
            g = groups.setdefault((cid, langs), dict(ch=ch, feed=feed, s=[]))
            if url not in [x[0] for x in g["s"]]:
                g["s"].append(item)

    # Official YouTube live streams, listed by hand in youtube.json
    here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "youtube.json")
    for y in json.load(open(here, encoding="utf8")) if os.path.exists(here) else []:
        ch = dict(channels.get(y["id"]) or dict(id=y["id"], country=y.get("c", "IN"), categories=y.get("g", "news")),
                  name=y["n"], website=y.get("w", ""))
        old = [k for k in groups if k[0] == y["id"]]
        key = old[0] if old else (y["id"], tuple(y["l"]))
        g = groups.setdefault(key, dict(ch=ch, feed={"timezones": y["z"]} if "z" in y else main_feed.get(y["id"]) or {"timezones": "Asia/Kolkata"}, s=[]))
        g["s"].append([f"yt:{y['yt']}|{y['who']}|{y.get('first', 'list')}", 0, 0, "youtube"])

    many = collections.Counter(cid for cid, _ in groups)
    out = []
    for (cid, langs), g in groups.items():
        ch, tzs = g["ch"], (g["feed"].get("timezones") or "").split(";")
        # feeds that reach the whole world list every time zone: use the home clock
        tz = tzs[0] if tzs[0] and len(tzs) <= 3 else home.get(ch["country"], tzs[0] or "UTC")
        genres = list(dict.fromkeys(GENRE.get(c, "General") for c in ch["categories"].split(";") if c)) or ["General"]
        if len(genres) > 1 and "General" in genres:
            genres.remove("General")
        name = ch["name"]
        if many[cid] > 1 and langs:
            label = lang_name.get(langs[0], langs[0]).split(" (")[0]
            if label.lower() not in name.lower():
                name += " " + label
        streams = sorted(g["s"], key=lambda s: (s[2], s[0].startswith("yt:"), -min(s[1], 1080)))
        streams = [s for s in streams if s[3] != "youtube"][:5] + [s for s in streams if s[3] == "youtube"]
        streams.sort(key=lambda s: s[2])
        out.append(dict(
            id=cid if many[cid] == 1 else f"{cid}~{'-'.join(langs)}",
            n=name, c="GB" if ch["country"] == "UK" else ch["country"], l=list(langs), g=genres, z=tz,
            w=ch["website"], s=[s[:3] for s in streams], v=streams[0][3]))
    out.sort(key=lambda r: r["n"].casefold())
    used_l = {l for r in out for l in r["l"]}
    used_c = {r["c"] for r in out}
    cc = {("GB" if k == "UK" else k): v["name"] for k, v in countries.items()}
    head = dict(meta=1, seen=seen, kept=len(out), checked=None,
                langs={l: lang_name.get(l, l).split(" (")[0] for l in sorted(used_l)},
                countries={c: [cc.get(c, c), region.get("UK" if c == "GB" else c, "Other")] for c in sorted(used_c)})
    with open(OUT, "w", encoding="utf8") as fh:
        fh.write("[\n" + ",\n".join(json.dumps(r, ensure_ascii=False, separators=(",", ":")) for r in [head] + out) + "\n]\n")
    print(f"{seen} listed, {len(out)} kept, {len(used_c)} countries, {len(used_l)} languages")


main()
