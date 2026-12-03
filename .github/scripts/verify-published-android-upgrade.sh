#!/usr/bin/env bash
set -euo pipefail

curl --fail --location --retry 3 \
  https://github.com/teng08/TAMAD/releases/download/v1.2.6/TAMAD-v1.2.6-android.apk \
  --output previous.apk
adb install -r previous.apk
adb install -r tamad.apk
adb shell dumpsys package com.tamad.tamad | grep -F "versionName=${RELEASE_TAG#v}"
adb shell am start -n com.tamad.tamad/.MainActivity
sleep 15
adb shell pidof com.tamad.tamad
