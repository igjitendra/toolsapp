# Known Issues & Technical Debt Log (`docs/KNOWN_ISSUES.md`)

Active defects, environment caveats, and prioritized technical debt for **ProCscTools**.

---

## Active Tracked Items

| ID | Severity | Component | Description | Status / Mitigation |
|---|---|---|---|---|
| **ISS-001** | Medium | Android On-Device QA | Physical Android phone verification pending for the latest `v3.0.0` Native Android bridge (`PDFBox`/`OpenCV`/`DocAligner`) + Dark Red theme build (`ece2184`). | CI release APK compiled & uploaded cleanly (`run 46382194413`); schedule on-device regression across Scanner, Passport Studio, OCR, and PDF tools. |
| **ISS-002** | Low | Static Analysis Hygiene | `.github/workflows/build-apk.yml` currently sets `continue-on-error: true` on `flutter analyze --no-fatal-infos`. | Keep `--no-fatal-infos` clean across touched files; tighten to blocking once legacy deprecation infos are cleared. |
| **ISS-003** | Medium | PDF Hindi Support | Current `watermark` and `pageNumbers` tools use WinAnsi Latin-1 filtering and reject Devanagari text cleanly via `failUser`. | Will be resolved alongside Unicode `NotoSansDevanagari` PDF font embedding in `v3.2.0` ([`FONT_AND_SCRIPT_SUPPORT.md`](FONT_AND_SCRIPT_SUPPORT.md)). |
| **ISS-004** | Low | Multi-Language Strings | Current `v3.0.0` Flutter UI strings are hardcoded English literals in widget trees. | Extract into ARB / trilingual localization dictionary (`EN / HI / Hinglish`) starting `v3.1.0` ([`LOCALIZATION_I18N.md`](LOCALIZATION_I18N.md)). |
| **ISS-005** | Low | Desktop & Windows CI | Current CI builds only Android APK; Windows, macOS, and Linux release jobs are not yet configured in `.github/workflows/`. | Add desktop build workflows in `v3.1.0+` ([`BUILD_RELEASE.md`](BUILD_RELEASE.md)). |
| **ISS-006** | Medium | CameraX Lint Check | `camera_android_camerax` triggered Android LintVital crashes under release builds; `lintVital*` tasks are disabled in CI Gradle config. | Re-enable `lintVital` cleanly once `camera_android_camerax` / AGP upstream fixes the lint detector crash. |

---

## Issue Reporting Template

When logging a new issue here, include:
```markdown
| **ISS-XXX** | High/Medium/Low | Module Name | Clear symptom + exact file/line + reproduction step | Assigned Milestone / Workaround |
```
