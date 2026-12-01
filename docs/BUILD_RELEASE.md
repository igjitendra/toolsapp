# Cross-Platform Build & Release Guide (`docs/BUILD_RELEASE.md`)

Packaging, versioning, and CI/CD standards across **Android**, **Linux**, **macOS**, and **iOS** for **ProCscTools**.

---

## 1. Versioning Standard (`pro_csc_tools/pubspec.yaml` & Core)

Follow `MAJOR.MINOR.PATCH+BUILD_NUMBER`:
- `MAJOR`: Major product generation (`3` = Flutter cross-platform + Native Android bridge, `4` = Full 108+ CSC tools + Counter Desk + EN/HI/Hinglish).
- `MINOR`: Planned milestone release (`3.1.0`, `3.2.0`, `3.3.0`, `3.4.0`).
- `PATCH`: Bugfixes & stability updates.
- Increment `+<buildNumber>` monotonically before every public store/APK distribution.
- Keep `pro_csc_tools/packages/pro_csc_core/pubspec.yaml` version aligned (`3.0.0`, etc.).

---

## 2. Generating Platform Runners

`android/`, `ios/`, `macos/`, and `linux/` platform runner directories are intentionally excluded from git and generated cleanly from templates + `android_native/`:
```bash
cd pro_csc_tools
flutter create . \
  --platforms=android,ios,macos,linux \
  --project-name toolsapp \
  --org com.procsctools
flutter pub get
dart run flutter_launcher_icons
```

---

## 3. Desktop Build Notes (Linux & macOS)

- **Linux Release:**
  ```bash
  cd pro_csc_tools
  flutter build linux --release
  ```
  *(System dependencies at runtime: `tesseract-ocr` for offline OCR, `qpdf` for AES PDF password setting.)*
- **macOS Release:**
  ```bash
  cd pro_csc_tools
  flutter build macos --release
  ```
  *(Ensure Camera entitlement & `com.apple.security.files.user-selected.read-write` in `Runner.entitlements`; optional `brew install tesseract qpdf`.)*
- **iOS Release:**
  ```bash
  cd pro_csc_tools
  flutter build ipa --release
  ```
  *(Requires `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, and Google Sign-In URL scheme in `Info.plist`.)*

---

## 4. Universal Pre-Release Checklist

1. [ ] All pure-Dart unit tests (`dart analyze && dart test`) pass with **0 failures**.
2. [ ] `flutter analyze --no-fatal-infos` passes cleanly across `pro_csc_tools/lib/`.
3. [ ] [`FEATURES.md`](FEATURES.md), [`PROJECT_STATUS.md`](PROJECT_STATUS.md), and [`CHANGELOG.md`](CHANGELOG.md) are updated to match the release version.
4. [ ] No orange color literals (`FF5C34`, `FF6A45`) or unverified `Mdi.*` symbols remain.
5. [ ] Manual smoke check executed in **Airplane Mode** covering Scanner, Passport Print, PDF Merge/OCR/Compress, and *(v3.1+)* Work Orders / Khata / Backup Restore.
6. [ ] Release artifact checksum (`sha256sum`) recorded before distribution.
