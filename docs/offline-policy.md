# TAMAD zero-cost and offline policy

TAMAD must run its document features locally without a TAMAD account, cloud service, paid API, in-app purchase, ads, or analytics SDK. Cloud sync and server-hosted share links are excluded. Export and sharing use local files and the operating system's share sheet.

This policy describes the target design. **The current published v1.2.6 app is not yet fully compliant.** Its Android document scanner is provided by Google Play services and may download code and models before first use. The ML Kit OCR SDK processes document content on-device but may contact Google for updates and send performance or utilization metrics. Do not label these components as offline-from-install or tracker-free.

## Required replacements before an offline-only release

| Current component | Required local design | Current status |
| --- | --- | --- |
| Android Google Play services document scanner | Bundled CameraX capture and OpenCV processing, with no runtime model download | CameraX capture implemented in the foundation branch; OpenCV automatic crop pending |
| ML Kit text recognition | Bundled open-source OCR on Android and Apple Vision on iOS, with no telemetry SDK | Tesseract English model and Apple Vision adapter passed emulator/simulator OCR checks; physical devices pending |
| Document metadata | Drift/SQLite and FTS5 in private local storage | Implemented in the foundation branch; release pending |
| PDF and image output | Generated on-device and exported through the OS file/share controls | Basic PDF and sharing implemented; broader exports pending |
| Cloud sync and server share links | Excluded entirely | No such feature or service is configured |

The working branch removes both ML Kit packages and includes the English Tesseract model in the APK. The declared app dependencies contain no billing, in-app purchase, advertising, or TAMAD analytics SDK. Dependency and merged-manifest audits remain part of the release gate. A zero-dollar app runtime does not guarantee that hardware, internet access for obtaining the app, optional store distribution, or third-party terms remain free forever. In particular, public iPhone/iPad distribution through Apple's Developer Program has an annual membership fee; TAMAD cannot promise a public iOS download at zero developer cost.

Sources: [Google document scanner installation](https://developers.google.com/ml-kit/vision/doc-scanner/android), [ML Kit terms and privacy](https://developers.google.com/ml-kit/terms), [Apple Developer Program membership](https://developer.apple.com/programs/whats-included).
