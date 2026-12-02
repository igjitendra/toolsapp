# GitHub Copilot Repository Instructions — ProCscTools

You are assisting on **ProCscTools** (`com.procsctools.toolsapp`), an offline-first Flutter + Dart + Android Native CSC Work Management & PDF Tools app located in `pro_csc_tools/`.

## Mandatory Rules
1. Read and follow [`../AGENTS.md`](../AGENTS.md) and [`../docs/AI_WORKFLOW.md`](../docs/AI_WORKFLOW.md) before suggesting or editing code.
2. Active source code is in `pro_csc_tools/` (`packages/pro_csc_core/`, `lib/`, `android_native/`). Treat root `app/` as legacy read-only Kotlin reference.
3. **Mandatory Documentation Sync Rule:** Any code change affecting **Design, Domain/Business Logic, SQLite Schema, Routes/Deep Links, Features/Tool Catalog, Security/Backup, or Localization** MUST update the corresponding `.md` files in `docs/` and [`../docs/CHANGELOG.md`](../docs/CHANGELOG.md) in the same change.
4. Store all money values in **integer paise (`int`)** — never use `double` for currency.
5. Use ProCscTools' native App UI/UX & Dark Red palette tokens (`c.accent`, `BrandColors.crimson`, `BrandColors.cherry`, `BrandColors.cool`, `ScanUiColors`) — never copy website UI/UX or web color schemes — and verify all `Mdi.*` icon codepoints in `pro_csc_tools/lib/app/icons.dart`.
6. Use `.clamp(...).toInt()` whenever assigning a clamped value to an `int` or `Uint8List`.
