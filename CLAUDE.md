# channelhop

World live TV web app. Plain HTML, CSS and JavaScript, no build step. See README.md for what each file does.

- The name is always lowercase: channelhop.
- Streams the broadcaster serves itself come first. Borrowed streams (free-TV-service feeds and other people's copies) are also kept while `BORROWED = True` in `tools/build_catalogue.py`; set it to False, or the env var `CHANNELHOP_BORROWED=0`, to go back to broadcaster-only, for example before a public release. Copies of paid channels and pirate hosts are never kept. The rules are in that file.
- Station cards are drawn in `idents.js`. Don't add broadcaster logos.
- Don't route streams through a VPN, proxy or relay. A station's country limits are its own to set.
- The globe shows land only, no national borders.
- Keep the `duskline:` storage fallbacks in `app.js`; earlier presets load through them.
- The TV guide only ties listings to a channel by iptv-org id or an exact, unique name in the same country (`tools/guide_sites.py`). A channel with no listing beats one with someone else's.

## Android app
In `mobile/` (Flutter). It follows the same rules as the site: the same channel list, drawn cards, no VPN or relay, land-only globe.
- `idents.dart`, `globe.dart` and `state.dart` mirror `idents.js`, `globe.js` and `app.js`. Change both sides together.
- Keep the OpenGL setting in the manifest and `debugForceSurfaceProducerGlTextures` in `MainActivity.kt` as a pair.
- GitHub Actions checks, tests and builds it. Pushing to a branch called `android` also runs it on an emulator and leaves the pictures and logs on the `ci-build` and `ci-device` branches.
- Pushing changes under `mobile/` to main publishes a new APK as a release.
- One APK serves phones and Android TV or Fire TV. On a TV (`app.tv`) Live is the full picture, driven by `TvRemote` in `ui/shell.dart`. Keep everything tappable focusable with a visible ring (`Press`, InkWell), since a remote can reach nothing else.

## Ship
target: github-pages
merge: direct-to-main
checks: python3 -m py_compile tools/*.py && for f in app.js idents.js globe.js tube.js scan.js; do node --check $f; done && python3 tools/single_file.py channelhop.html
