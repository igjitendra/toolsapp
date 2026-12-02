# AI Agent Operating Workflow (`docs/AI_WORKFLOW.md`)

Every AI coding agent (Claude Code, Gemini/Antigravity, Copilot, or human contributor using AI tools) MUST follow this deterministic 6-step workflow for every feature, bugfix, refactor, or UI update in **ProCscTools**.

```mermaid
flowchart LR
    A["1. Read Governance & Status<br/>AGENTS.md + docs/README.md<br/>+ docs/PROJECT_STATUS.md"] --> B["2. Read Target Specs<br/>SCHEMA / DOMAIN_RULES<br/>DESIGN / NAVIGATION"]
    B --> C["3. Plan & Check Invariants<br/>Paise int? Dark Red?<br/>Binder 1MB? Core vs UI?"]
    C --> D["4. Implement Cleanly<br/>Small modular diffs<br/>in pro_csc_tools/"]
    D --> E["5. Verify & Test<br/>dart analyze + dart test<br/>flutter analyze + CI APK"]
    E --> F["6. Sync Documentation<br/>Update .md specs +<br/>CHANGELOG.md + STATUS.md"]
```

---

## Step-by-Step Protocol

### Step 1: Pre-Read Before Touching Code
Before editing any source file, read:
- [`AGENTS.md`](../AGENTS.md)
- [`docs/README.md`](README.md)
- [`docs/PROJECT_STATUS.md`](PROJECT_STATUS.md)

Then open the exact domain documents for your task:
- **Adding a PDF / CSC Tool:** [`FEATURES.md`](FEATURES.md), [`DOMAIN_RULES.md`](DOMAIN_RULES.md), [`NAVIGATION.md`](NAVIGATION.md), [`DESIGN_SYSTEM.md`](DESIGN_SYSTEM.md)
- **Touching Database / Storage / Sync:** [`DATABASE_SCHEMA.md`](DATABASE_SCHEMA.md), [`BACKUP_RESTORE.md`](BACKUP_RESTORE.md), [`ARCHITECTURE.md`](ARCHITECTURE.md)
- **Touching Scanner / Passport / Android Native:** [`SPEC_SCANNER_VISION.md`](SPEC_SCANNER_VISION.md), [`SPEC_PASSPORT_AND_ID_STUDIO.md`](SPEC_PASSPORT_AND_ID_STUDIO.md), [`ANDROID_BUILD_RELEASE.md`](ANDROID_BUILD_RELEASE.md)
- **Touching CSC Khata / Work Orders / Billing:** [`SPEC_CSC_WORK_AND_KHATA.md`](SPEC_CSC_WORK_AND_KHATA.md), [`DATABASE_SCHEMA.md`](DATABASE_SCHEMA.md), [`FONT_AND_SCRIPT_SUPPORT.md`](FONT_AND_SCRIPT_SUPPORT.md)

### Step 2: Confirm Architectural Boundaries
Verify where code belongs:
- **Pure logic, validation, geometry, money ledger math, tool specs, storage serialization, SQL schema definitions, Drive sync:** `pro_csc_tools/packages/pro_csc_core/` (ZERO Flutter/Material imports).
- **Flutter UI, responsive layouts, state wiring (`AppState`), widgets (`Kit.kt`/`kit.dart`):** `pro_csc_tools/lib/app/` & `pro_csc_tools/lib/screens/`.
- **Platform MethodChannels & PDFium / desktop bridges:** `pro_csc_tools/lib/engine/` + `pro_csc_tools/android_native/`.
- **Legacy Kotlin module (`app/`):** Do NOT modify unless explicitly doing parity porting or cherry-picking upstream fixes.

### Step 3: Validate Domain & Technical Invariants
Check these gates before writing implementation code:
1. Money values are `int` (paise), never `double`.
2. Colors come from `PaletteScope.of(context)` / `BrandColors.*` / `ScanUiColors.*` (Dark Red palette, zero orange hex codes).
3. All `Mdi.*` icons exist in `pro_csc_tools/lib/app/icons.dart`.
4. Android `MethodChannel` payloads stay small (pass file paths, never raw PDF/image byte blobs over Binder).
5. Non-Latin (Devanagari/Hindi) PDF generation embeds a Unicode `.ttf` font.
6. New user-facing UI strings use localized keys (EN / HI / Hinglish).
7. New or ported tools NEVER copy web UI/UX or web colors — always implement using ProCscTools' native `kit.dart` UI/UX patterns and Dark Red theme tokens (`PaletteScope.of(context)`).

### Step 4: Implement Modular Code
- Make small, direct, cohesive edits matching repository style.
- Never duplicate PDF, crop, filter, or ledger calculation logic; extract shared helpers in `pro_csc_core`.
- Keep existing comments/docstrings intact unless code behavior changed.

### Step 5: Verify Thoroughly
Run all applicable checks after the final edit:
1. `cd pro_csc_tools/packages/pro_csc_core && dart pub get && dart analyze && dart test --reporter expanded`
2. `cd pro_csc_tools && flutter analyze --no-fatal-infos`
3. Verify CI `.github/workflows/build-apk.yml` finishes `completed / success` (when running in Termux/headless environments without local Flutter/Android SDK).

### Step 6: Mandatory Documentation Sync
Before concluding ANY task:
1. Update every affected `.md` file (`FEATURES.md`, `DATABASE_SCHEMA.md`, `NAVIGATION.md`, `DESIGN_SYSTEM.md`, `DOMAIN_RULES.md`, `KNOWN_ISSUES.md`, etc.).
2. Update [`PROJECT_STATUS.md`](PROJECT_STATUS.md) with exact test/build verification results (commit hash, run ID, pass/fail scope).
3. Add a concise entry under `[Unreleased]` (or release tag) in [`CHANGELOG.md`](CHANGELOG.md).
4. Verify zero broken relative links between `.md` files and zero unfinished placeholder markers.
