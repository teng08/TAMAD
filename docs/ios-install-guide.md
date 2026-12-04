# Installing TAMAD on iPhone and iPad (iOS / iPadOS 15.0+)

Apple blocks direct Safari installation of unsigned `.ipa` files on stock iPhones and iPads. You can still install TAMAD onto your own iPhone and iPad using one of the three methods below.

---

## Option 1: Free ($0) from Windows or Mac — Sideloadly or AltStore / SideStore

No Mac and no $99/year Apple Developer membership are required. You sign the `.ipa` with your own free Apple ID.

1. **Download the unsigned IPA**
   - Open this repository’s **Actions → Verify iOS build** workflow run (the latest green run on `main`), scroll to **Artifacts**, and download **`TAMAD-ios-unsigned-ipa`**.
   - Extract the ZIP to get `TAMAD-v2.0.0-ios-unsigned.ipa` from the v2.0.0 workflow run.
2. **Sign and install onto your iPhone or iPad**
   - **Using Sideloadly (Windows or Mac):**
     1. Connect your iPhone or iPad to your computer with a USB cable and tap **Trust** on the device.
     2. Open Sideloadly, select your device, drag in `TAMAD-v2.0.0-ios-unsigned.ipa`, enter your free Apple ID, and click **Start**.
   - **Using AltStore / SideStore (Windows or Mac):**
     1. Install AltServer on your computer (and AltStore on your iPhone/iPad).
     2. Send `TAMAD-v2.0.0-ios-unsigned.ipa` to your iPhone/iPad and open it in **AltStore → My Apps → `+`** to install.
3. **Enable Developer Mode & Trust your certificate (first time only)**
   - On your iPhone/iPad, open **Settings → Privacy & Security → Developer Mode** and turn it **On** (device restarts once).
   - Open **Settings → General → VPN & Device Management**, tap your Apple ID under *Developer App*, and tap **Trust**.
4. **7-day refresh note (Apple rule for free Apple IDs)**
   - Apps signed with a free personal Apple ID expire after **7 days** (your saved documents remain on the device when you refresh before uninstalling). Re-run Sideloadly (or let AltStore/SideStore refresh over Wi-Fi) to renew for another 7 days at $0.

---

## Option 2: Direct Install from a Mac with Xcode ($0 personal / $99/year permanent)

1. Clone this repository on a Mac with Xcode installed.
2. Run `flutter pub get`.
3. Open `ios/Runner.xcworkspace` in Xcode.
4. Select the **Runner** target → **Signing & Capabilities** → verify **Automatically manage signing** is checked and choose your Apple Team (personal or Developer Program).
5. Connect your iPhone or iPad and run `flutter run --release` (or press **Run** in Xcode).

---

## Option 3: Signed IPA / TestFlight / App Store ($99/year Apple Developer Program)

If you have an Apple Developer Program account, you can generate a signed `.ipa` directly in GitHub Actions without needing a Mac:

1. In GitHub **Settings → Secrets and variables → Actions**, add:
   - `APPLE_CERTIFICATE_BASE64` (base64-encoded `.p12` Distribution/Development certificate)
   - `APPLE_CERTIFICATE_PASSWORD`
   - `APPLE_PROVISIONING_PROFILE_BASE64` (base64-encoded `.mobileprovision` for `com.tamad.tamad`)
   - `APPLE_TEAM_ID`
2. Run **Actions → Build signed iOS IPA (Optional Apple Developer)** and choose `ad-hoc`, `development`, or `app-store-connect`.
3. Download **`TAMAD-ios-signed-ipa`** from the workflow artifacts.
