# channelhop

World live TV web app. Plain HTML, CSS and JavaScript, no build step. See README.md for what each file does.

- The name is always lowercase: channelhop.
- Keep a stream only when the broadcaster serves it. The rules are in `tools/build_catalogue.py`.
- Station cards are drawn in `idents.js`. Don't add broadcaster logos.
- Don't route streams through a VPN, proxy or relay. A station's country limits are its own to set.
- The globe shows land only, no national borders.
- Keep the `duskline:` storage fallbacks in `app.js`; earlier presets load through them.

## Ship
target: github-pages
merge: direct-to-main
checks: python3 -m py_compile tools/*.py && for f in app.js idents.js globe.js tube.js scan.js; do node --check $f; done && python3 tools/single_file.py channelhop.html
