# Testing, QA & Verification Strategy (`docs/TESTING_QA.md`)

**ProCscTools** enforces automated verification across the pure-Dart business engine (`pro_csc_core`), Flutter UI layouts, SQLite migrations, Android R8 release compilation, and real counter stress scenarios.

---

## 1. Test Pyramid & Commands

### Tier 1 — Pure-Dart Core Unit & Property Tests (Blocking CI)
```bash
cd pro_csc_tools/packages/pro_csc_core
dart pub get
dart analyze
dart test --reporter expanded
```
Covers [`pro_csc_core_test.dart`](../pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart):
- Tool catalog count invariant (`allTools` uniqueness, valid `section` indexes, no orphan workflow `step` definitions) + sequential workflow chains.
- Geometry & range parsers (`parsePageGroups`, `watermarkLayout`, `layoutScanPage` across `doc`/`book`/`id`/`card`/`whiteboard`).
- Pure-Dart image/DOCX/ZIP/PDF builders (`buildScanPdfBytes`, `processScanImageBytes`, `autoCropImageMargin`, `isNearBlankBitmap`).
- Passport studio engine (`preparePassportWorkingImage`, `renderPassportPhotoFromWorking`, `computePrintSheetPlan` uneven counts & multi-page overflow, `buildPassportSheetPdf`, `buildPassportSheetJpegs`, `encodeSinglePassportJpeg` KB fit).
- `StorageManager` CRUD, relinking & 3-way `DriveSyncManager` reconciliation.
- *(Planned `v3.1+`)* Integer paise GST/khata ledger invariants (`customer.balance_paise == SUM(entries)`), token counter sequences, KrutiDev↔Unicode map, and Land/Age calculators.

### Tier 2 — Flutter Static Analysis & Widget/Responsive Overflow Suite
```bash
cd pro_csc_tools
flutter analyze --no-fatal-infos
flutter test
```
- **Required Widget Viewport Gate (`360×780` & `textScaler = 1.2`):** Pump `HomeScreen`, `AllToolsScreen`, `FilesScreen`, `SettingsScreen`, `PassportPhotoScreen`, `ReviewScreen`, and planned CSC Desk / Khata screens at `Size(360, 780)` across both `lightPalette` and `darkPalette` and assert **0 overflow exceptions** and **0 missing `Mdi` codepoints**.
- **Color & Contrast Audit:** Verify zero orange legacy tokens (`FF5C34`, `FF6A45`) remain in codebase and icons inside `c.accent`/`c.hero` surfaces maintain crisp contrast.

### Tier 3 — SQLite Schema & Migration Tests (`v3.1.0+`)
- Test `v1` creation with `PRAGMA foreign_keys = ON` and `journal_mode = WAL`.
- Test FK enforcement (`ON DELETE RESTRICT` blocks deleting customer with unpaid khata or open work orders; `ON DELETE CASCADE` cleans `work_order_files` and `invoice_items`).
- Test `v(N-1) -> vN` incremental migrations on seeded databases preserving 100% of money balances in paise.

### Tier 4 — Stress & Performance Benchmarks
| Scenario | Target Metric | Verification |
|---|---|---|
| **10,000 Customers + 25,000 Khata Entries** | Customer search `< 40 ms`; balance aggregation exact to `0` paise | SQLite benchmark test |
| **50-Page High-Res PDF Merge / Compress** | Zero Binder `TransactionTooLargeException` or OOM | Android release R8 device run |
| **Live Scanner YUV Frame Loop** | Smooth `>= 25 fps` UI preview with throttled `detectLiveYuv` | Android device camera trace |
| **Multi-Page Print Sheet Generation (`24` copies)** | Completes `< 2s` cleanly without UI freeze | Isolate / async stress test |

---

## 2. CI Pipeline Gate ([`.github/workflows/build-apk.yml`](../.github/workflows/build-apk.yml))

Every push to `toolsapp/main` MUST complete all steps cleanly:
1. `Analyze & test pure-Dart core` (`dart analyze` + `dart test --reporter expanded`) — **hard fail on any error or test failure**
2. `Generate Android & platform runner files`
3. `Configure ProCscTools Android manifest, minSdk & native engines`
4. `Install Flutter packages & generate launcher icons`
5. `Analyze Flutter app (non-blocking warnings)`
6. `Build Android Release APK` (R8 `isMinifyEnabled = true`)
7. `Upload ProCscTools APK artifact` (`ProCscTools-APK`)
