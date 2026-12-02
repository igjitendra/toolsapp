# Claude Code Instructions — ProCscTools

Follow all permanent architecture, coding, testing, and documentation rules in [`AGENTS.md`](AGENTS.md).

## Required Workflow for Every Task
1. Before editing code, read [`AGENTS.md`](AGENTS.md), [`docs/README.md`](docs/README.md), [`docs/PROJECT_STATUS.md`](docs/PROJECT_STATUS.md), and the relevant docs in [`docs/`](docs/). Follow [`docs/AI_WORKFLOW.md`](docs/AI_WORKFLOW.md).
2. Keep active app development inside `pro_csc_tools/` (`packages/pro_csc_core/`, `lib/`, `android_native/`). Do not add features to legacy `app/`.
3. **Mandatory Documentation Sync Rule:** Any change to **Design, Business Logic, Database Schema, Routes, Features, Security, or Localization** MUST update the matching `.md` files in `docs/` and append an entry to [`docs/CHANGELOG.md`](docs/CHANGELOG.md) in the same task.
4. Enforce money-in-paise (`int` only), Dark Red palette tokens (`c.accent`), native App UI/UX only (never copy web tool UI/UX or web colors), verified `Mdi.*` glyphs, `.clamp().toInt()` typing, and Android Binder 1 MB path-based IPC limits.
