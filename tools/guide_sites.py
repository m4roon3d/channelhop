#!/usr/bin/env python3
"""Picks which open TV guide sources to read for the channels in channels.json.

The iptv-org EPG project keeps a grabber for each TV guide site it lists (sites/<site>/),
with a channels.xml file that ties the site's own channel ids to iptv-org channel ids.
This writes those files back out holding only the channels channelhop carries, so a
nightly grab asks each site for what's needed and nothing more.

A guide is tied to a channel in two ways, and only these two:
  1. by iptv-org id, as the site's channels.xml gives it (the same rule as before), or
  2. when the site gives no id: by the exact channel name, after dropping case, spaces,
     punctuation and a trailing HD, SD or 4K, among channels of the site's own country,
     and only when that name fits exactly one channel iptv-org lists there, under its name or one of
     the other names iptv-org lists for it. A name that fits two channels is left out,
     and so are very short names.
So a channel shows no listing rather than someone else's.

Usage: guide_sites.py EPG_CLONE CHANNELS_CSV [channels.json] [OUTDIR] [SHARDS]
Writes OUTDIR/shard-N.channels.xml and OUTDIR/plan.json (who comes from where)."""
import collections, csv, glob, html, json, os, re, sys

EPG = sys.argv[1]
CSV = sys.argv[2]
CAT = sys.argv[3] if len(sys.argv) > 3 else "channels.json"
OUT = sys.argv[4] if len(sys.argv) > 4 else "guide-plan"
SHARDS = int(sys.argv[5]) if len(sys.argv) > 5 else 6
PER_CHANNEL = {"IN": 4}  # sources asked for each channel, so one that fails has a stand-in
PER_CHANNEL_ELSE = 2
# Sites that answer for a whole country, tried first for its channels, the most reliable first
FIRST = {"IN": ["airtelxstream.in", "dishtv.in", "tataplay.com", "zee5.com"]}
SITE_COUNTRY = {"tataplay.com": "IN", "airtelxstream.in": "IN", "dishtv.in": "IN", "jiotv.com": "IN", "zee5.com": "IN"}
# Sites known to give wrong schedules, or nothing to the nightly run: JioTV answers only inside India
SKIP_SITES = {"jiotv.com"}
# Sites that turn away quick runs of requests get a shard of their own, asked one request at a time
GENTLE = {"tataplay.com": "--maxConnections=1 --delay=1000"}
QUICK = "--maxConnections=6"


def norm(name):
    n = html.unescape(name).casefold()
    n = re.sub(r"\((hd|sd|4k|uhd)\)", " ", n)
    n = re.sub(r"[\s\W_]+(hd|sd|4k|uhd|fhd)$", "", n.strip())
    return re.sub(r"[\W_]+", "", n)


