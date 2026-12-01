# ProCscTools Documentation Index (`docs/README.md`)

Central index of all permanent architecture, product, schema, design, localization, QA, and release documents for **ProCscTools** (`com.procsctools.toolsapp`).

> **Rule for AI & Human Contributors:** Always read [`../AGENTS.md`](../AGENTS.md), this index, and [`PROJECT_STATUS.md`](PROJECT_STATUS.md) before modifying code. Keep docs and [`CHANGELOG.md`](CHANGELOG.md) synchronized with every change.

---

## A. Governance & Agent Entry Files

| Document | Purpose |
|---|---|
| [`../README.md`](../README.md) | Repository overview, quick start commands, and directory layout. |
| [`../AGENTS.md`](../AGENTS.md) | Permanent rules, domain invariants, money precision, and Mandatory Documentation Sync Rule. |
| [`../CLAUDE.md`](../CLAUDE.md) | Claude Code workspace entry rules pointing to `AGENTS.md`. |
| [`../GEMINI.md`](../GEMINI.md) | Gemini / Antigravity entry rules pointing to `AGENTS.md`. |
| [`../.github/copilot-instructions.md`](../.github/copilot-instructions.md) | GitHub Copilot repository rules pointing to `AGENTS.md`. |
| [`AI_WORKFLOW.md`](AI_WORKFLOW.md) | Mandatory 6-step Plan → Read → Code → Test → Sync Docs workflow for AI agents. |

---

## B. Product, Domain & Planning

| Document | Summary |
|---|---|
| [`PROJECT_OVERVIEW.md`](PROJECT_OVERVIEW.md) | Vision, Indian CSC operator problem statement, target users, and platform scope. |
| [`PRODUCT_REQUIREMENTS.md`](PRODUCT_REQUIREMENTS.md) | Complete PRD across v3.0 live baseline and v3.1–v4.0 CSC expansion, functional & NFR acceptance criteria. |
| [`FEATURES.md`](FEATURES.md) | Full 108-tool catalog (32 Live + 76 Planned CSC tools) organized across 12 categories with status & input types. |
| [`DOMAIN_RULES.md`](DOMAIN_RULES.md) | Non-negotiable CSC business rules, paise money precision, govt form photo specs, Aadhaar masking, PDF invariants. |
| [`DECISIONS.md`](DECISIONS.md) | Architecture Decision Records (ADR-001 to ADR-008) documenting Flutter, Core, Native Android, SQLite, & Theme choices. |
| [`ROADMAP.md`](ROADMAP.md) | Phased milestone plan from v3.0.0 baseline to v4.0.0 (100+ Tools + Full CSC Desk + Multi-language). |
| [`KNOWN_CONSTRAINTS.md`](KNOWN_CONSTRAINTS.md) | Hard technical & product limits (1 MB Binder IPC, desktop deps, WinAnsi vs TTF fonts, offline constraints). |
| [`KNOWN_ISSUES.md`](KNOWN_ISSUES.md) | Active tracked issues, technical debt items, and triage template. |
| [`TOOL_AUDIT_AND_ANIMATION_LOG.md`](TOOL_AUDIT_AND_ANIMATION_LOG.md) | One-by-one 32-tool audit tracker, exact defects/fixes, and smooth animation parity log (read first!). |
| [`PROJECT_STATUS.md`](PROJECT_STATUS.md) | Live verified build/CI status, passing tests, and module readiness tracker. |
| [`CHANGELOG.md`](CHANGELOG.md) | Keep-a-Changelog release history starting from v0.1.0 through v3.0.0 and `[Unreleased]`. |

---

## C. Architecture, Schema, Security & Sync

