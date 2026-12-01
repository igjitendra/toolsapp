# Architecture Decision Records (`docs/DECISIONS.md`)

Log of major architectural and product decisions for **ProCscTools**. Never reverse an accepted ADR without adding a superseding ADR below and updating affected docs.

---

## ADR-001: Flutter + Pure-Dart Core Package (`pro_csc_core`)
- **Status:** Accepted (`v3.0.0`)
- **Context:** The original app (`app/`, Kotlin Jetpack Compose) supported only Android. CSC operators also use Linux/Windows/macOS desktops at shop counters and iOS devices.
- **Decision:** Build the active app in **Flutter (`pro_csc_tools/`)** and isolate all domain logic, 32+ tool specs, PDF geometry, passport photo engine, storage serialization, Drive 3-way sync, and future SQLite DAOs/repositories inside a pure-Dart package **`pro_csc_core`** with zero Flutter UI dependencies.
- **Consequences:** Core logic compiles and tests cleanly in headless `dart test` in seconds without requiring Android emulators; business logic is shared identically across all 4 platforms.

---

## ADR-002: Hybrid Android Native Engine (`NativeAndroid` MethodChannel) + Cross-Platform Fallback
- **Status:** Accepted (`v3.0.0`)
- **Context:** Pure-Dart PDF libraries (`pdf`, `pdfrx`) rasterize pages for several operations (`merge`, `split`, `rotate`, `watermark`, `compress`) and lack built-in on-device ML Kit OCR, OpenCV perspective/shadow removal, and AES-256 PDF password writing.
- **Decision:** Implement [`MainActivity.kt`](../pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/MainActivity.kt) + [`NativePdfEngine.kt`](../pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt) + [`DocVision.kt`](../pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/DocVision.kt) on Android via `com.procsctools.toolsapp/native` MethodChannel using **Apache PdfBox-Android**, **ML Kit Text Recognition**, **OpenCV 4.12.0**, **DocAligner LC100 ONNX**, and **ZXing**, while routing iOS/macOS/Linux cleanly through `PdfrxBackend` fallbacks.
- **Consequences:** Android users get native-speed lossless vector PDF tools and live AI scanner parity; CI injects `android_native/` into generated `android/` runners automatically.

---

## ADR-003: File-Path IPC & Decimated YUV to Respect Android's 1 MB Binder Limit
- **Status:** Accepted (`v3.0.0`)
- **Context:** Passing multi-megabyte PDFs, scanned photos, or 1080p YUV camera buffers directly over Flutter `MethodChannel` risks `TransactionTooLargeException` (Android Binder ~1 MB transaction cap).
- **Decision:** All heavy PDF/image methods (`runSingleInOut`, `runMultiInOut`, `runSplitOut`, `buildScanPdf`, `processScanImage`, `detectScanFile`) exchange **temporary file paths** on disk instead of raw byte arrays. Live camera stream detection (`_decimateYuv`) downsamples YUV frames to `<= 540px` width in Dart (~250 KB) before IPC.
- **Consequences:** Zero Binder crashes even on 50-page high-DPI PDFs or 12MP camera photos.

---

## ADR-004: Dark Red (`Crimson & Wine`) Visual Brand Identity
- **Status:** Accepted (`v3.0.0`)
- **Context:** User requested switching the entire UI theme and all icons from Tangerine dark orange (`#FF5C34`) to cohesive **Dark Red** matching the crimson crown launcher icon.
- **Decision:** Standardize `BrandColors.crimson` (`#B91C1C` light, `#DC2626` dark/scanner accent), `BrandColors.cherry` (`#2B0B10`), and `BrandColors.cool` (`#FDE8EA`) across `AppPalette` and `ScanUiColors`, applying `c.accent` to tool/action/settings icons and crisp `Colors.white` for icons rendered on top of `c.accent` or `c.hero`.
- **Consequences:** Strong contrast in both light and dark counter environments with zero orange accents left in screens.

---

## ADR-005: Local SQLite (`WAL`) with Strict Integer Paise for CSC Business Data
- **Status:** Proposed for `v3.1.0`
- **Context:** Scaling to 100+ CSC tools includes managing thousands of customers, work orders, udhar/khata entries, cashbook records, and invoices. Flat JSON files do not provide relational integrity, indexed search, or crash-safe atomic ledger transactions.
- **Decision:** Keep local files/scans in `StorageManager` (`PDF Tools/` & `scans/`), and store relational CSC business records in **SQLite** (`PRAGMA foreign_keys = ON`, `PRAGMA journal_mode = WAL`, transactional updates, integer `user_version` migrations), storing ALL monetary amounts strictly as **`INTEGER` paise**.
- **Consequences:** Instant filtered queries across 10k+ customer jobs/khata entries, atomic invoice-to-khata commits, and exact ₹0.00 rounding accuracy.

---

## ADR-006: Live Localization (`EN / HI / Hinglish`) & Unicode TrueType Font Embedding in PDFs
- **Status:** Accepted (`v3.1.0` Rollout)
- **Context:** Most Indian CSC operators switch fluently between English technical terms, Hindi (Devanagari), and Hinglish (e.g., `"Khata / बकाया"`, `"Receipt निकालें"`). Standard PDF Type1 Helvetica cannot render Devanagari characters.
- **Decision:** Use structured app localizations supporting `en`, `hi`, and `en_IN` (Hinglish) for UI copy, and bundle `NotoSansDevanagari-Regular.ttf` in `assets/fonts/` for Unicode PDF invoice, affidavit, and notice generation.
- **Consequences:** Customer-facing Hindi & bilingual receipts print accurately offline without missing glyph boxes (`□□□`).

---

## ADR-007: Mandatory Documentation Sync Governance
- **Status:** Accepted (Permanent)
- **Context:** Multi-session AI-assisted development across 100+ tools risks schema drift, forgotten domain rules, and broken documentation links.
- **Decision:** Enforce root `AGENTS.md` + `CLAUDE.md` + `GEMINI.md` + `.github/copilot-instructions.md` requiring pre-reads and same-commit `.md` + `CHANGELOG.md` updates for any design, logic, schema, route, or feature modification.
- **Consequences:** Single source of truth stays accurate across every milestone toward 108+ tools.
