#!/usr/bin/env bash
# Takes screenshots of COUNTER DEV on the emulator, using its sample cards.
set -u
APP=com.leander.counter.dev
OUT=site/shots/raw
mkdir -p "$OUT"
adb install -r COUNTER-DEV-x64.apk
adb shell pm grant $APP android.permission.POST_NOTIFICATIONS || true
# clean status bar for product shots
adb shell settings put global sysui_demo_allowed 1
adb shell am broadcast -a com.android.systemui.demo -e command enter
adb shell am broadcast -a com.android.systemui.demo -e command clock -e hhmm 0941
adb shell am broadcast -a com.android.systemui.demo -e command battery -e level 100 -e plugged false
adb shell am broadcast -a com.android.systemui.demo -e command network -e wifi show -e level 4
adb shell am broadcast -a com.android.systemui.demo -e command notifications -e visible false

# battery saver on: COUNTER calms its animations, so the software GPU keeps up
adb shell settings put global low_power 1 || true
adb shell monkey -p $APP -c android.intent.category.LAUNCHER 1
sleep 14

shot() {
  sleep "${2:-4}"
  for try in 1 2 3; do
    timeout 25 adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null
    [ -s "$OUT/$1.png" ] && { echo "shot $1"; return; }
    echo "retry $1"; adb wait-for-device; sleep 3
  done
  rm -f "$OUT/$1.png"
}
open() { adb shell am start -a android.intent.action.VIEW -d "$1" $APP > /dev/null; }
back() { adb shell input keyevent 4; sleep 2; }

shot today 3
adb shell input swipe 540 1900 540 700 500; shot today2 2
open "counterdev://tab/1"; shot home 3
open "counterdev://tab/2"; shot tickets
open "counterdev://tab/3"; shot stats
open "counterdev://tab/4"; shot settings
open "counterdev://tab/1"; sleep 2
open "counterdev://card/demo-movie"; shot ticket 5
adb shell input swipe 540 1800 540 600 400; shot ticket2 2
back
open "counterdev://card/demo-nesto"; shot points 5
adb shell input swipe 540 1800 540 700 400; shot points2 2
back
open "counterdev://card/demo-starbucks"; shot stamps 5
adb shell input swipe 540 1800 540 600 400; shot stamps2 2
back
open "counterdev://card/demo-gym"; shot gym 5
adb shell input swipe 540 1800 540 700 400; shot gym2 2
back
open "counterdev://card/demo-concert"; shot concert 5
back
open "counterdev://card/demo-match"; shot match 5
adb shell input swipe 540 1800 540 700 400; shot match2 2
back
ls -la "$OUT"