| Document | Summary |
|---|---|
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | Modular architecture (`pro_csc_core`, Flutter UI, `NativeAndroid` bridge, planned SQLite DAOs) + Mermaid diagram. |
| [`TECH_STACK.md`](TECH_STACK.md) | Approved Dart, Flutter, and Android Kotlin/C++ packages and dependency governance policy. |
| [`DATABASE_SCHEMA.md`](DATABASE_SCHEMA.md) | Complete SQLite schema (10 CSC tables, PK/FK/`ON DELETE`, indexes, WAL PRAGMAs, migrations, Mermaid ER diagram). |
| [`SECURITY.md`](SECURITY.md) | App PIN/Biometric lock, salted PBKDF2 hashing, AES-256-GCM backup/vault encryption, PDF encryption. |
| [`PRIVACY_SECURITY.md`](PRIVACY_SECURITY.md) | Minimal permission justification matrix (`CAMERA`, storage, notifications, `drive.file`) and PII handling rules. |
| [`PRIVACY_POLICY.md`](PRIVACY_POLICY.md) | User-facing plain-language Privacy Policy aligned with Play Store & in-app ConsentScreen. |
| [`BACKUP_RESTORE.md`](BACKUP_RESTORE.md) | 2-way Google Drive sync (`DriveSyncManager`), encrypted `.cscbak` bundle spec, LWW conflict resolution & restore flow. |

---

## D. UI/UX, Navigation, Flows & Localization

| Document | Summary |
|---|---|
| [`DESIGN_SYSTEM.md`](DESIGN_SYSTEM.md) | Dark Red theme tokens (`crimson` `#B91C1C` / `#DC2626`, `cherry` `#2B0B10`), typography, radii, MDI icon rules. |
| [`UI_UX_GUIDELINES.md`](UI_UX_GUIDELINES.md) | Layout composition, clean microcopy guidelines, 48dp touch targets, empty states, feedback & error UX. |
| [`NAVIGATION.md`](NAVIGATION.md) | Tab navigation shell, modal routes, deep links, and complete Route-to-Screen mapping table. |
| [`USER_FLOWS.md`](USER_FLOWS.md) | End-to-end Mermaid flowcharts & sequence diagrams for Onboarding, Scan, Passport, Work Orders, Khata, Backup. |
| [`LOCALIZATION_I18N.md`](LOCALIZATION_I18N.md) | English, Hindi (Devanagari), and Hinglish localization architecture, formatting rules, and zero-hardcode policy. |
| [`FONT_AND_SCRIPT_SUPPORT.md`](FONT_AND_SCRIPT_SUPPORT.md) | Devanagari & Latin font stack (`Poppins`, `NotoSansDevanagari`, `Caveat`, `Mdi`) for UI and Unicode PDF generation. |
| [`TRANSLATION_WORKFLOW.md`](TRANSLATION_WORKFLOW.md) | Key naming rules, Hinglish tone guide, and `360x780` multi-script overflow QA checklist. |

---

## E. Testing, Release & Module Deep-Dive Specs

| Document | Summary |
|---|---|
| [`TESTING_QA.md`](TESTING_QA.md) | Unit test suite, widget `360x780` overflow tests, SQLite migration tests, R8 checks, and stress test plan. |
| [`BUILD_RELEASE.md`](BUILD_RELEASE.md) | Cross-platform versioning, GitHub Actions CI/CD, and multi-platform release checklist. |
| [`ANDROID_BUILD_RELEASE.md`](ANDROID_BUILD_RELEASE.md) | Android native Kotlin/OpenCV/PDFBox/MLKit build setup, ABI packaging, ProGuard/R8, and Play Store AAB guide. |
| [`SPEC_SCANNER_VISION.md`](SPEC_SCANNER_VISION.md) | Deep dive: CameraX YUV decimation, DocAligner ONNX + OpenCV detection, Crop loupe, Cleanup/Markup & OCR PDF. |
| [`SPEC_CSC_WORK_AND_KHATA.md`](SPEC_CSC_WORK_AND_KHATA.md) | Deep dive: Customer CRM, Token Queue, Work Order pipeline, Integer-Paise Khata/Billing & Thermal/A4 Receipts. |
| [`SPEC_PASSPORT_AND_ID_STUDIO.md`](SPEC_PASSPORT_AND_ID_STUDIO.md) | Deep dive: Passport Photo Studio (`PassportWorkingImage`, brush/flood BG, KB fit) + PVC Card print layouts. |
