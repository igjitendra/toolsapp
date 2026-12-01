# ProCscTools

**All-in-One Offline-First PDF Suite, Document Scanner, Passport Photo Studio & Complete CSC (जन सेवा केंद्र) Work Management App**

[![Platform](https://img.shields.io/badge/Platforms-Android%20%7C%20iOS%20%7C%20macOS%20%7C%20Linux-B91C1C)](#platforms--tech-stack)
[![Flutter](https://img.shields.io/badge/UI-Flutter%203.24%2B%20%2F%20Dart%203.5%2B-991B1B)](#platforms--tech-stack)
[![Core](https://img.shields.io/badge/Tools-32%20Live%20%E2%86%92%20108%2B%20CSC%20Roadmap-7F1D1D)](docs/FEATURES.md)
[![Theme](https://img.shields.io/badge/Theme-Dark%20Red%20(Crimson%20%26%20Wine)-B91C1C)](docs/DESIGN_SYSTEM.md)
[![Offline](https://img.shields.io/badge/Data-100%25%20Offline--First%20%2B%20Drive%20Sync-2B0B10)](docs/BACKUP_RESTORE.md)

**ProCscTools** (`com.procsctools.toolsapp`) is built for Indian Common Service Center (**CSC / जन सेवा केंद्र**) operators, cyber cafes, shopkeepers, students, and small businesses who need fast, reliable, offline-first PDF processing, ID/passport photo studio tools, and end-to-end CSC customer/billing/work management from a single app.

---

## Key Capabilities

- **32 Live Offline PDF, Scan & Photo Tools (`v3.0.0`)**:
  - **Document Scanner**: Live CameraX + YUV edge detection (DocAligner LC100 ONNX + OpenCV), Auto/Manual steady capture, ZXing live QR reading, 4-corner perspective Crop with 2.5x magnifier loupe, Cleanup/Markup editors, Adobe-style filters, and searchable OCR PDF export.
  - **Passport Photo Print Studio**: Multi-country & Indian exam size presets, head/chin guide crop, auto flood-fill & manual erase/restore brush background removal, studio lighting adjustments, Name + DOP strip, 300 DPI multi-page print sheets (`4×6`, `5×7`, `A4`, `A5`, `Letter`), and KB-targeted form JPEG compression (`20 KB / 50 KB / 100 KB`).
  - **Full PDF Engine**: Vector Merge, Split (ranges/text/bookmarks/half/size), Organize, Rotate, Flip, N-up (`2/4/6/9/16`), Crop/Resize, Fill & Sign, Watermark, Page Numbers, Redact, Compress, ML Kit OCR, AES-256 Password Protect/Unlock, PDF ↔ Images/Text/DOCX, PDF Compare, and sequential Workflow Builder.
- **Expansion to 100+ CSC Work Management Tools (`v3.1.0 – v4.0.0`)**:
  - **Customer Work Tracker & Token Queue** (PAN, Aadhaar, Caste/Income/Domicile, Ayushman, PM-KISAN, Scholarships).
  - **CSC Billing, Daily Cashbook & Customer Khata/Udhar** (exact integer-paise arithmetic + 58mm/80mm thermal & A4 PDF receipts).
  - **PVC ID Card Print Layouts, Govt Form Resizers, Land/Age/GST/EMI Calculators, & Hindi KrutiDev ↔ Unicode Converters**.
  - **Multi-language Support**: English, Hindi (Devanagari), and Hinglish.

---

## Repository Structure

```text
procsctools-app/
├── AGENTS.md                        # Mandatory permanent rules for all AI coding agents
├── CLAUDE.md                        # Claude Code entry rules (points to AGENTS.md)
├── GEMINI.md                        # Gemini / Antigravity entry rules (points to AGENTS.md)
├── README.md                        # Project overview & quick start (this file)
├── .github/
│   ├── copilot-instructions.md      # GitHub Copilot instructions (points to AGENTS.md)
│   └── workflows/build-apk.yml      # CI workflow: Dart tests, Flutter analyze, Native Android APK build
├── docs/                            # Complete 32-document architecture, PRD, DB schema, UX & QA suite
│   ├── README.md                    # Master documentation index
│   └── ...                          # Product, Architecture, Schema, Security, Design, Release specs
├── pro_csc_tools/                   # Active cross-platform Flutter + Dart application
│   ├── android_native/              # Kotlin native Android bridge (PDFBox, OpenCV, DocModel ONNX, ML Kit, ZXing)
│   ├── assets/                      # Fonts (Poppins, Caveat, MDI icons), App Icon, DocAligner ONNX model
│   ├── lib/
│   │   ├── app/                     # Dark Red theme, kit widgets, icons, AppState
│   │   ├── engine/                  # NativeAndroid MethodChannel bridge, PdfrxBackend, PlatformServices
│   │   └── screens/                 # Home, All Tools, Scanner, Review, Passport Studio, Files, Viewer, Settings
│   └── packages/pro_csc_core/       # Pure-Dart business core, tool catalog, geometry, storage, Drive sync, tests
└── app/                             # Legacy Android Kotlin reference module (PDF Tools; do not add new features here)
```

---

## Quick Start Commands

### 1. Run Pure-Dart Core Analyzer & Unit Tests
```bash
cd pro_csc_tools/packages/pro_csc_core
dart pub get
dart analyze
dart test --reporter expanded
```

### 2. Generate Platform Runners & Analyze Flutter App
```bash
cd pro_csc_tools
flutter create . --platforms=android,ios,macos,linux --project-name toolsapp --org com.procsctools
flutter pub get
dart run flutter_launcher_icons
flutter analyze --no-fatal-infos
```

### 3. Android Release APK (via CI or Local Gradle + Native Engine Injection)
Android native Kotlin files live in `pro_csc_tools/android_native/` and are injected into generated `android/app/` during CI ([`.github/workflows/build-apk.yml`](.github/workflows/build-apk.yml)). See [`docs/ANDROID_BUILD_RELEASE.md`](docs/ANDROID_BUILD_RELEASE.md) for local and CI release steps.

---

## Documentation Index

Start with [**`docs/README.md`**](docs/README.md) for the full clickable index covering Product Requirements, 100+ Tools Catalogue, SQLite Schema, Domain Rules, Dark Red Design System, Localization, Testing, and Release Playbooks.
