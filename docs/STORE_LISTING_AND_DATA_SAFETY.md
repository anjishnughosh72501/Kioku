# Kioku Release, Store Listing, Data Safety & Rollback Guide

> **Legal Review Notice:** All privacy disclosures, store answers, and export-compliance statements below are drafts for your legal review prior to store submission.

---

## 1. Store Identifiers & Metadata
- **Display Name:** `Kioku`
- **Android `applicationId` / `namespace`:** `io.github.anjishnughosh72501.kioku`
- **iOS `PRODUCT_BUNDLE_IDENTIFIER`:** `io.github.anjishnughosh72501.kioku`
- **Android `targetSdk` / `compileSdk`:** `36` (meets Google Play's Android 16 / API 36 requirement effective **August 31, 2026**).
- **16 KB Page Size Requirement:** Google Play requires apps targeting API 35+ to support 16 KB memory page sizes on 64-bit devices (updates blocked starting **February 1, 2027**). Verify every `.so` in the built `.aab` before upload.

---

## 2. Google Play Data Safety Answers (Draft — For Legal Review)
- **Does your app collect or share any of the required user data types?** **No.**
- **Is all of the user data collected by your app encrypted in transit?** Not applicable (zero network transmission; `android.permission.INTERNET` is stripped from release builds).
- **Do you provide a way for users to request that their data is deleted?** Yes — all data is local on-device and can be erased anytime via **Settings → Delete All Data** or uninstalling the app.

---

## 3. Apple App Store Privacy Nutrition Label & Export Compliance (Draft — For Legal Review)
- **Privacy Manifest:** `flutter_mobile/ios/Runner/PrivacyInfo.xcprivacy` (`NSPrivacyTracking = false`, `NSPrivacyCollectedDataTypes = []`, Required Reason APIs: `C617.1`, `E174.1`, `CA92.1`).
- **App Privacy Answer:** **Data Not Collected.**
- **Export Compliance (Legal Review Required):**
  - Kioku uses libsodium (`XChaCha20-Poly1305`, `Argon2id`, `BLAKE2b`) for on-device vault and backup encryption.
  - Because this provides strong data-at-rest encryption beyond OS-provided TLS, review whether `ITSAppUsesNonExemptEncryption` should be `YES` (with U.S. BIS self-classification / French encryption declaration if distributing in France) or whether an exemption applies under your distribution jurisdictions. Do **not** set `ITSAppUsesNonExemptEncryption = NO` without legal sign-off.

---

## 4. Store Listing Copy (Draft)
- **Short Description (≤80 chars):**  
  `Private, offline encrypted photo & video diary. Zero cloud, zero tracking.`
- **Full Description:**  
  Kioku is an offline, on-device encrypted photo and video diary designed around a tactile scrapbook experience.  
  - **100% Offline & Private:** No accounts, no servers, no ads, and no analytics.  
  - **On-Device Encryption:** Photos, videos, captions, stories, and metadata are sealed on your device using libsodium (`XChaCha20-Poly1305`).  
  - **App Lock & Biometrics:** Optional 4–6 digit PIN (Argon2id) and biometric unlock, with screen-capture protection (`FLAG_SECURE` on Android, app-switcher blur on iOS).  
  - **Encrypted Backups:** Export and restore your entire diary as a single `.kiokubak` file encrypted with your 24-word recovery phrase.

---

## 5. Signing Key Generation Commands (Run Locally — Never Commit Keys)

### Android Upload Keystore
```bash
keytool -genkey -v -keystore ~/kioku-upload-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias kioku-upload
```
Create `flutter_mobile/android/key.properties` (git-ignored):
```properties
storePassword=<YOUR_STORE_PASSWORD>
keyPassword=<YOUR_KEY_PASSWORD>
keyAlias=kioku-upload
storeFile=<ABSOLUTE_PATH_TO_kioku-upload-keystore.jks>
```

---

## 6. Release Checklist
1. **Clean clone & CI green:** `flutter analyze --no-fatal-infos` and `flutter test` pass.
2. **Release signing configured:** `android/key.properties` or CI secrets (`KIOKU_KEY_ALIAS`, `KIOKU_KEY_PASSWORD`, `KIOKU_KEYSTORE_FILE`, `KIOKU_STORE_PASSWORD`) present; build fails if missing.
3. **Build Android App Bundle:**
   ```bash
   cd flutter_mobile
   flutter build appbundle --release --android-skip-build-dependency-validation
   ```
4. **Verify merged release manifest has NO `INTERNET` permission:**
   Inspect `build/app/intermediates/merged_manifest/release/AndroidManifest.xml`.
5. **Verify 16 KB alignment of all `.so` native libraries:**
   Inspect the built `.aab` / `.apk` with Android Studio APK Analyzer or `zipalign -c -P 16` and `llvm-objdump -p <lib>.so | grep LOAD` (all `PT_LOAD` `align` must be `2**14` / `0x4000` or higher).
6. **Verify iOS Xcode target:** Open `flutter_mobile/ios/Runner.xcworkspace`, ensure `PrivacyInfo.xcprivacy` is in **Runner → Build Phases → Copy Bundle Resources**, verify signing team, and Archive for TestFlight.
7. **On-device smoke test (release build):**
   - Onboarding → add photo & video → bulk import → edit → delete → PIN/biometric lock → export `.kiokubak` → wipe → restore → verify zero plaintext files left after force-stop → verify zero network traffic via device proxy/firewall.

---

## 7. Rollback Plan
- **Staged Rollout:** Release to **5% → 20% → 50% → 100%** on Google Play; use Phased Release on App Store Connect.
- **Immediate Halt:** Pause rollout in Google Play Console / App Store Connect if crash rate, decryption errors, or migration failures exceed threshold.
- **Safe Recovery:** Because Kioku never overwrites encrypted data in place without atomic verification (`temp → flush → rename`) and never modifies live data during failed backup restores, halting rollout prevents new installs while existing users retain intact local vaults. Ship a hotfix build with incremented `versionCode` / `CFBundleVersion` after reproducing on a test device.
