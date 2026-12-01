# Known Constraints & Immutable Boundaries (`docs/KNOWN_CONSTRAINTS.md`)

Hard engineering, platform, and policy boundaries that govern **ProCscTools**. Workarounds must respect these constraints rather than bypassing them.

---

## 1. Platform & IPC Constraints

| Constraint | Cause | Required Engineering Solution |
|---|---|---|
| **Android Binder 1 MB Transaction Limit** | Android OS caps synchronous/async `MethodChannel` parcels around ~1 MB. | Never pass raw PDFs, camera captures, or full-res YUV buffers over Binder. Use temp file paths (`NativeAndroid.runSingleInOut`) and decimate YUV preview frames to `<= 540px` wide (`_decimateYuv`). |
| **Native `.so` Collision (`libc++_shared.so`)** | `pdfrx` (PDFium) and `org.opencv:opencv:4.12.0` both package `libc++_shared.so`. | Gradle config MUST retain `packaging { jniLibs { useLegacyPackaging = true; pickFirsts += "lib/**/libc++_shared.so" } }`. |
| **Android Release R8 Stripping** | Release APKs run R8 (`isMinifyEnabled = true`), which strips reflection classes in PDFBox/OpenCV/ML Kit unless kept. | [`proguard-rules.pro`](../pro_csc_tools/android_native/proguard-rules.pro) MUST keep OpenCV, PDFBox, ML Kit, and `com.procsctools.toolsapp.**`. |
| **No Local Flutter/Android SDK on Termux Dev Host** | Host shell environment runs Termux Linux ARM64 without Flutter/Android NDK toolchain. | Validate syntax/delimiters/glyphs locally, push cleanly to `toolsapp/main`, and verify via GitHub Actions CI ([`.github/workflows/build-apk.yml`](../.github/workflows/build-apk.yml)). |
| **CameraX Multi-UseCase Budget Limits** | Low/mid-tier Android phones crash or freeze `takePicture()` while `startImageStream` holds a surface. | Pause/stop `ImageStream` cleanly before `takePicture()` and restart it in `finally`. |

---

## 2. PDF, Font & Security Constraints

- **Type1 Fonts Cannot Render Devanagari:** Apache PDFBox `PDType1Font` and `package:pdf` default Helvetica support only WinAnsi/Latin characters (`watermark`, `pageNumbers`). Any Hindi/Devanagari receipt or document generator MUST embed `NotoSansDevanagari-Regular.ttf`.
- **No Unattended Govt Portal Scraping:** ProCscTools must NEVER automate CAPTCHAs, bypass OTP/biometric portal auth, or scrape restricted government APIs (`uidai.gov.in`, `incometax.gov.in`). Official portal helpers provide only document prep, offline calculators, and verified bookmark links (`url_launcher`).
- **Desktop OCR & Encryption Dependencies:** Linux and macOS rely on optional external binaries (`tesseract`, `qpdf`) for OCR and AES PDF encryption because `ML Kit` and `PDFBox-Android` run only on Android. Missing binaries must throw clear, actionable `UserError` messages.
- **Pure-Dart Package Isolation:** `pro_csc_core` MUST NOT depend on `flutter`, `dart:ui`, or mobile plugins so headless `dart analyze` and `dart test` remain 100% portable.

---

## 3. UI & Accessibility Constraints

- **`360×780` Minimum Viewport:** Every grid, filter chip strip, form row, and CSC ledger card must render with zero overflow on narrow `360dp` Android phones.
- **Dark Red Theme Contrast:** Active pills and hero cards use Dark Red (`#B91C1C` / `#DC2626` / `#2B0B10`); icons/labels placed *inside* `c.accent` or `c.hero` surfaces MUST use `Colors.white` (never dark cherry/black).
- **Verified Icon Font Coverage:** Only glyphs mapped inside [`icons.dart`](../pro_csc_tools/lib/app/icons.dart) from `assets/fonts/mdi.ttf` may be rendered via `MdiIcon`.
