#!/usr/bin/env bash
# Uses the built app on an emulator the way a person would, and keeps pictures and what Android reports.
set -u
PKG=io.github.m4roon3d.channelhop
O=/tmp/ci; mkdir -p $O
shot() { adb exec-out screencap -p > "$O/$1.png"; echo "shot $1"; }
watch() { adb shell am start -W -a android.intent.action.VIEW -d "channelhop://watch/$1" $PKG > /dev/null; }
report() {
  { echo "== $1"
    adb shell dumpsys media_session | grep -A22 "$PKG" | grep -E "active=|state=|description=|metadata" | head -6
    adb shell dumpsys activity services $PKG | grep -E "isForeground|ServiceRecord" | head -4
    adb shell dumpsys activity activities | grep -iE "mPictureInPicture|windowingMode=pinned|topResumedActivity" | head -4
    adb shell dumpsys audio | grep -E "$PKG|state:started" | head -4; } >> $O/report.txt 2>&1
}
adb logcat -c
adb shell dumpsys media.player | grep -E "decoder" | grep -iE "avc|h264" | head -4 > $O/report.txt
adb logcat -v time > $O/logcat_all.txt 2>&1 &
adb install -r channelhop-android.apk
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS
adb shell am start -W -n $PKG/.MainActivity
sleep 20
# The emulator's own launcher often hangs on these machines and leaves a dialog on top
for _ in 1 2 3; do adb shell uiautomator dump /sdcard/u.xml > /dev/null 2>&1; b=$(adb shell cat /sdcard/u.xml | grep -o 'text="Wait"[^>]*bounds="[^"]*"' | grep -o '\[[0-9,]*\]' | head -1 | tr -d '[]' | tr ',' ' '); [ -z "$b" ] && break; set -- $b; adb shell input tap $(($1 + 60)) $(($2 + 40)); sleep 2; done
shot 1-home
adb shell input swipe 540 1900 540 500 400; sleep 2; shot 2-rails
sleep 25; shot 3-live-pictures
watch "France24.fr~eng"; sleep 14; shot 4-live; report "watching"
sleep 6; shot 5-live-later
adb shell input keyevent KEYCODE_HOME; sleep 5; shot 6-small-window; report "left the app"
adb shell am start -W -n $PKG/.MainActivity > /dev/null; sleep 4; shot 7-back; report "back again"
watch "DW.de~eng"; sleep 12; shot 8-second-channel
adb shell input keyevent KEYCODE_SLEEP; sleep 8; report "screen off"
adb shell input keyevent KEYCODE_WAKEUP; sleep 2; shot 9-lock-screen; adb shell wm dismiss-keyguard; sleep 3
adb shell cmd media_session dispatch pause; sleep 3; report "paused from outside"
adb shell cmd media_session dispatch next; sleep 14; shot 10-hopped; report "next from outside"
# Swipes on the picture. The screen is 1080 by 2400, the picture from about 130 to 740.
watch "DW.de~eng"; sleep 12
adb shell input swipe 800 420 250 430 200; sleep 11; shot 11-swiped-left; report "swiped left"
(adb shell input swipe 540 300 545 1500 2600 &) ; sleep 1.5; shot 12-pulling; sleep 4; shot 13-mini; report "swiped down"
adb shell input tap 540 2010; sleep 3; shot 14-opened
adb shell input swipe 540 600 540 250 150; sleep 5; shot 15-full; adb shell input swipe 1200 300 1200 900 200; sleep 5; shot 16-left-full
watch "TV9Kannada.in"; sleep 9; shot 17-youtube; (adb shell input swipe 540 300 545 1500 2600 &) ; sleep 1.5; shot 18-youtube-pulling; sleep 4; shot 19-youtube-mini; adb shell input tap 300 1520; sleep 3; shot 20-youtube-opened
adb shell am start -W -n $PKG/.MainActivity > /dev/null
adb shell settings put system accelerometer_rotation 0; watch "DW.de~eng"; sleep 12; adb shell settings put system user_rotation 1; sleep 6; shot 21-on-its-side
grep -E "flutter |[Ii]mpeller|AndroidRuntime|FATAL|ExoPlayerImplInternal|$PKG" $O/logcat_all.txt | grep -v "GetInputBuffer" | tail -400 > $O/logcat.txt; rm -f $O/logcat_all.txt
adb shell dumpsys meminfo $PKG | grep -E "TOTAL|Graphics" >> $O/report.txt
exit 0
