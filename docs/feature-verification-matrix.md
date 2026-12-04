# TAMAD Feature Verification Matrix (Section 40)

Status legend: `Verified` (tested automatically in CI/local suite) · `Implemented` (code built & compiled; physical device test still recommended) · `Platform limited` · `Omitted under zero-cost policy`.

| Feature | Local Engine | Platforms | Offline | Status | Known Limitations |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Zero-cost offline policy & dependency guard | CI lockfile check + Android manifest removal | Android, iOS | Yes | Verified | Commercial store membership fees (Google Play $25, Apple Developer $99/yr) are external platform rules. |
| Semantic Dark/Light theme + System switcher | Flutter Material 3 (`TamadPalette`) | Android, iOS | Yes | Verified | Respects system reduced-motion (`disableAnimations`). |
| Animated layered document hero | Flutter `AnimationController` | Android, iOS | Yes | Verified | Automatically pauses when reduced motion is enabled. |
| Spring routes + shared document previews + processing motion | Flutter-native transitions and semantic overlay | Android, iOS | Yes | Verified | Route and processing motion bypassed when reduced motion is enabled. |
| Global Command Palette (`Ctrl+K` / Search icon) | Local in-memory filter | Android, iOS | Yes | Verified | Searches tools and active documents locally. |
| Android CameraX multi-page capture + modes + flash/zoom | `camera` (CameraX) | Android | Yes | Implemented | Physical camera testing recommended on target handset. |
| iOS native VisionKit scanner (`com.tamad.tamad/scanner`) | Apple `VNDocumentCameraViewController` | iOS 15+ | Yes | Implemented | Requires physical iPhone/iPad (simulators lack camera hardware). |
| Post-capture document boundary detection | Pure-Dart Sobel + quad detector (`TamadImageEngine`) | Android, iOS | Yes | Verified | Runs in the crop workflow; live-frame contour tracking and auto-shutter are not yet implemented. Manual 4-corner adjustment is always available. |
| 4-Corner Perspective Homography Crop + Magnifier Loupe | 3×3 projective homography + bilinear warp (`Isolate.run`) | Android, iOS | Yes | Verified | Untouched capture preserved in `.raw` for full reset. |
| 10-Preset Enhancement Studio + Sliders + Before/After | Integral-image shadow removal + adaptive threshold (`Isolate.run`) | Android, iOS | Yes | Verified | Presets apply to current page or all pages. |
| Smart Scan Quality Inspector | Laplacian variance blur + luminance + resolution check | Android, iOS | Yes | Verified | Heuristic guidance only; user remains in control. |
| Book 2-page spread split | Local center spine split (`Isolate.run`) | Android, iOS | Yes | Verified | Cylindrical 3D page-curve unwarping not yet implemented. |
| Comprehensive PDF Maker (A3/A4/A5/Letter/PH Long Bond 8.5×13"/Legal) | `pdf` (`Isolate.run`) | Android, iOS | Yes | Verified | Philippine Long Bond (`8.5×13 in`) explicitly separated from US Legal (`8.5×14 in`). |
| Searchable PDF embedded OCR text layer | `pdf` invisible selectable text layer + local OCR | Android, iOS | Yes | Verified | Uses built-in WinAnsi Latin encoding; full CJK/Arabic PDF font embedding planned if extra language packs are added. |
| PDF Merge, Split, Page Add/Delete/Duplicate/Reorder | Local page pipeline (`Isolate.run`) | Android, iOS | Yes | Verified | Imported PDFs can be converted locally to editable pages via Android `PdfRenderer` / iOS `PDFKit`. |
| PDF Compression Studio | Image downsampling + JPEG recompression (`Isolate.run`) | Android, iOS | Yes | Verified | Displays exact original vs. compressed byte counts. |
| Visual Electronic Signatures & Document Stamps | Local PNG Bezier pad + PDF overlay | Android, iOS | Yes | Verified | Visual signatures only; clearly not a cryptographic CA digital certificate. |
| Voluntary Custom Watermarks | `pdf` tiled/centered text overlay | Android, iOS | Yes | Verified | Never forced; blank by default. |
| On-device OCR Studio (Edit, Copy, TXT, DOCX, CSV) | Android EXIF-aware Tesseract (`eng`) / iOS Apple Vision + local OOXML `.docx` | Android, iOS | Yes | Verified | Android ships bundled English model (`eng.traineddata`); additional language packs not yet bundled. |
| Receipt Parser & Business Card `.vcf` Export | Local regex/heuristic parser + vCard 3.0 builder | Android, iOS | Yes | Verified | Flags uncertain fields for manual review. |
| ID Card 1-Page Sheet & ID Photo Print Sheet (1×1", 2×2", 35×45 mm) | `PdfStudioService` | Android, iOS | Yes | Verified | Verify official government photo rules before submission. |
| Collage & Long Vertical Image Stitcher | `TamadImageEngine` (`Isolate.run`) | Android, iOS | Yes | Verified | Exports to Library PDF or direct JPG share. |
| Document Library (Folders, Tags, Favorites, Sort, Grid/List, FTS5 Search, Trash) | Drift SQLite + FTS5 | Android, iOS | Yes | Verified | Punctuation-safe FTS5 query handling with fallback. |
| Local PIN Lock + Privacy Dashboard + SHA-256 Duplicates + Local ZIP Backup/Restore | `crypto` + `archive` | Android, iOS | Yes | Verified | Manual local backup archive (not cloud sync). |
| PDF Password Encryption / True Redaction / Remote Translation / Cloud Sync / Local LLM | — | — | — | Omitted under zero-cost policy | Omitted rather than shipping fake controls or paid/cloud SDKs. |
