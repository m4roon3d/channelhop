# channelhop for Android

The native app: Flutter, with the globe, station cards and guide drawn the same way as on the web.

What it does that the website can't:

- plays stations whose streams refuse to open inside websites
- keeps playing in a small window, or with the screen off, with lock-screen controls
- YouTube channels play through `tube.html` on the site, in YouTube's own player, and pause when you leave

`lib/state.dart` holds what plays here and your presets, `lib/watch.dart` is the player, `lib/idents.dart` and `lib/globe.dart` are ports of the files of the same name, and `lib/ui` is the screens.

## Build

GitHub Actions builds it ("Build Android APK") and publishes the APK as a release from `main`. To build at home, copy the data in first:

    cp ../channels.json ../world.json assets/
    flutter pub get && flutter run

## Signing

Without these four repository secrets each build is signed with a throwaway key, and updating means uninstalling first, which clears presets:
`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
