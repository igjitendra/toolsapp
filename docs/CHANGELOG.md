# Changelog (`docs/CHANGELOG.md`)

All notable changes to **ProCscTools** are documented in this file following [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and Semantic Versioning.

---

## [Unreleased]
### Added
- Created complete **ProCscTools AI Governance & Engineering Documentation Suite** (38 `.md` files across root, `.github/`, and `docs/`) establishing permanent architecture rules, 108-tool CSC catalog, 10-table SQLite schema (`INTEGER` paise precision), Dark Red design tokens, EN/HI/Hinglish localization plan, security/backup specs, and QA/release checklists.
- Added offline **ML Kit Selfie Segmentation (`segmentation-selfie:16.0.0-beta6`)** (`DocVision.segmentPortrait`, `NativeAndroid.segmentPortrait`) and `Auto Fit Face to Oval` (`computeAutoFaceCrop`) to **Passport Photo Print Studio** (`passport_ops.dart`, `passport_photo_screen.dart`).
- Added defensive startup error fallback boundary in `main.dart` and `PDFBoxResourceLoader.init` guard in `MainActivity.kt`.

---

## [3.0.0] - 2026-11-30
### Added
- **Native Android Engine (`pro_csc_tools/android_native/` + `NativeAndroid` bridge):** Added path-based `MethodChannel` (`com.procsctools.toolsapp/native`) integrating Apache PdfBox-Android, ML Kit OCR, OpenCV 4.12.0, DocAligner LC100 ONNX (`assets/models/docaligner_lc100.onnx`), ZXing QR, and R8 `proguard-rules.pro`.
- **Full Scanner & Review Parity (`scanner_screen.dart`, `review_screen.dart`, `scan_editors.dart`):**
  - Live CameraX YUV decimation + smoothed animated quad overlay + Auto/Manual steady capture (`1100ms`) + shutter flash + live QR banner.
  - Fullscreen `ScanCropEditor` with **2.5x magnifier loupe**, `ScanDrawEditor` (Cleanup & Markup with eyedropper and Auto paper color), `ScanReorderSheet`, live filter thumbnails, Book split & ID front/back `ScanPagePreview`, and Apply-to-all controls.
- **Passport Photo Print Studio (`passport_ops.dart`, `passport_photo_screen.dart`):** Multi-person batch slots, pre-decoded `PassportWorkingImage`, auto flood-fill & manual erase/restore brush BG removal, lighting studio, Name+DOP strip, multi-page 300 DPI print sheet imposition (`buildPassportSheetJpegs` / `buildPassportSheetPdf`), and target-KB compression.
- **All Tools Hub & Header Scan Button:** Dedicated All Tools tab (`all_tools_screen.dart`) with search/category filters and quick header Scan shortcut.

### Changed
- **Dark Red Theme & Icon Overhaul:** Replaced all dark orange / tangerine (`#FF5C34` / `#FF6A45`) palette tokens and icons with Dark Red (`#B91C1C` light, `#DC2626` dark, `#2B0B10` deep wine panel) across `theme.dart`, `kit.dart`, `main.dart`, Settings, Home, Tool tiles, Onboarding, Scanner, Passport Studio, and launcher adaptive background (`#991B1B`).

### Fixed
- Added explicit `.toInt()` after `.clamp()` calls in `passport_ops.dart` and `passport_photo_screen.dart` for strict Dart static typing.
- Updated 7-photo mixed-slot passport layout test in `pro_csc_core_test.dart` to use A4 (`printPapers[2]`) matching actual `4×6` 6-slot sheet capacity.
- Disabled crashing `lintVital` release Gradle tasks for `camera_android_camerax` and configured `libc++_shared.so` legacy jniLibs packaging in `.github/workflows/build-apk.yml`.

---

## [0.1.0] - 2026-11-29
### Added
- Initial cross-platform Flutter shell (`pro_csc_tools/`) and pure-Dart `pro_csc_core` workspace extracted from native Android Kotlin baseline (`app/`) with 32 tools, `PdfrxBackend`, local `StorageManager`, and 2-way Google Drive sync.
