# Approved Tech Stack & Dependency Governance (`docs/TECH_STACK.md`)

Only approved, offline-capable, permissive/well-maintained libraries below may be used in **ProCscTools**. Never add cloud-only, ad-bearing, or telemetry SDKs.

---

## 1. Approved Pure-Dart Core (`packages/pro_csc_core/pubspec.yaml`)

| Package | Version | Purpose |
|---|---|---|
| Dart SDK | `>=3.5.0 <4.0.0` | Shared cross-platform business engine & tests |
| `pdf` | `^3.13.1` | Pure-Dart PDF generation (Passport sheets, Scan fallback, Invoices/Receipts) |
| `image` | `^4.5.4` | Image decode/crop/rotate/filter/KB encoding (`PassportWorkingImage`, PNG/JPG/WEBP) |
| `archive` | `^4.0.7` | DOCX OOXML packaging (`pdfToDocx`), PDF-to-ZIP, `.cscbak` backup bundles |
| `qr` | `^3.0.3` | Pure-Dart QR matrix generation (`qrPdf`, UPI/Receipt QR) |
| `crypto` | `^3.0.6` | MD5 blank-page deduplication, SHA-256 checksums, salted PIN key derivation |
| `http` | `^1.3.0` | Google Drive REST v3 multipart upload/download in `DriveSyncManager` |
| `path` | `^1.9.1` | Cross-platform path handling |
| `lints` / `test` | `^5.0.0` / `^1.25.8` | Strict Dart static analysis & unit testing |

---

## 2. Approved Flutter App Layer (`pro_csc_tools/pubspec.yaml`)

| Package | Version | Purpose |
|---|---|---|
| Flutter SDK | `>=3.24.0` (CI uses `stable` 3.50.x) | Material 3 responsive cross-platform UI |
| `pdfrx` | `^3.2.0` | PDFium page renderer, viewer, text extraction fallback across Android/iOS/macOS/Linux |
| `camera` | `^0.12.2` | Mobile CameraX / AVFoundation live preview + `YUV_420_888` streaming |
| `file_picker` | `^13.4.0` | System document/directory chooser (SAF on Android, native file dialog on desktop) |
| `image_picker` | `^1.2.4` | Gallery multi-image import for Scanner, Passport Studio & Signatures |
| `path_provider` | `^2.1.5` | OS app support & cache directory paths |
| `google_sign_in` | `^7.2.0` | OAuth sign-in ONLY when user enables personal Google Drive backup |
| `share_plus` | `^13.3.1` | Share generated PDFs, receipts, images, or WhatsApp ledger text |
| `url_launcher` | `^6.3.3` | Open QR URLs, verified `.gov.in` bookmarks, or external links |
| `flutter_launcher_icons` | `^0.14.4` (dev) | Generate Android/iOS/macOS icons from `assets/icon/app_icon.jpg` |

---

## 3. Approved Android Native Stack (`pro_csc_tools/android_native/` + CI Gradle)

| Dependency | Version | Purpose |
|---|---|---|
| `org.opencv:opencv` | `4.12.0` | Live quad edge detection (`PageDetector`), perspective warp, shadow flatten, filters |
| `DocAligner LC100 ONNX` | Bundled `assets/models/docaligner_lc100.onnx` (~4.7 MB) | Deep-learning corner refinement via OpenCV DNN |
| `com.tom-roush:pdfbox-android` | `2.0.27.0` | Lossless vector PDF merge/split/rotate/nup/fillSign/watermark/compress/AES-256 |
| `com.google.mlkit:text-recognition` | `16.0.1` | 100% offline Android OCR text layer generation |
| `com.google.zxing:core` | `3.5.3` | Live camera QR decode + vector QR PDF stamp rendering |
| `kotlinx-coroutines-android` | `1.10.2` | `Dispatchers.IO` off-main-thread native processing |

---

## 4. Planned Additions for CSC Expansion (`v3.1.0 – v3.2.0`)

Before adding any of the following packages, record approval in `CHANGELOG.md` and verify Android R8 release compilation:

| Planned Package | Target Phase | Purpose |
|---|---|---|
| `sqflite` (+ `sqflite_common_ffi` for Linux/macOS) or `drift` | `v3.1.0` | Offline relational SQLite storage (`WAL` mode) for CSC CRM, Work Orders, Khata, Invoices |
| `local_auth` | `v3.2.0` | Android/iOS/macOS fingerprint/face/device-credential App Lock |
| `flutter_local_notifications` | `v3.1.0` | Offline due-date & customer pickup notification reminders |
| `pointycastle` / `cryptography` | `v3.2.0` | Pure-Dart AES-256-GCM encryption for `.cscbak` database/document backup bundles |

---

## 5. Rules on Adding New Dependencies
1. **Offline & Ad-Free Check:** Must never bundle Google Analytics, Firebase Analytics/Crashlytics, AdMob, or remote phone-home SDKs.
2. **Cross-Platform Guard:** Pure business/math libraries go in `pro_csc_core` without platform channels; Android-only binaries stay behind `NativeAndroid.available` checks with desktop fallbacks.
3. **APK Size & R8 Check:** Verify release APK bloat and add ProGuard keep rules in `pro_csc_tools/android_native/proguard-rules.pro` if native Java reflection is introduced.
