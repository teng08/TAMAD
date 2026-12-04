# TAMAD zero-cost and offline policy

TAMAD must run its document features locally without a TAMAD account, cloud service, paid API, in-app purchase, ads, or analytics SDK. Cloud sync and server-hosted share links are excluded. Export and sharing use local files and the operating system's share sheet.

This policy describes the target design. **The published v1.2.7 and v1.2.8 Android previews remove the Google Play document scanner and ML Kit OCR SDK.** The older v1.2.6 release used those components; its scanner may download code and models before first use, and ML Kit may send performance or utilization metrics. Use the v1.2.8 APK for the latest local camera and OCR path.

## Offline components and remaining work

| Current component | Required local design | Current status |
| --- | --- | --- |
| Android Google Play services document scanner | Bundled CameraX capture and OpenCV processing, with no runtime model download | CameraX capture published in v1.2.7; OpenCV automatic crop pending |
| ML Kit text recognition | Bundled open-source OCR on Android and Apple Vision on iOS, with no telemetry SDK | Tesseract English model and Apple Vision adapter passed emulator/simulator OCR checks; physical devices pending |
| Document metadata | Drift/SQLite and FTS5 in private local storage | Published in v1.2.7 |
| PDF and image output | Generated on-device and exported through the OS file/share controls | Basic PDF and sharing implemented; broader exports pending |
| Cloud sync and server share links | Excluded entirely | No such feature or service is configured |

The v1.2.7 source removes both ML Kit packages and includes the English Tesseract model in the APK. The declared app dependencies contain no billing, in-app purchase, advertising, or TAMAD analytics SDK. Dependency and merged-manifest audits remain part of the release gate. A zero-dollar app runtime does not guarantee that hardware, internet access for obtaining the app, optional store distribution, or third-party terms remain free forever. In particular, public iPhone/iPad distribution through Apple's Developer Program has an annual membership fee; TAMAD cannot promise a public iOS download at zero developer cost.

Sources: [Google document scanner installation](https://developers.google.com/ml-kit/vision/doc-scanner/android), [ML Kit terms and privacy](https://developers.google.com/ml-kit/terms), [Apple Developer Program membership](https://developer.apple.com/programs/whats-included).
