# channelhop

Live TV from around the world, browsed by genre, country, language or the time of day where the station is.

- `index.html`, `app.css`, `app.js`: the app. No build step and no server.
- `globe.js`: the day and night globe, one WebGL shader lit from the sun's real position.
- `idents.js`: draws a station card for every channel. The pattern belongs to the genre, the colours and lettering to the channel.
- `world.json`: land outlines (Natural Earth, public domain, no national borders), city positions and native language names, made by `tools/build_world.mjs`.
- `channels.json` is the catalogue: a header record, then one channel per line.
- `youtube.json`: official YouTube live streams that are in the catalogue.
- `series.json` and `shorts.json`: free web series (each a whole season in its maker's own YouTube playlist) and short films (each one video on its maker's channel), in Hindi, Tamil, Telugu, Malayalam and Kannada, listed by hand. `who` names the channels a title may come from; anything from another channel is skipped, and a title that comes from the wrong channel or won't play here stays off the shelves for a week. They fill the Shows tab, play in YouTube's own player (`Tube.series` and `Tube.film` in `tube.js`), and remember the episode and minute you got to.
- The TV guide. `.github/workflows/guide.yml` runs each night: `tools/guide_sites.py` picks, for each channel, the open TV guide sites that the iptv-org EPG project keeps grabbers for, the project's own grabber reads four days of listings from them, and `tools/build_guide.py` writes the result to the `guide-data` branch. A guide is tied to a channel by its iptv-org id, or by an exact name that fits only one channel in the same country, so a channel shows no listing rather than a wrong one. The site gets:
  - `guide/DAY/CC.json`: a UTC day of shows for one country, and `guide/DAY/CC.more.K.json` their descriptions, read only when a show is opened. `guide/index.json` says which days and countries there are.
  - `guide.json`: the next 14 hours, for now and next in the channel lists, cut afresh at each refresh by `tools/guide_now.py`.
- The guide page shows channels down and time across, a day at a time. A show opens to its description, Watch, and Remind me, which works while the site is open (the Android app reminds even when it's closed). Find a show searches the guide by title, and so does Browse.
- Topics: finer than genres, like Food, Travel or Cricket, made by `tools/topics.py` from iptv-org's categories and the channel's name.
- Multi-view plays up to four channels at once, one of them heard. Audio only keeps the sound and drops to the smallest stream. Kids mode shows only kids' channels until a 4-digit PIN turns it off.
- `tools/site_check.mjs`: goes through the site's pages in a browser and saves pictures (`.github/workflows/site-check.yml`, on pull requests).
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
