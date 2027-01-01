# channelhop for Android

The native app: Flutter, with the globe, station cards and guide drawn the same way as on the web.

What it does that the website can't:

- plays stations whose streams refuse to open inside websites
- keeps playing in a small window, or with the screen off, with lock-screen controls
- YouTube channels play through `tube.html` on the site, in YouTube's own player, and pause when you leave
- casts to a TV on the same Wi-Fi: a Chromecast or TV with Google Cast built in, through Google's own player there, or a smart TV that takes streams over DLNA (`lib/tv.dart`)
- shows what's on now and next from the site's `guide.json`, and the full guide (`lib/listings.dart`, `lib/ui/guide.dart`): several days of shows a country at a time, a show's description, and Find a show
- show reminders: an alarm a few minutes before the show posts a notification that opens the channel, and comes back after the phone restarts (`Reminders.kt`)
- multi-view (`lib/ui/multi.dart`), audio only (the stream's sound-only version, or its smallest), and kids mode behind a 4-digit PIN
- pull any page down for the newest channel list and listings
- a Shows tab (`lib/series.dart`, `lib/ui/series.dart`) with web series and short films from the site's `series.json` and `shorts.json`, in Hindi, Tamil, Telugu, Malayalam and Kannada, each playing through `tube.html` in YouTube's own player, carrying on from the episode and minute you left, and pausing when you leave the app
- My dial > Only show narrows every list to the languages and countries you pick
- runs on Android TV and Fire TV from the same APK. It shows in the TV's launcher with `res/drawable-xhdpi/banner.png`. Every card and button takes focus from the remote. In Live the picture fills the screen: up and down change channel, the centre button opens the channel's page and guide, and back leaves (`TvRemote` in `lib/ui/shell.dart`)

`lib/state.dart` holds what plays here and your presets, `lib/watch.dart` is the player, `lib/idents.dart` and `lib/globe.dart` are ports of the files of the same name, and `lib/ui` is the screens.

## Build

GitHub Actions builds it ("Build Android APK") and publishes the APK as a release from `main`. To build at home, copy the data in first:

    cp ../channels.json ../world.json ../series.json ../shorts.json assets/
    flutter pub get && flutter run

## Signing

Set the repository secrets `CHANNELHOP_KEYSTORE_B64` (the base64 of a PKCS12 key store whose key alias is `channelhop`) and `CHANNELHOP_KEY_PASSWORD` (its password, used for the store and the key). Then every APK from `main` is signed with the same key and installs over the one before, keeping presets.

Without them each build is signed with a throwaway key, and updating means uninstalling first, which clears presets. The release notes say which key signed it.

To make the key once, on a computer with Java:

    keytool -genkeypair -keystore channelhop.jks -storetype PKCS12 -alias channelhop -keyalg RSA -keysize 4096 -validity 36500 -dname "CN=channelhop"

Keep `channelhop.jks` and its password somewhere safe. A lost key means one more uninstall.
