# ProCscTools: Permanent AI Coding Agent Governance

> **MANDATORY PRE-READ RULE:** Before modifying ANY code, configuration, schema, or UI in this repository, every AI coding agent MUST read:
> 1. `AGENTS.md` (this file)
> 2. [`docs/README.md`](docs/README.md) (Documentation Index)
> 3. [`docs/PROJECT_STATUS.md`](docs/PROJECT_STATUS.md) (Current verified build & live scope)
> 4. The relevant subject documentation (`ARCHITECTURE.md`, `DATABASE_SCHEMA.md`, `DOMAIN_RULES.md`, `DESIGN_SYSTEM.md`, `NAVIGATION.md`, or feature specs).

---

## 1. Project Identity & Scope

- **Application Name:** **ProCscTools**
- **Package / Bundle ID:** `com.procsctools.toolsapp`
- **Active Codebase Root:** [`pro_csc_tools/`](pro_csc_tools/) (Flutter 3.24+ / Dart 3.5+, pure-Dart core in `pro_csc_tools/packages/pro_csc_core/`, native Android Kotlin engine in `pro_csc_tools/android_native/`).
- **Legacy Reference Module:** `app/` is the earlier native Kotlin reference (`com.sammyi57.pdftools`). Consult it only for porting parity; **never** add new ProCscTools features to `app/` unless explicitly instructed.
- **Vision:** Scale **ProCscTools** from its verified **32 offline PDF/Scan/Passport tools** (`v3.0.0`) to **100+ CSC Work Management & Document Tools** (`v3.1.0 – v4.0.0`) covering PDF utilities, CameraX + OpenCV scanner, Passport & PVC card studios, CSC Customer Work Orders, Udhar/Khata Ledger, Cashbook/Billing, PDF Receipts, Calculators, Govt Form Utilities, and Reminders.

---

## 2. MANDATORY DOCUMENTATION SYNC RULE (NON-NEGOTIABLE)

Any PR, commit, or task that adds, removes, or modifies **ANY** of the following MUST update the corresponding `.md` files **AND** [`docs/CHANGELOG.md`](docs/CHANGELOG.md) **in the exact same task**:

| If you change... | You MUST update in the same commit/task |
|---|---|
| Business logic, formulas, rounding, validation, or fee rules | [`docs/DOMAIN_RULES.md`](docs/DOMAIN_RULES.md) + unit tests |
| Tools added/removed/renamed or MVP phase completion | [`docs/FEATURES.md`](docs/FEATURES.md) + [`docs/PROJECT_STATUS.md`](docs/PROJECT_STATUS.md) |
| Database tables, columns, FKs, indexes, PRAGMAs, or migrations | [`docs/DATABASE_SCHEMA.md`](docs/DATABASE_SCHEMA.md) |
| Folder layout, state management, bridges, or dependencies | [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) + [`docs/TECH_STACK.md`](docs/TECH_STACK.md) + [`docs/DECISIONS.md`](docs/DECISIONS.md) |
| Colors, Dark Red palette, typography, radii, icons, or layout rules | [`docs/DESIGN_SYSTEM.md`](docs/DESIGN_SYSTEM.md) + [`docs/UI_UX_GUIDELINES.md`](docs/UI_UX_GUIDELINES.md) |
| Screens, bottom tabs, routes, or deep links | [`docs/NAVIGATION.md`](docs/NAVIGATION.md) + [`docs/USER_FLOWS.md`](docs/USER_FLOWS.md) |
| Permissions, PIN/biometric auth, encryption, or backup/sync format | [`docs/SECURITY.md`](docs/SECURITY.md) + [`docs/PRIVACY_SECURITY.md`](docs/PRIVACY_SECURITY.md) + [`docs/BACKUP_RESTORE.md`](docs/BACKUP_RESTORE.md) |
| Languages, fonts, or PDF non-Latin text rendering | [`docs/LOCALIZATION_I18N.md`](docs/LOCALIZATION_I18N.md) + [`docs/FONT_AND_SCRIPT_SUPPORT.md`](docs/FONT_AND_SCRIPT_SUPPORT.md) |
| **Every functional/architectural/doc change** | [`docs/CHANGELOG.md`](docs/CHANGELOG.md) (`[Unreleased]` or release version) + [`docs/PROJECT_STATUS.md`](docs/PROJECT_STATUS.md) |

---

## 3. Non-Negotiable Engineering Invariants

1. **Never Use Float (`double`) for Money:**
   All monetary amounts (service fees, paid amounts, customer khata/udhar balances, wallet deposits, commissions, discounts, GST, invoice totals) MUST be stored and computed strictly in **integer paise** (`int`, e.g., ₹150.50 = `15050` paise). Convert to formatted rupee strings only in UI/receipt formatters.
