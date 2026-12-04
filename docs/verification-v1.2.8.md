# TAMAD v1.2.8 UI preview verification

The [UI redesign in pull request #2](https://github.com/teng08/TAMAD/pull/2) adds a prominent center Scan action, a focused home camera card, compact navigation, and clearer Library search and empty states. The [iPad simulator screenshot](verification-assets/ipad-ui-v1.2.8.png) shows the built interface.

## Checks

| Check | Result |
| --- | --- |
| Flutter analysis and 19 tests, including 320 × 640 phone and 744 × 1133 iPad layouts | Passed |
| [Android source build, package audit, emulator launch, and offline OCR](https://github.com/teng08/TAMAD/actions/runs/47243799570) | Passed |
| [iOS release/simulator build, iPad launch, and OCR](https://github.com/teng08/TAMAD/actions/runs/47243799541) | Passed; unsigned |
| [Exact published universal APK upgrade, install, and launch](https://github.com/teng08/TAMAD/actions/runs/47248016412) | Passed on Android 7, 11, 13, and 15 emulators |
| [Exact published ARM64 APK checksum, signature, and package audit](https://github.com/teng08/TAMAD/actions/runs/47248019647) | Passed |

## Android APKs

| File | Size | SHA-256 | Version code | ABI |
| --- | ---: | --- | ---: | --- |
| `TAMAD-v1.2.8-android.apk` | 88,344,405 bytes | `B39016CBCCE28AE163B7EA7191F49AE2AFA0F424793B1A5FE38EDB8D38EBFF17` | 4011 | ARM64, ARMv7, x86_64 |
| `TAMAD-v1.2.8-arm64.apk` | 32,668,366 bytes | `2765D337A6E092F66D7F281E229D2CE0BABF13FA497F6FD235E853738DB47FD4` | 6011 | ARM64 |

Both packages use the same signing certificate as v1.2.7 (`b72f2c39d2da994c448c22ffce8ae52419155e70c1b26621dceca2b0437755f5`) and a higher version code than both v1.2.7 APKs. Android tools verified their signatures, package `com.tamad.tamad`, minimum API 24, and processor types. No internet, network-state, microphone, or billing permission was found.

The exact public universal v1.2.8 APK installed over the published v1.2.6 universal APK without uninstalling on all four emulator versions. This checks signature and version compatibility; it cannot prove every existing document migrates correctly on physical devices.

## Limits

- The Android packages use a test certificate for direct APK previews, not a Play Store release key.
- No physical OPPO A96 or iPad was tested. Emulator and simulator results do not guarantee behavior on every device.
- The iPad build is unsigned; there is no installable iOS download without Apple signing and distribution access.
- This release changes presentation and navigation. It does not add automatic offline edge detection or the other unfinished scanner tools.
