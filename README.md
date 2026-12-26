# channelhop

Live TV from around the world, browsed by genre, country, language or the time of day where the station is.

- `index.html`, `app.css`, `app.js`: the app. No build step and no server.
- `globe.js`: the day and night globe, one WebGL shader lit from the sun's real position.
- `idents.js`: draws a station card for every channel. The pattern belongs to the genre, the colours and lettering to the channel.
- `world.json`: land outlines (Natural Earth, public domain, no national borders), city positions and native language names, made by `tools/build_world.mjs`.
- `channels.json` is the catalogue: a header record, then one channel per line.
- `youtube.json`: official YouTube live streams that are in the catalogue.
- `guide.json`: what's on now and next, made each night by `tools/build_guide.py` from the open TV guides listed by the iptv-org EPG project. A guide is matched by channel id only, so a channel shows no listing rather than a wrong one.
- `tube.js`: plays those in YouTube's own player and finds the stream that is live now.
- `check.html`: plays every YouTube stream in turn and reports which work. Run it on a phone or home computer, as YouTube refuses servers.
- `mobile/`: the Android app. See its README.
- `tube.html`: the page the Android app plays YouTube channels through.
- `scan.js`: the channel scan. It checks every channel from the viewer's own device, since a station may open in one country and not another.
- `tools/build_catalogue.py` makes the catalogue from the open iptv-org database. It marks each stream as the broadcaster's own or borrowed (a free-TV-service feed or someone else's copy). Borrowed streams are kept while `BORROWED = True`; set it to False to keep only the broadcaster's own.
- `tools/check_streams.py` follows each stream down to a piece of video and records whether a browser can play it.
- Casting: in Chrome the player sends the station's own stream to a Chromecast or Google TV, where Google's own player plays it; Safari offers AirPlay. YouTube channels can't be sent from here, so the player points to the YouTube app instead.
- `tools/single_file.py` packs everything into one `channelhop.html`.
- `.github/workflows/refresh.yml` rebuilds, tests and publishes to GitHub Pages every night.

Setup: push to `main`, then set Settings > Pages > Source to GitHub Actions.

channelhop hosts no video. Each picture comes from the broadcaster's server or, while borrowed streams are on, from another provider's copy, and channel names belong to their owners. To remove a channel, delete its record or add its id to the blocklist check in `build_catalogue.py`.
