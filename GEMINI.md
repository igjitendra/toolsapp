# Gemini / Antigravity Instructions — ProCscTools

This file defines mandatory workspace entry instructions for Gemini and Antigravity agents working on **ProCscTools**.

## Required Reading & Rule Binding
- **Primary Governance:** Always read and obey [`AGENTS.md`](AGENTS.md) and [`docs/AI_WORKFLOW.md`](docs/AI_WORKFLOW.md) before designing or editing any file.
- **Native App UI/UX Only:** Never copy web tool UI/UX, CSS layouts, or website colors when adding tools from `procsctools.in` — always build with ProCscTools' native UI/UX kit (`GlowSurface`, `GroupCard`, `ListRow`, `SegmentedPill`, `AppBtn`) and Dark Red theme tokens.
- **Documentation Index:** Start navigation at [`docs/README.md`](docs/README.md) and check [`docs/PROJECT_STATUS.md`](docs/PROJECT_STATUS.md) for current verified code vs roadmap items.

## Mandatory Documentation Sync Rule
Whenever you modify **UI/Design, Business Logic/Formulas, Database Tables/Migrations, Routes/Navigation, Tool Catalog/Features, Security/Backup, or Localization**:
1. Update the corresponding `.md` specification files in [`docs/`](docs/) during the same task.
2. Record the change in [`docs/CHANGELOG.md`](docs/CHANGELOG.md) and update [`docs/PROJECT_STATUS.md`](docs/PROJECT_STATUS.md).
3. Verify zero broken relative links, zero leftover orange hex codes, valid `Mdi.*` icons, strict integer paise arithmetic for money, and passing `dart analyze` + `dart test` / CI APK builds.
