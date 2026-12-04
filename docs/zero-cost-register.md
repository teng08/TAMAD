# TAMAD Zero-Cost & License Register (Section 2 Audit)

**Target mandatory software/service runtime cost:** ₱0 / $0 at any local usage volume for this audited version.
**Cloud / Telemetry / Billing / Ads:** None. Android `AndroidManifest.xml` explicitly removes `INTERNET`, `ACCESS_NETWORK_STATE`, and `RECORD_AUDIO` via `tools:node="remove"`.

This is a dependency and architecture audit, not a promise that third-party licensing, app-store rules, hardware, electricity, optional hosting, or internet-access costs can never change. Initial source builds may download free packages and toolchain artifacts from Pub, Maven/Gradle, GitHub, Google, or Apple; those downloads are not runtime services, but a fully offline rebuild requires the artifacts to be cached first.

## Direct Dependencies & Provenance

| Dependency | Version | License | Local Runtime Purpose | Network Required at Runtime? |
| :--- | :--- | :--- | :--- | :--- |
| `flutter` / `material_ui` | SDK 3.47+ / `^1.12.0` | BSD-3-Clause | Cross-platform Android & iOS UI framework | No |
| `flutter_riverpod` | `^3.4.3` | MIT | Local reactive state management | No |
| `drift` + `sqlite3` | `^2.35.4` | MIT / Public Domain | Private local SQLite library & FTS5 search index | No |
| `camera` | `^0.12.2` | BSD-3-Clause | Android CameraX local multi-page capture | No |
| `image` | `^4.12.0` | MIT | Pure-Dart projective homography, edge detection, shadow removal, filters, stitching, collage | No |
| `pdf` | `^3.13.1` | Apache-2.0 | Local PDF builder (paper sizes, searchable OCR layer, compression, signatures, stamps, watermarks, ID sheets) | No |
| `archive` | `^4.6.0` | MIT | Local ZIP exports, OOXML `.docx` generation, and local library backup archives | No |
| `crypto` | `^3.0.8` | BSD-3-Clause | SHA-256 checksums for backups, duplicate detection, and salted local PIN lock | No |
| `path_provider` / `path` | `^2.1.6` / `^1.9.1` | BSD-3-Clause | App-private local file paths | No |
| `shared_preferences` | `^2.5.6` | BSD-3-Clause | Local preferences (theme, default paper size, PIN hash, saved signatures) | No |
| `share_plus` | `^13.3.1` | BSD-3-Clause | Native OS Share Sheet (no hosted share links) | No |
| `open_filex` | `^5.0.0` | BSD-3-Clause | Open exported PDFs with user's installed viewer | No |
| `image_picker` / `file_picker` | `^1.2.4` / `^13.3.2` | BSD-3-Clause / MIT | Import photos, PDFs, and local backup `.zip` files from device | No |
| `intl` / `uuid` | `^0.20.3` / `^4.6.0` | BSD-3-Clause / MIT | Date formatting and unique local document IDs | No |
| `cz.adaptech.tesseract4android` | `4.8.0` | Apache-2.0 | Bundled on-device Android OCR (`assets/tessdata/eng.traineddata`) | No |
| Apple `VisionKit` / `Vision` / `PDFKit` | iOS 15+ SDK | Apple OS Built-in | Native iOS document camera, OCR, and PDF page renderer | No |
| Android `PdfRenderer` / `ExifInterface` | Android API 24+ | Android OS Built-in | Native Android PDF page renderer and EXIF orientation correction | No |

## Explicitly Excluded Paid / Cloud Integrations
- No Firebase, Supabase, ML Kit cloud/downloadable SDKs, Google Mobile Ads, RevenueCat, Stripe, in-app purchases, analytics/Sentry/Mixpanel, remote AI/OCR/translation APIs, hosted Office conversion APIs, fax APIs, or paid CA digital signing services.
- CI check in `.github/workflows/ios-verify.yml` and `.github/workflows/android-verify.yml` actively fails any build if prohibited cloud/billing/telemetry packages appear in `pubspec.lock`.
