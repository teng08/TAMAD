#!/usr/bin/env bash
set -euo pipefail

curl --fail --location --retry 3 \
  https://github.com/teng08/TAMAD/releases/download/v1.2.6/TAMAD-v1.2.6-android.apk \
  --output /tmp/TAMAD-v1.2.6-android.apk
adb install -r /tmp/TAMAD-v1.2.6-android.apk
adb install -r build/app/outputs/flutter-apk/app-release.apk
expected_version_code=$(awk -F '+' '/^version:/ {print $2}' pubspec.yaml)
adb shell dumpsys package com.tamad.tamad | grep -F "versionCode=$expected_version_code"
adb logcat -c
adb shell am start -n com.tamad.tamad/.MainActivity
sleep 15
adb logcat -d > app-startup.log

app_pid=$(adb shell pidof com.tamad.tamad | tr -d '\r' || true)
if [[ -z "$app_pid" ]]; then
  echo 'TAMAD exited during startup. Recent Android logs:'
  tail -n 250 app-startup.log
  exit 1
fi

adb logcat -d --pid="$app_pid" > app-process.log
if grep -E 'Unhandled Exception|E/flutter|FATAL EXCEPTION' app-process.log; then
  exit 1
fi

echo "TAMAD remained running after launch (PID $app_pid)."

# A debug integration test exercises the native OCR bridge with no device network.
adb shell svc wifi disable
adb shell svc data disable
flutter test integration_test/offline_ocr_test.dart -d emulator-5554
