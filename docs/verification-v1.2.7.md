# TAMAD v1.2.7 verification

This report covers the [published Android downloads](https://github.com/teng08/TAMAD/releases/tag/v1.2.7) built from application source commit `44c97e0` and release check commit `0c7b89f` on 2026-12-04 (Asia/Manila). The code is merged into `main` at `d34c984`. GitHub reported the same file sizes and SHA-256 hashes as the local files, and the published downloads passed exact-asset checks.

## Android APKs

| File | Size | SHA-256 | Version code | ABI |
| --- | ---: | --- | ---: | --- |
| `TAMAD-v1.2.7-android.apk` | 88,524,417 bytes | `2D7E763BD41A4674B1CEBAB457496F61A10266C96F0F549418F347EFC847B84F` | 2010 | ARM64, ARMv7, x86_64 |
| `TAMAD-v1.2.7-arm64.apk` | 32,733,690 bytes | `6795B8E836CCE801CACFB080D024BFDB2027FED1B07D0DB673F78723CF571648` | 4010 | ARM64 |

Both packages have application ID `com.tamad.tamad`, version name `1.2.7`, minimum Android API 24, and target API 36. Android's `apksigner` verified their APK signatures. Their signer SHA-256 certificate fingerprint is `b72f2c39d2da994c448c22ffce8ae52419155e70c1b26621dceca2b0437755f5`, identical to the two published v1.2.6 APKs. Both version codes exceed the previous universal code 9 and ARM64 code 2009. The package declares camera and media permissions but no internet, network-state, microphone, or billing permission.

## Source and device checks

| Check | Result | Evidence |
| --- | --- | --- |
| Flutter analysis, unit/widget tests, Android release build, package audit, emulator install/launch, and offline OCR | Passed | [Android source run](https://github.com/teng08/TAMAD/actions/runs/47208645871) |
| Flutter analysis, unit/widget tests, unsigned iOS release and simulator builds, iPad simulator install/launch, and local OCR | Passed | [iOS source run](https://github.com/teng08/TAMAD/actions/runs/47208645868) |
| Exact published universal APK checksum, in-place upgrade from the public v1.2.6 APK, install, and launch | Passed on Android API 24, 30, 33, and 35 emulators | [Published APK installation run](https://github.com/teng08/TAMAD/actions/runs/47212625281) |
| Exact published ARM64 APK checksum, signature, package identity, minimum SDK, and ABI | Passed | [ARM64 package run](https://github.com/teng08/TAMAD/actions/runs/47212629907) |

The old v1.2.6 universal APK installed successfully, then the exact public v1.2.7 universal APK installed over it without uninstalling in all four emulator versions. This verifies package-signature and version-code upgrade compatibility in those environments. It does not prove that documents from every existing installation migrate correctly; the migration unit tests cover saved metadata and file preservation separately.

## Limits

- The Android downloads use the existing **test certificate**, suitable for direct APK previews but not a Play Store release key.
- The OPPO A96 and a physical iPad were not connected for testing. Emulator and simulator checks cannot guarantee behavior on every camera or Android variant.
- Android's new local camera path has multi-photo capture and manual crop; offline automatic edge detection and perspective correction are not yet implemented.
- The iOS build is unsigned. There is no installable iPad/iPhone download without an Apple signing team and distribution setup.
- Most features in the long-form CamScanner-equivalent specification remain unfinished. Local processing avoids TAMAD runtime service charges, but app distribution terms cannot be guaranteed free forever.