2. **Dark Red Theme, Native App UI/UX & Icon Discipline ([`docs/DESIGN_SYSTEM.md`](docs/DESIGN_SYSTEM.md)):**
   - **Never Copy Web UI/UX or Web Colors:** When building or porting any tool inspired by `procsctools.in` or external web utilities, implement ONLY the functional capabilities and data/export logic. NEVER copy web layouts, web CSS cards/gradients/banners, or website color schemes (blue/orange/indigo/green/purple UI chrome). Every screen MUST use ProCscTools' native UI/UX kit (`GlowSurface` hero, `BackHeader`, `GroupLabel`, `GroupCard`, `ListRow`, `SegmentedPill`, `FilterChipPill`, `AppBtn`, `SmoothReveal`) and Dark Red theme tokens (`PaletteScope.of(context)` / `BrandColors.*` / `ScanUiColors.*`).
   - Never hard-code orange (`#FF5C34`, `#FF6A45`, etc.) or ad-hoc hex colors in screens. Always pull from `PaletteScope.of(context)` (`c.accent`, `c.surface`, `c.ink`, etc.), `BrandColors.*`, or `ScanUiColors.*`.
   - Active icons on cards/lists/toolbars/tiles use dark red (`c.accent`); icons placed **on top of** `c.accent` or `c.hero` MUST use crisp high-contrast `Colors.white` (never dark-on-dark).
   - Every `Mdi.*` icon glyph MUST be verified to exist in [`pro_csc_tools/lib/app/icons.dart`](pro_csc_tools/lib/app/icons.dart) matching `assets/fonts/mdi.ttf`.
3. **Pure-Dart Core Separation:**
   Business rules, domain models, geometry math, tool catalogue, storage, SQLite schema/DAOs (pure Dart/core interfaces), and Drive sync live inside `pro_csc_tools/packages/pro_csc_core/` with zero Flutter widget imports (`package:flutter/...` is forbidden in `pro_csc_core`).
4. **Dart Strict Typing & Static Analysis Rules:**
   - `num.clamp(...)` returns `num` in Dart. When assigning to `int`, `Uint8List`, or `List[]` indices, ALWAYS append `.toInt()` (or `.toDouble()` when `double` is strictly required).
   - Both `dart analyze` (in `pro_csc_core/`) and `flutter analyze --no-fatal-infos` (in `pro_csc_tools/`) must stay error-free.
5. **Android Binder 1 MB IPC Guard:**
   Never pass large PDF, image, or un-decimated YUV byte arrays directly over Flutter `MethodChannel` (`com.procsctools.toolsapp/native`). Write large payloads to temp files and pass file paths (`runSingleInOut`, `runMultiInOut`, `buildScanPdf`), and decimate live camera YUV frames (`<= 540px` width) before calling `detectLiveYuv`.
6. **Lossless Native PDF Processing + Cross-Platform Fallbacks:**
   Keep vector PDF operations (`PDFBox` + `ML Kit` + `OpenCV` + `DocAligner ONNX`) fast and lossless on Android via `NativeAndroid`, while preserving clean pure-Dart / `pdfrx` fallbacks for iOS, macOS, and Linux.
7. **Localized Strings Only (No Hardcoded UI Copy Going Forward):**
   New v3.1+ screens and CSC modules must route user-facing labels through localized string keys (EN / HI / Hinglish) per [`docs/LOCALIZATION_I18N.md`](docs/LOCALIZATION_I18N.md). Non-Latin (Devanagari) PDF output must embed Unicode TrueType fonts (`NotoSansDevanagari`), never WinAnsi `PDType1Font`.

---

## 4. Build, Test & CI Verification Checklist

- **Core Analyzer & Unit Tests:** `cd pro_csc_tools/packages/pro_csc_core && dart pub get && dart analyze && dart test --reporter expanded`
- **Flutter Static Check:** `cd pro_csc_tools && flutter analyze --no-fatal-infos`
- **Brace & Icon Sanity (when Flutter CLI is unavailable locally, e.g., Termux):** Verify balanced delimiters and ensure every `Mdi.<symbol>` exists in `pro_csc_tools/lib/app/icons.dart`.
- **Android Release APK & CI Gate:** Every push to `toolsapp/main` must pass all steps in [`.github/workflows/build-apk.yml`](.github/workflows/build-apk.yml), including `Analyze & test pure-Dart core`, `Analyze Flutter app`, and `Build Android Release APK` (with `proguard-rules.pro` & R8 `isMinifyEnabled = true`). Never report a build or test as passing unless observed cleanly after the final edit.
