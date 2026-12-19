#!/usr/bin/env bash
# Rulat în emulator: pentru fiecare limbă și ecran, pornește aplicația (build debug, mod demo) și face captura.
set -u
PKG=tf.trom.mindstorm
OUT=${1:-shots-raw}
mkdir -p "$OUT"
LANGS="${LANGS:-en ro fr it es pt de hu bg cs el hr mk pl ru sk sr uk tr sq hy eo la crh rmy rue yi}"
SHOTS="home new live session importance speaker export settings settings2 vault vaultnote vaultgraph vaultopts vaultcmd vaultview"
adb install -r -t app/build/outputs/apk/debug/app-debug.apk
# bară de stare curată
adb shell settings put global sysui_demo_allowed 1 || true
adb shell am broadcast -a com.android.systemui.demo -e command enter >/dev/null || true
adb shell am broadcast -a com.android.systemui.demo -e command clock -e hhmm 1000 >/dev/null || true
adb shell am broadcast -a com.android.systemui.demo -e command battery -e level 100 -e plugged false >/dev/null || true
adb shell am broadcast -a com.android.systemui.demo -e command network -e wifi show -e level 4 >/dev/null || true
adb shell am broadcast -a com.android.systemui.demo -e command notifications -e visible false >/dev/null || true
for l in $LANGS; do
  for s in $SHOTS; do
    adb shell am force-stop $PKG
    adb shell am start -W -n $PKG/.MainActivity --es shot "$s" --es lang "$l" >/dev/null
    sleep 4
    adb exec-out screencap -p > "$OUT/$l-$s.png"
  done
  echo "$l ok"
done
