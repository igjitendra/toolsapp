# ProCscTools (Dart + Flutter)

Cross-platform **ProCscTools** PDF suite & document scanner built in **Dart** and **Flutter**, targeting **Android, iOS, macOS, and Linux** from a single codebase.

## Project Structure

```text
pro_csc_tools/
├── packages/pro_csc_core/   # Pure Dart core: 32-tool catalog, PDF geometry, workflow engine,
│                            # DOCX/ZIP/QR/Image-to-PDF generators, storage, 3-way Drive sync, unit tests
├── lib/
│   ├── app/                 # Dark Red palette (Crimson / Deep Wine / Blush Rose), MDI icons, UI kit, AppState
│   ├── engine/              # NativeAndroid bridge (PDFBox/OpenCV/MLKit/ZXing), PdfrxBackend, & platform services
│   └── screens/             # Home, All Tools, Passport Studio, Tool runner, Page editors, Scanner, Review, Files, Viewer, Settings
├── android_native/          # Tracked Kotlin native engine & R8 ProGuard rules injected by CI
└── assets/                  # Poppins, Caveat, Material Design Icons fonts + DocAligner ONNX model
```

> Full documentation, AI agent governance rules, 108-tool CSC roadmap, SQLite schema, and release guides live in [`../docs/README.md`](../docs/README.md) and [`../AGENTS.md`](../AGENTS.md).

## 32 Tools Included

- **Capture**: Scan Document (camera on Android/iOS + photo import across all 4 platforms, auto-crop, filters, cleanup/markup, searchable PDF export), Passport Photo Print (country size presets, head-guide crop, manual background color + erase/restore brush, studio lighting enhance, Name+DOP strip, 4×6/5×7/A4/A5/Letter print sheet PDF/JPG & KB-targeted form JPG)
- **Combine & split**: Merge PDFs, Alternate & Mix PDF, Split PDF, Split by Text, Split by Bookmarks, Split in Half, Split by Size, PDF to ZIP
- **Arrange pages**: Organize Pages, Rotate PDF, Flip PDF, Multiple Pages Per Sheet (2/4/6/9/16-up), Crop & Resize, Remove Blank/Duplicate Pages
- **Fill & mark up**: Fill & Sign, Add Watermark, Add Page Numbers, Redact PDF, Edit PDF Details, QR Stamp on PDF
- **Protect & shrink**: Compress PDF (level or target MB), OCR Scanned PDF, Remove Password, Set Password
- **Convert & compare**: Images to PDF, PDF to Images (JPG/PNG), PDF to Text / Markdown, PDF to Word (.docx), Compare PDFs
- **Automate**: PDF Workflow Builder (chain tools sequentially)

## Platform Setup & Build Instructions

On a machine with **Flutter 3.24+** (and Xcode for iOS/macOS, Android Studio/SDK for Android, GTK/Clang/CMake for Linux):

1. **Generate platform runner folders & app icons** (Android, iOS, macOS, Linux) with package/bundle id `com.procsctools.toolsapp`:
   ```bash
   cd pro_csc_tools
   flutter create . --platforms=android,ios,macos,linux --project-name toolsapp --org com.procsctools
   flutter pub get
   dart run flutter_launcher_icons
   ```
   *(Set the user-visible display name to `ProCscTools` in `AndroidManifest.xml`, `Info.plist`, and `linux/my_application.cc`.)*
2. **Run pure-Dart core unit tests**:
   ```bash
   cd packages/pro_csc_core
   dart pub get
   dart test
   ```
3. **Run & build the Flutter app**:
   ```bash
   flutter run -d linux      # Linux desktop
   flutter run -d macos      # macOS desktop
   flutter run -d android    # Android phone
   flutter run -d ios        # iOS device/simulator
   ```

## Optional Platform Dependencies

- **Linux OCR & Password Encryption**: install `tesseract-ocr` and `qpdf` (`sudo apt install tesseract-ocr qpdf`) for offline desktop OCR and PDF encryption.
- **macOS OCR & Password Encryption**: `brew install tesseract qpdf`.
- **Google Drive Sync**: configure OAuth client credentials for Android/iOS/macOS in `google_sign_in`, and a Desktop OAuth client for Linux.
