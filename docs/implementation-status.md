# TAMAD implementation status

The long-form CamScanner-equivalent specification is a phased target, not a description of the current release. TAMAD v1.2.6 remains the last published app download. A feature is ready only after its implementation and platform checks pass; neither a successful build nor a simulator launch proves every device behavior.

## Foundation work in progress

- Riverpod remains the app state manager. Document metadata now has a Drift/SQLite store and an FTS5 index for titles, tags, and recognized text. The Library search field reads that index.
- The first SQLite load migrates saved v1 preference metadata. It leaves existing PDF and image files at their current paths and retains the old preference data as a backup during migration.
- Automated tests cover migration, reopening the SQLite library, title/tag/OCR search updates, removal from search after deletion, and Library search UI behavior.
- Android release compilation and APK signature/package checks passed locally with Flutter 3.47.9. Both platform source-build workflows are set to Flutter 3.50.1 for the review gate.

## Work required before phase 1 is complete

- Feature-first extraction of the current app without changing document behavior.
- Persisted, non-destructive per-page edits and a migration for images already edited by older TAMAD versions.
- A shared native image-processing core with verified Android and iOS FFI bindings. No OpenCV bridge is present yet.
- Successful Android and iOS source-build CI runs on the same commit.

The later camera, editor, PDF tools, OCR expansion, conversion, sync, security, and distribution phases in the specification have not been implemented. In particular, the current app does not have real-time edge overlays, book dewarping, searchable OCR PDF layers, Office conversion, encrypted cloud sync, or a signed iOS install. Apple signing and a distribution account are still needed for a public iPhone/iPad download.
