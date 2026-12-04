# TAMAD implementation status

The long-form CamScanner-equivalent specification is a phased target, not a description of the current release. TAMAD v1.2.8 is the published Android preview, with a refreshed Home, Library, and center Scan action. A feature is ready only after its implementation and platform checks pass; neither a successful build nor a simulator launch proves every device behavior.

## Foundation work in progress

- Riverpod remains the app state manager. Document metadata now has a Drift/SQLite store and an FTS5 index for titles, tags, and recognized text. The Library search field reads that index.
- The first SQLite load migrates saved v1 preference metadata. It leaves existing PDF and image files at their current paths and retains the old preference data as a backup during migration.
- Automated tests cover migration, reopening the SQLite library, title/tag/OCR search updates, removal from search after deletion, and Library search UI behavior.
- v1.2.7 replaces Android's downloadable Google Play services scanner with bundled CameraX capture for multi-page photos. Automatic edge detection and perspective correction are not yet restored in that offline path; users can crop pages manually.
- v1.2.7 replaces ML Kit OCR with bundled English Tesseract data on Android and Apple Vision on iOS. OCR quality and runtime behavior still need real-device verification.
- Android release compilation and APK signature/package checks passed locally with Flutter 3.47.9. Flutter 3.50.1 source-build workflows passed on both platforms at release check commit `0c7b89f`, including Android emulator and iPad simulator install, launch, and offline OCR image tests. The exact published universal APK also upgraded v1.2.6 on Android 7, 11, 13, and 15 emulators. See the [v1.2.7 verification report](verification-v1.2.7.md).

## Work required before phase 1 is complete

- Feature-first extraction of the current app without changing document behavior.
- Persisted, non-destructive per-page edits and a migration for images already edited by older TAMAD versions.
- A shared native image-processing core with verified Android and iOS FFI bindings. No OpenCV bridge is present yet.
- A private production Android release signing key; the v1.2.7 preview APKs use the same local test certificate as v1.2.6 and higher version codes so an existing compatible install can update without uninstalling.

The later camera, editor, PDF tools, OCR expansion, conversion, security, and distribution phases in the specification have not been implemented. In particular, the current app does not have real-time edge overlays, book dewarping, searchable OCR PDF layers, Office conversion, or a signed iOS install. Cloud sync and server share links have been removed from the plan under the zero-cost, offline-only requirement. Apple signing and a distribution account are still needed for a public iPhone/iPad download.

The older v1.2.6 app does not satisfy the strict offline/no-telemetry requirement: Android's Google Play services document scanner can download its module, and the ML Kit SDK can send performance and usage metrics. v1.2.7 removes those components; see the [offline policy](offline-policy.md) and [v1.2.7 verification report](verification-v1.2.7.md). No billing, in-app purchase, advertising, or paid API SDK is present in TAMAD's declared dependencies.