def main():
    cat = json.load(open(CAT, encoding="utf8"))[1:]
    ours = {}  # base id -> country
    for c in cat:
        if c.get("own") or not c["s"]:
            continue
        ours[c["id"].partition("~")[0]] = c["c"]
    # Every name iptv-org knows in each country, so a name shared with a channel we
    # don't carry also counts as shared
    names = collections.defaultdict(set)
    for c in cat:
        base = c["id"].partition("~")[0]
        if base in ours and len(norm(c["n"])) >= 4:
            names[(ours[base], norm(c["n"]))].add(base)
    try:
        for r in csv.DictReader(open(CSV, encoding="utf8")):
            cc = "GB" if r["country"] == "UK" else r["country"]
            # Short names like NTV are too easily someone else's, more so as other names
            for n, least in [(r["name"], 4)] + [(a, 6) for a in r["alt_names"].split(";")]:
                if len(norm(n)) >= least:
                    names[(cc, norm(n))].add(r["id"])
    except FileNotFoundError:
        print("no channels.csv, so names come from channels.json alone")

    status = {}
    for m in re.finditer(r'href="sites/([^"]+)">[^<]*</a></td><td[^>]*>\d+</td><td[^>]*>([^<]*)<', open(os.path.join(EPG, "SITES.md"), encoding="utf8").read()):
        status[m[1]] = m[2].strip()

    offers = collections.defaultdict(list)  # base id -> [(site, line, by)]
    for f in sorted(glob.glob(os.path.join(EPG, "sites", "*", "*.channels.xml"))):
        site = f.split(os.sep)[-2]
        if site in SKIP_SITES or "🟢" not in status.get(site, ""):
            continue
        rows = re.findall(r'(<channel\s[^>]*?>)([^<]*)</channel>', open(f, encoding="utf8", errors="ignore").read())
        given = [re.search(r'xmltv_id="([^"]*)"', a)[1].partition("@")[0] for a, _ in rows]
        tlds = collections.Counter(x.rsplit(".", 1)[-1].upper() for x in given if "." in x)
        top = tlds.most_common(1)
        file_cc = SITE_COUNTRY.get(site) or (top[0][0] if top and top[0][1] >= 0.85 * sum(tlds.values()) and sum(tlds.values()) >= 5 else "")
        seen_here = set()
        for (attrs, name), xid in zip(rows, given):
            by = "id"
            base = xid if xid in ours else None
            if not base and not xid and name.strip():
                cc = file_cc
                m = re.search(r'site_id="[^"/]+/([a-z]{2})#', attrs)
                if site == "i.mjh.nz" and m:
                    cc = m[1].upper()
                hits = names.get((cc, norm(name)), set()) if cc else set()
                if len(hits) == 1 and next(iter(hits)) in ours:
                    base, by = next(iter(hits)), "name"
            if not base or (base, site) in seen_here:
                continue
            seen_here.add((base, site))
            line = re.sub(r'xmltv_id="[^"]*"', f'xmltv_id="{base}"', attrs) + html.escape(html.unescape(name), quote=False) + "</channel>"
            offers[base].append((site, line, by))

    size = collections.Counter(s for v in offers.values() for s, _, _ in v)

    def rank(base, o):
        site, _, by = o
        first = FIRST.get(ours[base], [])
        return (by != "id", first.index(site) if site in first else len(first), -size[site], site)

    plan, picks = {}, collections.defaultdict(list)
    for base, v in offers.items():
        v = sorted(v, key=lambda o: rank(base, o))[: PER_CHANNEL.get(ours[base], PER_CHANNEL_ELSE)]
        plan[base] = [[s, by] for s, _, by in v]
        for s, line, _ in v:
            picks[s].append(line)

    # Even shards by request count; a site stays in one shard so its own limits hold
    gentle = [s for s in picks if s in GENTLE][: SHARDS - 1]
    quick = SHARDS - len(gentle)
    shards = [[] for _ in range(quick)] + [[s] for s in gentle]
    load = [0] * quick + [len(picks[s]) for s in gentle]
    for site in sorted((s for s in picks if s not in gentle), key=lambda s: -len(picks[s])):
        i = load.index(min(load[:quick]))
        shards[i].append(site)
        load[i] += len(picks[site])
    os.makedirs(OUT, exist_ok=True)
    for i, sites in enumerate(shards):
        with open(os.path.join(OUT, f"shard-{i}.args"), "w") as fh:
            fh.write(GENTLE.get(sites[0], QUICK) if i >= quick and sites else QUICK)
        with open(os.path.join(OUT, f"shard-{i}.channels.xml"), "w", encoding="utf8") as fh:
            fh.write('<?xml version="1.0" encoding="UTF-8"?>\n<channels>\n')
            for s in sites:
                for line in picks[s]:
                    fh.write("  " + line + "\n")
            fh.write("</channels>\n")
    by_cc = collections.Counter(ours[b] for b in plan)
    total = collections.Counter(ours.values())
    json.dump({"sites": {s: len(v) for s, v in sorted(picks.items(), key=lambda x: -len(x[1]))}, "channels": plan,
               "countries": {c: [by_cc[c], total[c]] for c in sorted(total, key=lambda c: -by_cc[c])}},
              open(os.path.join(OUT, "plan.json"), "w"), indent=0)
    named = sum(1 for v in plan.values() if v[0][1] == "name")
    print(f"{len(plan)} of {len(ours)} channels have a guide source ({named} matched by name), "
          f"India {by_cc['IN']} of {total['IN']}, {len(picks)} sites, shards of {load} requests a day")


main()
