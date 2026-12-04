# TAMAD — Zero-Cost, Local-Only Document Scanner & PDF Studio

TAMAD is a strictly zero-cost (`₱0` / `$0`), offline-first Android and iOS document scanner, PDF studio, and local OCR workspace built with Flutter. Every scan, image enhancement, OCR pass, signature, PDF operation, and backup runs strictly on your device — with **no ads, subscriptions, accounts, cloud sync, telemetry, or forced watermarks**.

## Download TAMAD v2.0.0

Tap the download for your device below. GitHub's **Code → Download ZIP** contains source code, not an installable app.

| Device | Direct Download | Minimum OS |
| --- | --- | --- |
| Modern Android phones (OPPO A96 and other ARM64 phones) | [Download smaller Android app (`TAMAD-v2.0.0-arm64.apk`)](https://github.com/teng08/TAMAD/releases/download/v2.0.0/TAMAD-v2.0.0-arm64.apk) | Android 7.0+ (API 24+) |
| Other / universal Android phones | [Download universal Android app (`TAMAD-v2.0.0-android.apk`)](https://github.com/teng08/TAMAD/releases/download/v2.0.0/TAMAD-v2.0.0-android.apk) | Android 7.0+ (API 24+) |
| iPhone & iPad | [Download unsigned iOS `.ipa` (`TAMAD-v2.0.0-ios-unsigned.ipa`)](https://github.com/teng08/TAMAD/releases/download/v2.0.0/TAMAD-v2.0.0-ios-unsigned.ipa) ([install guide](docs/ios-install-guide.md)) | iOS / iPadOS 15.0+ |

Checksums (`SHA256SUMS.txt`) and full release notes are on [GitHub Releases (`v2.0.0`)](https://github.com/teng08/TAMAD/releases/tag/v2.0.0).

> **Important:** Back up your documents before uninstalling or switching signing certificates, because uninstalling removes TAMAD's private local files. On Android, open the downloaded `.apk` from Downloads and follow Android's install prompt. If you previously installed a locally-signed `v1.2.8` preview and Android reports a package conflict, export/back up your files and uninstall `v1.2.8` before installing `v2.0.0`.

## What Works in v2.0.0 (100% Local & Offline)

- **Smart Capture & Scan Modes:**
  - Android: Local CameraX multi-page capture with flash/torch toggle, camera switch, zoom presets, live capture-mode guides (`Document`, `Batch`, `ID Card`, `Book`, `Receipt`, `Whiteboard`, `Photo`), thumbnail preview, undo, and automatic temp cleanup.
  - iOS: Native Swift `VisionKit` (`VNDocumentCameraViewController`) document scanner supporting both iPhone and iPad.
  - Multi-photo gallery import and local PDF/JPG/PNG file import on both platforms.
- **4-Corner Perspective Crop & Non-Destructive Enhancement Studio:**
  - Real Sobel document edge auto-detection, convex 4-corner manual adjustment with live zoomed magnifier loupe, and 3×3 projective homography warp.
  - 10 algorithmic enhancement presets (`Original`, `Auto Enhance`, `Document HD`, `Magic Color`, `Clean Paper`, `Low Light`, `Receipt`, `Whiteboard`, `Grayscale`, `Black & White`), manual tuning sliders, Before/After split slider, Scan Quality Inspector (blur/exposure warnings), apply-to-all-pages, and full untouched capture restore (`.raw`).
  - Book 2-page spread splitter, 90° rotation, page reordering, page append, page duplicate, and page delete.
- **PDF Studio & Document Creation:**
  - Paper sizes including **A4**, **US Letter / Short Bond (8.5×11")**, **Philippine Long Bond / Folio (8.5×13")**, **US Legal (8.5×14")**, **A3**, and **A5**.
  - Auto/Portrait/Landscape orientation, custom margins, page numbers, headers/footers, voluntary custom watermarks (never forced), and embedded invisible searchable OCR text layer.
  - Real local **Compress PDF** (actual before/after byte sizes), **Merge PDFs**, **Split / Extract Pages**, **Text to PDF**, and **Convert Imported PDF to Editable Pages** via native Android `PdfRenderer` and iOS `PDFKit`.
  - Visual **Signature Pad & Stamp Overlay** (clearly disclosed as visual markings, not CA cryptographic certificates).
- **On-Device OCR & Local Conversions:**
  - Android: Bundled offline English Tesseract OCR (`eng.traineddata`, EXIF-orientation corrected).
  - iOS: Native on-device Apple `Vision` (`VNRecognizeTextRequest`).
  - Full editable **OCR Studio** with Copy All, searchable PDF re-embedding, local **TXT / DOCX / CSV** export, heuristic **Receipt Parser** (flags uncertain fields), and **Business Card → vCard (`.vcf`)** exporter.
- **ID Card, ID Photo & Image Layout Tools:**
  - Actual-size ISO ID-1 Front + Back **ID Card 1-Page Printable Sheet**.
  - Actual-size multi-copy **ID Photo Print Sheet** (`1×1"`, `2×2"`, `35×45 mm`).
  - Multi-image **Grid Collage** and **Long Vertical Image Stitcher**.
- **Library, Search, Privacy & Local Backup:**
  - Local SQLite + FTS5 full-text search across document names, folders, tags, and recognized OCR text (punctuation-safe).
  - Folders, tags, favorites, list/grid views, sorting, Trash & recovery, global Quick Command Palette (`Ctrl+K` / Search button).
  - Optional local 4–6 digit PIN lock (salted SHA-256), local storage usage inspector, temp cache cleaner, SHA-256 exact duplicate finder, and verified local **Backup / Restore `.zip`** with SHA-256 checksums and conflict resolution (`Skip` / `Keep Both` / `Replace`).
- **Adaptive Dark & Light UI:**
  - Semantic light & dark theme system (System / Dark / Light toggle), responsive Mobile `BottomAppBar` and Tablet `NavigationRail`, and reduced-motion support.

## Honest Scope & Documentation

See:
- [Zero-Cost & Local-Only Dependency Register](docs/zero-cost-register.md)
- [Feature Verification Matrix & Honest Limitations](docs/feature-verification-matrix.md)
- [Offline Policy](docs/offline-policy.md)
- [iPhone & iPad Install Guide](docs/ios-install-guide.md)

Features requiring cloud services, paid SDKs, or unverified engines (cloud sync, hosted share links, remote AI/translation, cryptographic PDF password encryption, CA digital signatures) are deliberately omitted rather than shipped as non-functional buttons.

## Build & Verify Locally

Use Flutter 3.47.9+ (CI verifies on Flutter 3.50.1), JDK 17, and Android SDK 36:

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

On macOS with Xcode (iOS 15.0+):

```sh
flutter pub get
flutter analyze
flutter test
flutter build ios --release --no-codesign
```
