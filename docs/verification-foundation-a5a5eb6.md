# TAMAD offline foundation verification

Verified on 2026-12-04 (Asia/Manila) for source commit [`a5a5eb6`](https://github.com/teng08/TAMAD/commit/a5a5eb6b5fc1ff7b89d5529be0212cca76c03d5b) on the review branch. This is a development preview, not a claim of full CamScanner feature parity or physical-device compatibility.

## Results

| Check | Result | Evidence |
| --- | --- | --- |
| Flutter unit and widget tests, including PDF rename persistence and SQLite migration/search | Passed | [Android run](https://github.com/teng08/TAMAD/actions/runs/47197504609), [iOS run](https://github.com/teng08/TAMAD/actions/runs/47197504889) |
| Flutter static analysis | Passed | Same runs; local Flutter 3.47.9 reported no issues |
| Android release build and package audit | Passed | [Android run](https://github.com/teng08/TAMAD/actions/runs/47197504609) |
| Android API 33 emulator install, launch, and offline OCR of a generated image | Passed | Android run's install and launch step disables Wi-Fi and mobile data before OCR |
| iOS unsigned release and iPad simulator builds | Passed | [iOS run](https://github.com/teng08/TAMAD/actions/runs/47197504889) |
| iPad simulator install, launch, screenshot, and OCR of a generated image | Passed | iOS run; [home-screen screenshot](verification-assets/ipad-simulator.png) |

The locally built universal Android APK is at `build/app/outputs/flutter-apk/app-release.apk` (not committed to GitHub), 88,524,413 bytes, SHA-256 `58749CFFF0BC47945B3FE08851BFA950C8498FFE452EE940CAF7B0DD49BE931B`. Its v2 signature verifies. Package `com.tamad.tamad`, version `1.2.6` (code 9), minimum Android API 24, target API 36, and native libraries for ARM64, ARMv7, and x86_64 were confirmed with Android build tools. The bundled English Tesseract model is 4,113,088 bytes. The merged package declares camera and media permissions, with no internet, network-state, microphone, or billing permission.

## Release limits

- The APK is signed with Flutter's local **debug certificate**. A different build machine may use a different certificate, so installing it over an existing TAMAD build may fail. Do not publish it as an update until a stable private release key and version increment are configured. Do not uninstall an existing app without preserving its documents.
- No OPPO A96 or physical iPad was connected. Emulator and simulator results do not prove camera quality, performance, permissions, or installation on every device.
- The iOS build is unsigned and cannot be installed on a physical iPad from GitHub. Public iOS distribution needs Apple signing and a Developer Program team. The user has not provided one.
- Android's new offline camera path has multi-photo capture and manual page crop. Automatic edge detection/perspective correction is still pending there. The specification's advanced editing, dewarping, multilingual OCR, and conversion tools remain unfinished.
- The published v1.2.6 GitHub download still contains the earlier Google Play scanner and ML Kit packages; it does **not** meet the strict offline/no-telemetry policy. The verified offline changes are on [pull request #1](https://github.com/teng08/TAMAD/pull/1), not in that download.

The app source declares no billing, in-app purchase, ad, cloud-account, or analytics SDK. Document processing in this branch uses local SQLite, CameraX, bundled Tesseract on Android, and Apple Vision on iOS. This design has no TAMAD runtime service bill; it cannot guarantee that app distribution or third-party terms stay free forever.
