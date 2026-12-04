# TAMAD v2.0 implementation status

TAMAD v2.0 is a working local-first Flutter document studio, not a UI-only prototype. The current source implements scanning, page editing, PDF creation and manipulation, offline OCR, local search, and backup without a mandatory server or paid runtime service.

## Verified in the current source

- Flutter static analysis passes with no findings.
- The local suite passes 34 widget, repository, imaging, PDF, OCR-export, responsive-layout, iOS container-relocation, migration, and backup tests.
- Compact 320×640 phones, 744×1133 tablets, 1024×768 landscape layouts, 1.3× text scaling, and reduced-motion processing states are covered by widget tests.
- Android release manifests remove internet, network-state, and audio permissions. Debug/profile internet access is retained only for Flutter development tooling.
- CI dependency guards reject known cloud, advertising, billing, telemetry, and commercial OCR packages.

## Implemented local features

- Android CameraX multi-page capture and iOS VisionKit scanning, with capture modes, camera switching, supported flash and zoom controls, gallery import, undo, and private temporary-file cleanup.
- Local document-boundary detection in the crop workflow, four-corner manual adjustment, projective perspective correction, and non-destructive raw-page recovery.
- Ten document enhancement presets, manual tuning, before/after comparison, quality warnings, rotation, page duplication, removal, reordering, and book-spread splitting.
- PDF creation with A3, A4, A5, Letter, Philippine Long Bond, and Legal layouts; merge, split, compression, page conversion, page numbering, headers/footers, voluntary watermarks, and searchable OCR layers.
- Visual signatures and stamps, Text PDF, ID-card sheets, ID-photo sheets, collage, and long-image stitching.
- Bundled English Tesseract OCR on Android and Apple Vision OCR on iOS, with editable text plus local TXT, DOCX, CSV, receipt, and vCard exports.
- Local SQLite/FTS5 document search, folders, tags, favorites, grid/list layouts, Trash recovery, duplicate detection, PIN lock, and checksum-verified ZIP backup/restore.
- Semantic light/dark themes, responsive navigation, an animated upload hero, shared document-preview transitions, spring route motion, and accessible animated processing overlays. Motion pauses when the operating system requests reduced motion.

## Honest limitations and next phases

- Android's camera view currently uses mode-specific framing guides. Boundary detection runs in the crop workflow after capture; live-frame contour tracking and automatic shutter capture are not implemented yet.
- Book scanning can split a two-page spread but does not yet perform curved-page dewarping.
- Android bundles English OCR only. Extra offline language packs increase the app size and require a separate model-license audit.
- Searchable PDFs currently use the PDF engine's built-in Latin/WinAnsi font path. Fully embedded CJK, Arabic, and complex-script searchable layers are not yet supported.
- Imported PDFs preserve their original bytes and can be rendered to editable page images. TAMAD does not edit original vector objects, fonts, or form fields in place.
- Signatures and stamps are visual document markings, not certificate-authority digital signatures.
- True cryptographic PDF password encryption, irreversible redaction, Office-format fidelity conversion, translation, cloud sync, hosted sharing, faxing, and local-LLM features remain intentionally omitted until a reliable local, compatible, testable implementation is selected.
- Camera, torch, zoom, OCR speed, and large-batch memory behavior still need verification on each target physical device. Simulators and widget tests cannot prove camera-hardware behavior.
- Android release builds currently use a development signing key. A private production key is required for public distribution; public app stores may charge their own developer-account fees.

The next scanner milestone should add throttled live-frame edge tracking and opt-in auto-capture, followed by physical-device performance and accessibility testing. No cloud API is required for that work.
