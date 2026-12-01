# ProCscTools — Tool-by-Tool Audit, Fixes & Smooth Animation Log

> **Purpose for AI & Human Developers:** Read this file BEFORE opening tool source files. Every audited tool records the exact problems found, root causes, files modified, and smooth animations restored (matching original Kotlin/Compose `app/`), so no future AI session needs to re-read the entire codebase.

**Last Updated:** `2026-12-01`  
**Audit Progress:** `32 / 32` tools audited & fixed (+ Shared Shell, Pickers & Startup — **COMPLETE**).

---

## 1. Shared Foundation & Smooth Animation Parity (vs. Original `app/`)

| Component | File(s) | Problems Found | Fixes & Animations Applied | Status |
|---|---|---|---|---|
| **App Launch & R8** | `.github/workflows/build-apk.yml`, `proguard-rules.pro`, `MainActivity.kt`, `main.dart` | Release APK crashed back to phone Home screen on launch (`isMinifyEnabled = true` stripped Flutter/plugin classes; unguarded `PDFBoxResourceLoader.init` & `pdfrxFlutterInitialize`). | Disabled R8 minification (`isMinifyEnabled = false`, `isShrinkResources = false`), added full keep rules, wrapped `PDFBoxResourceLoader.init` & `pdfrxFlutterInitialize` + `state.init()` in safe error guards. | **Fixed** |
| **Navigation & Tab Animations** | `pro_csc_tools/lib/main.dart` | `MaterialPageRoute` had no emphasized transitions; bottom nav pill snapped instead of sliding; tab switch & resume draft bar popped instantly. | Added `_smoothSlideRoute` (`360ms`, `Cubic(0.22, 1.0, 0.36, 1.0)`), `_modalSlideUpRoute` for Scanner, directional `_AnimatedTabBody`, gliding `_MobileNavPill` (`AnimatedPositioned` `280ms easeOutBack`), and animated `_ResumeBar`. | **Fixed** |
| **Shared Controls** | `pro_csc_tools/lib/app/kit.dart` | `SegmentedPill` faded each tab individually instead of sliding like `app/Kit.kt`; tool errors/results appeared abruptly. | Upgraded `SegmentedPill` to glide smoothly with `LayoutBuilder` + `AnimatedPositioned` (`240ms easeOutCubic`); added `SmoothReveal` (`AnimatedSize` + `AnimatedSwitcher`). | **Fixed** |
| **Image & File Pickers** | `pro_csc_tools/lib/engine/platform_services.dart` | `ImagePicker` failed/returned unreadable paths on some Android OEMs without `FilePicker` fallback; `File(x.path).lengthSync()` crashed on non-file URIs. | Added `_materializeXFile` & `_materializePlatformFile` temp-file materialization, automatic `FilePicker` fallback (`pickImageFiles`) on `ImagePicker` error, and removed unused `cross_file` import. | **Fixed** |
| **Shared Tool Runner Screen** | `pro_csc_tools/lib/screens/tool_screen.dart` | `_pickFromDevice` and `_pickFromAppFiles` had no `try/catch`, failing silently; errors/results appeared abruptly. | Added `try/catch` (`UserError` & general exceptions) surfacing into `_error`, plus `SmoothReveal` for error & saved-files cards. | **Fixed** |

---

## 2. One-by-One 32-Tool Audit Tracker

| # | Sec | Tool ID | Title | Audit Status | Key Findings / Next Action |
|---|---|---|---|---|---|
| 1 | 0 | `scan` | Scan Document | **Fixed** | See Section 3.1 (`scanner_screen.dart`) |
| 2 | 0 | `passportPhoto` | Passport Photo Print | **Fixed** | See Section 3.2 (`passport_photo_screen.dart`, `passport_ops.dart`) |
| 3 | 1 | `merge` | Merge PDFs | **Fixed** | See Section 3.3 (`tool_screen.dart`, `NativePdfEngine.kt`, `pdfrx_backend.dart`) |
| 4 | 1 | `alternate` | Alternate & Mix PDF | **Fixed** | See Section 3.4 (`tool_screen.dart`, `NativePdfEngine.kt`, `pdfrx_backend.dart`) |
| 5 | 1 | `split` | Split PDF | **Fixed** | See Section 3.5 (`geometry.dart`, `backend.dart`, `NativePdfEngine.kt`, `tool_screen.dart`) |
| 6 | 1 | `splitText` | Split PDF by Text | **Fixed** | See Section 3.6 (`backend.dart`, `NativePdfEngine.kt`, `tool_screen.dart`) |
| 7 | 1 | `splitBookmarks` | Split PDF by Bookmarks | **Fixed** | See Section 3.7 (`backend.dart`, `NativePdfEngine.kt`) |
| 8 | 1 | `splitHalf` | Split PDF in Half | **Fixed** | See Section 3.8 (`NativePdfEngine.kt`, `pdfrx_backend.dart`, `tool_screen.dart`) |
| 9 | 1 | `splitSize` | Split PDF by Size | **Fixed** | See Section 3.9 (`NativePdfEngine.kt`, `pdfrx_backend.dart`) |
| 10 | 1 | `zip` | PDF to ZIP | **Fixed** | See Section 3.10 (`pure_ops.dart`, `platform_services.dart`) |
| 11 | 2 | `organize` | Organize Pages | **Fixed** | See Section 3.11 (`page_editors.dart`, `backend.dart`, `NativePdfEngine.kt`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 12 | 2 | `rotate` | Rotate PDF | **Fixed** | See Section 3.12 (`NativePdfEngine.kt`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 13 | 2 | `flip` | Flip PDF | **Fixed** | See Section 3.13 (`NativePdfEngine.kt`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 14 | 2 | `nup` | Multiple Pages Per Sheet | **Fixed** | See Section 3.14 (`NativePdfEngine.kt`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 15 | 2 | `crop` | Crop & Resize | **Fixed** | See Section 3.15 (`page_editors.dart`, `NativePdfEngine.kt`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 16 | 2 | `removeBlankPages` | Remove Blank Pages | **Fixed** | See Section 3.16 (`NativePdfEngine.kt`, `pdfrx_backend.dart`, `pure_ops.dart`, `pro_csc_core_test.dart`) |
| 17 | 3 | `fillSign` | Fill & Sign | **Fixed** | See Section 3.17 (`page_editors.dart`, `NativePdfEngine.kt`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 18 | 3 | `watermark` | Add Watermark | **Fixed** | See Section 3.18 (`page_editors.dart`, `NativePdfEngine.kt`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 19 | 3 | `pageNumbers` | Add Page Numbers | **Fixed** | See Section 3.19 (`NativePdfEngine.kt`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 20 | 3 | `redact` | Redact PDF | **Fixed** | See Section 3.20 (`page_editors.dart`, `NativePdfEngine.kt`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 21 | 3 | `metadata` | Edit PDF Details | **Fixed** | See Section 3.21 (`page_editors.dart`, `pure_ops.dart`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 22 | 3 | `qrPdf` | QR Stamp on PDF | **Fixed** | See Section 3.22 (`NativePdfEngine.kt`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 23 | 4 | `compress` | Compress PDF | **Fixed** | See Section 3.23 (`NativePdfEngine.kt`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 24 | 4 | `ocr` | OCR Scanned PDF | **Fixed** | See Section 3.24 (`NativePdfEngine.kt`, `platform_services.dart`, `pro_csc_core_test.dart`) |
| 25 | 4 | `unlock` | Remove Password | **Fixed** | See Section 3.25 (`NativePdfEngine.kt`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 26 | 4 | `password` | Set Password | **Fixed** | See Section 3.26 (`tool_screen.dart`, `platform_services.dart`, `NativePdfEngine.kt`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 27 | 5 | `imagesToPdf` | Images to PDF | **Fixed** | See Section 3.27 (`pure_ops.dart`, `pro_csc_core_test.dart`) |
| 28 | 5 | `pdfToImages` | PDF to Images | **Fixed** | See Section 3.28 (`backend.dart`, `pdfrx_backend.dart`, `pro_csc_core_test.dart`) |
| 29 | 5 | `pdfToText` | PDF to Text / Markdown | **Fixed** | See Section 3.29 (`backend.dart`, `pro_csc_core_test.dart`) |
| 30 | 5 | `pdfToDocx` | PDF to Word (.docx) | **Fixed** | See Section 3.30 (`pure_ops.dart`, `backend.dart`, `pro_csc_core_test.dart`) |
| 31 | 5 | `comparePdfs` | Compare PDFs | **Fixed** | See Section 3.31 (`pure_ops.dart`, `backend.dart`, `pro_csc_core_test.dart`) |
| 32 | 6 | `workflow` | PDF Workflow Builder | **Fixed** | See Section 3.32 (`page_editors.dart`, `backend.dart`, `pro_csc_core_test.dart`) |

---

## 3. Detailed Tool Audit Notes

### 3.1 Tool #1 — `scan` (`Scan Document`)
- **Files:** `pro_csc_tools/lib/screens/scanner_screen.dart`, `review_screen.dart`, `scan_editors.dart`, `DocVision.kt`, `PageDetector.kt`, `DocModel.kt`
- **Problems Found:**
  1. `_importPhotos` had no `try/catch`, failing silently when image selection/decoding threw; `_captureCamera` swallowed exceptions silently (`catch (_) {}`).
  2. Missing `PopScope` on `ScannerScreen` allowed system Back button during Capture to discard dirty scan pages without running `_leave()` save prompt.
  3. Capture ↔ Review switch and shutter flash snapped instantaneously without animation.
- **Fixes Applied:**
  1. Added `try/catch` with visible `SnackBar` errors to `_captureCamera` and `_importPhotos` (plus `PlatformFiles.pickImages` fallback).
  2. Wrapped `ScannerScreen` in `PopScope(canPop: false)` routing Back cleanly through Capture→Review or `_leave()`.
  3. Added `AnimatedSwitcher` (`280ms` emphasized slide+fade) between Capture & `ReviewScreen`, plus `AnimatedOpacity` (`140ms`) on `_shutterFlash`.
- **Remaining Check:** Review `review_screen.dart` & `scan_editors.dart` edge cases when scanning multi-page batches on low-RAM Android devices.

### 3.2 Tool #2 — `passportPhoto` (`Passport Photo Print`)
- **Files:** `pro_csc_tools/lib/screens/passport_photo_screen.dart`, `pro_csc_core/lib/src/passport_ops.dart`, `DocVision.kt`, `MainActivity.kt`, `native_bridge.dart`, `platform_services.dart`
- **Problems Found:**
  1. **Photo selection failed on some Android devices:** `_pickPhotos` had no `try/catch`, `_buildEmptySource` didn't display `_statusMsg` or fit on compact screens, and `ImagePicker` had no fallback to `FilePicker`.
  2. **Slider/pan lag:** Every slider drag re-decoded full source bytes twice and encoded JPEGs synchronously on the UI thread.
  3. **Limited copies & single-page truncation:** Only `[4, 6, 8, 12, Max]` chips existed; excess copies dropped silently after 1 page.
  4. **Background & border gaps:** Swatches didn't enable BG cleanup; flood mask failed on non-plain rooms/outdoor scenes; border lacked thickness slider & color choices.
  5. **Release AOT Isolate crash on Android (`Illegal argument in isolate message: object is unsendable ... _AsyncCompleter / WidgetsFlutterBinding`):** Inline `Isolate.run(() { ... })` closures inside `_PassportPhotoScreenState` instance methods captured the enclosing `State` / `BuildContext` scope in release builds, crashing immediately upon loading any photo.
- **Fixes Applied:**
  1. Added `_materializeXFile`, automatic `FilePicker` fallback, **Browse Device Files** button, scrollable empty state, and `SnackBar` + inline error display.
  2. Added `PassportWorkingImage` (`preparePassportWorkingImage`), single-flight top-level Isolate workers (`_isolatePrepareSlots`, `_isolateRenderFromWorking`, `_isolateEncodeWorkingJpg`, `_isolateBuildSheetPdf`, `_isolateBuildSheetJpegs`, `_isolateRenderSinglePassport`) so zero `State`/`WidgetsFlutterBinding` references enter isolates, plus `RawImage` (`ui.Image`), GPU `ColorFilter.matrix` live sliders, 2-finger pinch-to-zoom, and concise single-line `_statusMsg` formatting.
  3. Added `− / +` stepper, tappable custom-number dialog (`1–200`), quick chips, and multi-page `PrintSheetPlan` + `buildPassportSheetPdf` / `buildPassportSheetJpegs`.
  4. Added offline **ML Kit Selfie Segmentation** (`DocVision.segmentPortrait` + `PassportMaskPlane` + `computeAutoFaceCrop` "Auto Fit Face to Oval"), improved feathered flood mask, custom BG palette, and 0.0–2.0 mm Border thickness + color swatches.

### 3.3 Tool #3 — `merge` (`Merge PDFs`)
- **Files:** `pro_csc_tools/lib/screens/tool_screen.dart`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/packages/pro_csc_core/lib/src/backend.dart`
- **Problems Found:**
  1. Reordering PDFs via up/down buttons in `ToolScreen` did not call `_autosaveDraft()` or reset stale `_results`, lacked order numbers (`1, 2, 3`), and lacked drag-to-reorder animation (`app/ToolScreen.kt` parity).
  2. `_addPickedPdfs` prompted for a password even on owner-locked PDFs (empty open password) and failed after 1 wrong attempt instead of letting the user retry; `_execute` did not check whether resumed draft file paths still existed on disk.
  3. `NativePdfEngine.mergePdfs` and `PdfrxBackend.mergePdfs` lacked empty-list / zero-page checks.
- **Fixes Applied:**
  1. Added `ReorderableListView.builder` with `Mdi.drag` handle, `1, 2, 3` order numbers, up/down chevrons, `_results = []` reset, and `_autosaveDraft()` on reorder in `ToolScreen`.
  2. Added silent empty-password unlock check (`unlockPdf(bytes, '')`) for owner-locked PDFs, password retry loop on wrong password, and `File.existsSync()` check in `_execute`.
  3. Added explicit empty/0-page `failUser` / `NativeUserError` guards in `NativePdfEngine.mergePdfs` and `PdfrxBackend.mergePdfs`.

### 3.4 Tool #4 — `alternate` (`Alternate & Mix PDF`)
- **Files:** `pro_csc_tools/lib/screens/tool_screen.dart`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/packages/pro_csc_core/lib/src/backend.dart`
- **Problems Found:**
  1. Shared the same `ToolScreen` multi-PDF reorder, draft-autosave, owner-lock password prompt, and missing-draft-file gaps as `merge`.
  2. `NativePdfEngine.alternatePdfs` and `PdfrxBackend.alternatePdfs` lacked empty-input / zero-page validation.
- **Fixes Applied:**
  1. Resolved via the `ToolScreen` multi-file `ReorderableListView`, silent owner-lock unlock, retry password loop, and missing-file check.
  2. Verified `reverse` option (`o.flag('reverse')`) reverses pages of files at `index > 0` identically across `NativePdfEngine.alternatePdfs` and `PdfrxBackend.alternatePdfs`, and added explicit empty/0-page guards.

### 3.5 Tool #5 — `split` (`Split PDF`)
- **Files:** `pro_csc_tools/packages/pro_csc_core/lib/src/geometry.dart`, `backend.dart`, `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/screens/tool_screen.dart`
- **Problems Found:**
  1. `parseRanges` (in both `geometry.dart` and `NativePdfEngine.kt`) silently coerced malformed tokens like `"-3"`, `"0-2"`, `"1-3-5"`, or `"abc"` instead of throwing `UserError`; 0-page PDFs could produce empty `outs` causing `outs.first` crash in Preview.
  2. In `OptionsList` (`tool_screen.dart`), `TextOpt.stripPattern` stripped invalid characters only in `opts` without blocking them in the `TextFormField` (`initialValue`), leaving rejected characters visible on screen; conditional `ranges` field snapped abruptly without animation.
- **Fixes Applied:**
  1. Hardened `parseRanges` in both `geometry.dart` and `NativePdfEngine.kt` (added tests in `pro_csc_core_test.dart`), plus `total <= 0` / `outs.isEmpty` guards.
  2. Upgraded `OptionsList` with `FilteringTextInputFormatter.deny(stripPattern)`, `SmoothReveal` (`AnimatedSize` + slide/fade) for conditional options, gliding `SegmentedPill` for short 2–3 choices (`Split into`), and removed duplicate label above `ToggleOpt`.

### 3.6 Tool #6 — `splitText` (`Split PDF by Text`)
- **Files:** `pro_csc_tools/packages/pro_csc_core/lib/src/backend.dart`, `NativePdfEngine.kt`, `pdfrx_backend.dart`, `tool_screen.dart`
- **Problems Found:**
  1. Verified page-by-page `PDFTextStripper` (`NativePdfEngine.extractPageTexts`) and `pdfrx` fallback (`p.loadText()`), whitespace normalization (`_norm`), and clear scanned-PDF OCR guidance when 0 hits.
- **Fixes Applied:**
  1. Benefits from `OptionsList` `SmoothReveal` and `outs.isEmpty` guard in `ToolScreen`.

### 3.7 Tool #7 — `splitBookmarks` (`Split PDF by Bookmarks`)
- **Files:** `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/packages/pro_csc_core/lib/src/backend.dart`
- **Problems Found:**
  1. `NativePdfEngine.extractBookmarks` only traversed top-level `item.nextSibling`, ignoring nested child bookmarks (`item.firstChild`) — whereas `PdfrxBackend` walked children recursively. PDFs with a single top-level root bookmark ("Book Title" -> chapters) failed to split by chapters on Android.
  2. `splitBookmarks` did not filter out-of-range bookmark page indices or guard `groups.isEmpty`.
- **Fixes Applied:**
  1. Updated `NativePdfEngine.extractBookmarks` to traverse `firstChild` and `nextSibling` recursively with a 10,000-node cycle guard.
  2. Filtered bookmark indices to `0 <= idx < total` and added `groups.isEmpty` user-friendly error in `backend.dart`.

### 3.8 Tool #8 — `splitHalf` (`Split PDF in Half`)
- **Files:** `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/lib/screens/tool_screen.dart`
- **Problems Found:**
  1. Missing empty-page (`0` pages) guard when running `vertical` / `horizontal` slice mode on damaged/empty PDFs.
- **Fixes Applied:**
  1. Added `if (n <= 0)` / `if (src.pages.isEmpty)` error guards in both `NativePdfEngine.splitHalf` and `PdfrxBackend.splitHalf`.
  2. Verified `unrotate` display-to-PDF coordinate mapping matches page `/Rotate`, and `OptionsList` now renders `How to split` with the smooth gliding `SegmentedPill`.

### 3.9 Tool #9 — `splitSize` (`Split PDF by Size`)
- **Files:** `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`
- **Problems Found:**
  1. 0-page PDFs produced an empty `outList` (`[]`) instead of a clean user error; `maxMb` strings with surrounding whitespace were not trimmed before parsing.
- **Fixes Applied:**
  1. Added `maxMb.trim()` and `if (numberOfPages <= 0)` / `if (src.pages.isEmpty)` guards in both `NativePdfEngine.splitBySize` and `PdfrxBackend.splitBySize`.

### 3.10 Tool #10 — `zip` (`PDF to ZIP`)
- **Files:** `pro_csc_tools/packages/pro_csc_core/lib/src/pure_ops.dart`, `pro_csc_tools/lib/engine/platform_services.dart`, `pro_csc_tools/lib/screens/tool_screen.dart`
- **Problems Found:**
  1. **Critical Android launch crash on opening saved `.zip` (and any non-PDF saved file like `.docx`, `.txt`, `.jpg`):** `PlatformFiles.openExternally(path)` called `launchUrl(Uri.file(path), ...)` on Android, which throws `FileUriExposedException` on Android 7+ instead of opening a share/viewer sheet via `FileProvider`.
  2. `zipNamedFiles` lacked empty-list validation and used a single-pass collision rename (`'${i + 1}-${f.name}'`) that could collide if an input was already prefixed.
- **Fixes Applied:**
  1. Updated `PlatformFiles.openExternally` to use `shareFile(path)` (`share_plus` `FileProvider` `content://` URI) on Android and wrapped non-Linux/macOS `launchUrl` in `try/catch` fallback to `shareFile`.
  2. Added empty check and deterministic counter deduplication in `zipNamedFiles` (`pure_ops.dart`).

### 3.11 Tool #11 — `organize` (`Organize Pages`)
- **Files:** `pro_csc_tools/lib/screens/page_editors.dart`, `pro_csc_tools/packages/pro_csc_core/lib/src/backend.dart`, `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. **Stale async & file-switch bugs (`_OrganizeEditor`):** `didUpdateWidget` checked `existing.isEmpty` instead of resetting `order` when switching PDFs, causing out-of-range page indices or missing pages from the previous file; stale async `_load()` loops could write old thumbnails after switching or clearing files; clearing `file` left old `_count`/`_thumbs`.
  2. **Missing smooth `app/` animations & reorder affordances (`_OrganizeEditor`):** Page rotation snapped instantly via `RotatedBox` without `270 -> 360` monotonic turn animation; page delete snapped opacity without animation; there was no angle indicator badge, no drag-and-drop grid reorder, and only a move-left button (`chevronLeft`) with no move-right (`chevronRight`) button.
  3. **Premature submit & backend bounds issues:** Submitting before `_load()` populated `opts['order']` passed `raw = []` and failed with `"Keep at least one page."` instead of falling back to identity order `[0..count-1]`; `NativePdfEngine.organizePages` and `PdfrxBackend.organizePages` lacked `0`-page guards, index bounds validation, and negative rotation modulo normalization (`((rot % 360) + 360) % 360`).
- **Fixes Applied & Animations Restored:**
  1. `_OrganizeEditor` (`page_editors.dart`): added `_loadGen` cancellation guard, `count <= 0` guard, state reset on `file == null`, `resetOrder: true` on file path change, invalid/stale `order` validation, `_jpegSize` SOF header reader, `ValueKey(o.index)` on grid items, monotonic cumulative `_turns` map (`AnimatedRotation` + aspect-fit `AnimatedScale`, `260ms easeOutCubic`), `AnimatedOpacity` on deleted tiles (`220ms`), animated dark-red `${rotNorm}°` badge on `c.accent`, `LongPressDraggable<int>` + `DragTarget<int>` grid drag-and-drop reorder, and compact `_TileIconButton`s (`chevronLeft`, `chevronRight`, `rotateRight`, `deleteOutline`, plus `restore` pill).
  2. `backend.dart` (`organize` runner): when `raw` is empty (while keeping explicit empty-after-delete checks intact), computes default identity order from `pageCount` (throwing `"This PDF has no pages."` if `<= 0`).
  3. `NativePdfEngine.organizePages` & `PdfrxBackend.organizePages` (fast & slow paths): added `0`-page checks, index range checks (`0 <= idx < count`), and normalized `(rotation + rot)` modulo `360`.

### 3.12 Tool #12 — `rotate` (`Rotate PDF`)
- **Files:** `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. Missing `0`-page PDF guards (`numberOfPages <= 0` / `src.pages.isEmpty`) and negative angle modulo normalization (`((angle % 360) + 360) % 360`).
- **Fixes Applied:**
  1. Added `0`-page error guards and normalized `angle` modulo `360` in both `NativePdfEngine.rotatePages` and `PdfrxBackend.rotatePages`.
  2. Verified UI uses `OptionsList` gliding `SegmentedPill` (`90°`, `180°`, `270°`) + strict `FieldKind.pageList` `stripPattern` formatter and added unit test coverage in `pro_csc_core_test.dart`.

### 3.13 Tool #13 — `flip` (`Flip PDF`)
- **Files:** `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. **Null-stream risk on blank pages (`NativePdfEngine.embedShown`):** Passing nullable `p.contents` directly to `PDStream(this, p.contents, COSName.FLATE_DECODE)` could throw if a blank PDF page had no `/Contents` stream.
  2. Missing `axis` validation (`h`, `v`, `both`) and `0`-page PDF guards in both Kotlin and Dart backends.
- **Fixes Applied:**
  1. Guarded `p.contents ?: java.io.ByteArrayInputStream(ByteArray(0))` in `NativePdfEngine.embedShown`.
  2. Added `axis` (`h`/`v`/`both`) validation and `0`-page PDF guards in `NativePdfEngine.flipPages` and `PdfrxBackend.flipPages`, plus unit test coverage in `pro_csc_core_test.dart`.

### 3.14 Tool #14 — `nup` (`Multiple Pages Per Sheet`)
- **Files:** `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. Missing `0`-page PDF guards (`src.numberOfPages <= 0` / `src.pages.isEmpty`), allowing empty-document saves or invalid layouts on empty PDFs.
  2. `NativePdfEngine.nUpPages` did not coerce zero/corrupt page dimensions (`shownW`, `shownH`) before dividing, risking `NaN`/`Infinity` matrix exceptions.
- **Fixes Applied:**
  1. Added `0`-page PDF error guards and `coerceAtLeast(1f)` / positive-dimension guards in `NativePdfEngine.nUpPages` and `PdfrxBackend.nUpPages`, plus option-forwarding tests in `pro_csc_core_test.dart`.
  2. Verified `OptionsList` renders `perSheet` (`2/4/6/9/16`) via the gliding `SegmentedPill` and `lines` via clean switch toggle.

### 3.15 Tool #15 — `crop` (`Crop & Resize`)
- **Files:** `pro_csc_tools/lib/screens/page_editors.dart`, `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. **Hardcoded portrait aspect ratio (`0.71`) in `_CropResizeEditor`:** Landscape/square/custom PDF pages were stretched with `BoxFit.fill`, distorting both preview and crop coordinates.
  2. **Only 2 corner handles & missing EvenOdd dim scrim:** Only top-left and bottom-right handles worked (no top-right or bottom-left corners), edges could clip handles, and dragging mutated `opts` every frame (causing unnecessary draft autosave writes mid-drag).
  3. **Missing `app/` parity & file-switch bugs:** Missing `Apply to all`, `Auto crop all`, horizontal `PageStrip`, stale `boxes` cleanup when switching PDFs, `0`-page infinite spinner in `_PageStageController.init`, and `crop` / `resize` `AnimatedSwitcher` transitions.
  4. **Backend guards:** `NativePdfEngine.cropOrResize` and `PdfrxBackend.cropOrResize` lacked `0`-page checks, fraction `[0..1]` clamping, and valid-box application checks when stale page keys existed.
- **Fixes Applied & Animations Restored:**
  1. `_CropResizeEditor` & `_PageStageController` (`page_editors.dart`): restored true page aspect ratio via `_jpegSize`, `_CropScrimPainter` EvenOdd dark overlay + white frame, all 4 corner handles inside `Clip.none` padded stage with 60fps local `_liveRect` drag (committing on finger lift), `Apply to all`, `Auto crop all` with per-page progress, horizontal `PageStrip`, stale-async `_setupGen` / `boxes` cleanup, `0`-page error throw in `_PageStageController.init`, and `AnimatedSwitcher` transitions for mode and page switching.
  2. Added `0`-page, valid-box-count, crop-box size, and `[0..1]` fraction clamp guards in `NativePdfEngine.cropOrResize` and `PdfrxBackend.cropOrResize`, plus unit tests in `pro_csc_core_test.dart`.

### 3.16 Tool #16 — `removeBlankPages` (`Remove Blank Pages`)
- **Files:** `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/lib/src/pure_ops.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. Missing `0`-page guards caused misleading `"Every page in this PDF looks blank"` error on empty PDFs.
  2. **Bitmap OOM / division-by-zero & leak (`NativePdfEngine.removeBlankPages`):** `p.width == 0` caused division-by-zero when computing bitmap height `bh`, and `bmp.recycle()` was not inside `try { ... } finally`.
  3. **Slow N-pass re-parsing (`PdfrxBackend.removeBlankPages`):** Called `renderPageJpeg(pdfBytes, i, ...)` inside `_withDoc`, re-opening and re-parsing the entire PDF once per page.
- **Fixes Applied:**
  1. Added `0`-page error guards in both Kotlin and Dart backends, `coerceAtLeast(1)` / `coerceIn(1, 2000)` bitmap bounds and `try/finally { bmp.recycle() }` in `NativePdfEngine.removeBlankPages`.
  2. Extracted `isNearBlankRawImage` in `pure_ops.dart` (reused by `isNearBlankBitmap`) so `PdfrxBackend.removeBlankPages` renders directly from the already-opened `src.pages[i]`, plus unit tests in `pro_csc_core_test.dart`.

### 3.17 Tool #17 — `fillSign` (`Fill & Sign`)
- **Files:** `pro_csc_tools/lib/screens/page_editors.dart`, `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. **Missing interactive Signature Pad (`_SignaturePadDialog`) & true aspect ratios (`_FillSignEditor`):** No finger-drawing signature dialog or saved signature reuse existed; preview hardcoded `aspectRatio: 0.71` and added images hardcoded `0.34 x 0.14` regardless of natural aspect ratio.
  2. **Missing inspector panel, live rotate/opacity preview & smooth 60fps drag:** Selected items could not be edited (`text`), resized, recoloured, faded, or rotated; item overlays ignored `angle` and `opacity` in preview; dragging called `setItems` on every pan frame causing per-frame draft autosaves; missing `PageStrip`, stale `_setupGen` / file-switch cleanup, and `PlatformFiles.pickImages` `try/catch`.
  3. **Backend guards:** Missing `items.isEmpty` / `0`-page checks and `[0..1]` fraction / positive-box clamps in `NativePdfEngine.fillAndSign` and `PdfrxBackend.fillAndSign`.
- **Fixes Applied & Animations Restored:**
  1. `_FillSignEditor` + `_SignaturePadDialog` (`page_editors.dart`): added interactive 2x cropped PNG signature drawing & saved signature reuse (`_saveSignaturePng`), true page & image aspect ratios (`_jpegSize`, `_decodeImageSize`), live `Transform.rotate` + `Opacity` item preview, 60fps local `_drag` pan state (commit on finger lift), `SmoothReveal` formatting inspector (`Colour` swatches, gliding `Opacity` `SegmentedPill`, `-15°`/`0°`/`+15°`/`+90°` rotation), toolbar actions (`Edit text`, `Smaller`, `Bigger`, `Remove`), `AnimatedSwitcher` page flips, horizontal `PageStrip`, stale `_setupGen` & file-switch reset.
  2. Added `items.isEmpty` / `0`-page checks and fraction/size bounds clamps in `NativePdfEngine.fillAndSign` and `PdfrxBackend.fillAndSign`, plus unit tests in `pro_csc_core_test.dart`.

### 3.18 Tool #18 — `watermark` (`Add Watermark`)
- **Files:** `pro_csc_tools/lib/screens/page_editors.dart`, `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. **Preview geometry, color & animation mismatch (`_WatermarkEditor`):** Preview hardcoded `-0.65` rad angle, `28 * scale` font size, `#991B1B` color, instant `Opacity` without animation, and never cleared `_thumb`/`_size` on `file == null` or stale async loads.
  2. **Backend guards & color parity:** `NativePdfEngine.watermark` lacked a `0`-page guard (`doc.numberOfPages <= 0`); `PdfrxBackend.watermark` used `#991B1B` instead of `#D1452B` and `.clamp(0.05, 1.0)` without `.toDouble()`.
- **Fixes Applied & Animations Restored:**
  1. `_WatermarkEditor` (`page_editors.dart`): wired `watermarkLayout` + `pageRotations` for pixel-accurate preview sizing and rotation (`rotRad - layout.angleRad`), aligned crimson `#D1452B` tint, restored smooth `AnimatedOpacity` (`200ms`) + `TweenAnimationBuilder<double>` font-size transition (`220ms easeOutCubic`), `"Preview · page 1"` caption, `_loadGen` cancellation guard, and `file == null` reset.
  2. Added `doc.numberOfPages <= 0` & crop-box dimension guards in `NativePdfEngine.watermark`, matched `#D1452B` & `.toDouble()` in `PdfrxBackend.watermark`, and added unit tests in `pro_csc_core_test.dart`.

### 3.19 Tool #19 — `pageNumbers` (`Add Page Numbers`)
- **Files:** `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. Missing `0`-page guards in `NativePdfEngine.pageNumbers` and `PdfrxBackend.pageNumbers`; very narrow/short PDF pages could place right-aligned or bottom-margined labels off-page (`lx < 0` or negative Y).
- **Fixes Applied:**
  1. Added `0`-page guards and safe coordinate coercions (`coerceIn(8f, ...)`, crop-box positive check) in `NativePdfEngine.pageNumbers` and `src.pages.isEmpty` check in `PdfrxBackend.pageNumbers`, plus option tests in `pro_csc_core_test.dart`.

### 3.20 Tool #20 — `redact` (`Redact PDF`)
- **Files:** `pro_csc_tools/lib/screens/page_editors.dart`, `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. **Hardcoded aspect ratio (`0.71`) & missing `app/` affordances (`_RedactEditor`):** Landscape/custom pages stretched and distorted box coordinates; missing `Clear page`, `PageStrip`, status summary, `AnimatedSwitcher` page flips, `_setupGen` stale async guard, `file == null` reset, and stale `boxes` cleanup when switching PDFs.
  2. **Native bitmap safety & backend validation:** `NativePdfEngine.redact` did not guard `p.width <= 0` division-by-zero or wrap `bitmap.recycle()` in `try/finally`, lacked a `doc.numberOfPages <= 0` check, and both Kotlin & Dart backends could save silently without error if all keys in `boxes` targeted invalid page indices.
- **Fixes Applied & Animations Restored:**
  1. `_RedactEditor` (`page_editors.dart`): restored true page aspect ratio via `_jpegSize`, `AnimatedSwitcher` page navigation, `Clear page`, horizontal `PageStrip` showing marked pages, live area/page summary text, `onPanCancel`, and stale `_setupGen` / `boxes` cleanup.
  2. Added `0`-page, valid-box-count (`redacted.isEmpty()` / `!hasBoxes`), `[0..1]` box fraction clamp, bitmap `coerceIn(1, 3000)` bounds, and `try/finally { bitmap.recycle() }` guards in `NativePdfEngine.redact` and `PdfrxBackend.redact`, plus unit tests in `pro_csc_core_test.dart`.

### 3.21 Tool #21 — `metadata` (`Edit PDF Details`)
- **Files:** `pro_csc_tools/lib/screens/page_editors.dart`, `pro_csc_tools/packages/pro_csc_core/lib/src/pure_ops.dart`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. **Race condition & missing loader (`_DetailsEditor`):** Rendered editable inputs before `readMetadata` returned, had no `_loadGen` cancellation guard, and didn't clear previous metadata fields when `file == null`.
  2. **Fallback & regex bugs:** Pure-Dart `readBasicPdfInfo` failed to capture escaped parentheses (`\(2026\)`) or unescape `\\`, and `PdfrxBackend.writeMetadata` lacked a `src.pages.isEmpty` guard.
- **Fixes Applied & Animations Restored:**
  1. `_DetailsEditor` (`page_editors.dart`): added `_loadGen`, loading indicator + `AnimatedSwitcher`, and `file == null` field reset.
  2. Updated `readBasicPdfInfo` (`pure_ops.dart`) regex/unescaping, added `src.pages.isEmpty` guard in `PdfrxBackend.writeMetadata`, and added unit tests in `pro_csc_core_test.dart`.

### 3.22 Tool #22 — `qrPdf` (`QR Stamp on PDF`)
- **Files:** `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. Missing `0`-page PDF check (`doc.numberOfPages <= 0`) and crop-box check in `NativePdfEngine.stampQrOnPdf`.
  2. Oversized QR payloads (`> 2953` chars / ZXing `WriterException`) and tiny pages (`dw < outer + margin`) could throw raw errors or clip stamps off-page.
- **Fixes Applied:**
  1. Added `0`-page & crop-box dimension checks, friendly QR capacity validation (`WriterException` catch / length check), and safe `coerceIn(4f, ...)` stamp clamping across `NativePdfEngine.stampQrOnPdf` and `PdfrxBackend.stampQrOnPdf`, plus unit tests in `pro_csc_core_test.dart`.

### 3.23 Tool #23 — `compress` (`Compress PDF`)
- **Files:** `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. **Critical same-millisecond temp-file collision/deletion (`NativePdfEngine.compressToSize`):** Using `"cmp-best-${System.currentTimeMillis()}.pdf"` caused two fast loop iterations in the same millisecond to overwrite `bestFile` and immediately delete it via `bestFile?.delete()`, risking `NoSuchFileException`.
  2. `recompressJpeg` did not skip `0`-dimension corrupt JPEG streams (`bounds.outWidth <= 0`) or recycle `decoded` in `finally` if scaling threw; `compress` and `PdfrxBackend.compress`/`compressToSize` lacked `0`-page guards and `targetMb.trim()`.
- **Fixes Applied:**
  1. Replaced timestamped best-file naming with `File.createTempFile("cmp-", ...)` and a single overwritten `bestFile` (`File.createTempFile("cmp-best-", ...)`), trimmed `targetMb`, added `bounds` check + safe `finally` bitmap recycling in `recompressJpeg`, and added `0`-page checks in both Kotlin and Dart backends plus unit tests in `pro_csc_core_test.dart`.

### 3.25 Tool #25 — `unlock` (`Remove Password`)
- **Files:** `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. `PdfrxBackend.removePassword` returned the raw input bytes silently when `unlockPdf(pdfBytes, '')` returned `null` (such as an encrypted PDF whose password wasn't stripped), instead of raising a user-facing error; missing `0`-page guards in both backends.
- **Fixes Applied:**
  1. Updated `PdfrxBackend.removePassword` to verify `isEncrypted(pdfBytes)` and throw `UserError('This PDF is password-protected. Unlock it first.')` rather than returning encrypted bytes unchanged, and added `0`-page checks in both backends plus unit test coverage.

### 3.26 Tool #26 — `password` (`Set Password`)
- **Files:** `pro_csc_tools/lib/screens/tool_screen.dart`, `pro_csc_tools/lib/engine/platform_services.dart`, `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. **Missing password visibility toggle (`tool_screen.dart` `OptionsList`):** `FieldKind.password` locked `obscureText: true` with no show/hide eye icon, making typed PDF passwords impossible to verify before encrypting.
  2. Missing direct empty-password and `0`-page guards in `NativePdfEngine.setPassword`, `PdfrxBackend.setPassword`, and `PlatformPdfSecurity.encryptPdf` (`draft` stripping already blanks `'password'` cleanly before persistence).
- **Fixes Applied & Animations Restored:**
  1. Added `_OptTextField` in `tool_screen.dart` with smooth `AnimatedSwitcher` show/hide toggle (`Mdi.eyeOutline` / `Mdi.eyeOffOutline`) for `FieldKind.password`.
  2. Added `password.isEmpty` and `0`-page checks across `NativePdfEngine.setPassword`, `PdfrxBackend.setPassword`, and `PlatformPdfSecurity.encryptPdf`, plus unit tests in `pro_csc_core_test.dart`.

### 3.24 Tool #24 — `ocr` (`OCR Scanned PDF`)
- **Files:** `pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/NativePdfEngine.kt`, `pro_csc_tools/lib/engine/platform_services.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. Missing `0`-page guards (`doc.numberOfPages <= 0` / `existingTexts.isEmpty`), causing empty PDFs to report blurred-page errors or empty `tesseract` runs instead of `"This PDF has no pages."`.
  2. `NativePdfEngine.ocrPdf` lacked zero-width page bitmap bounds (`pw0`, `ph0`) and `cropBox` positivity checks, and did not clamp horizontal text scaling (`coerceIn(5f, 1000f)`).
- **Fixes Applied:**
  1. Added `0`-page guards in `NativePdfEngine.ocrPdf` and `OcrService.makeSearchablePdf`, safe bitmap `coerceIn(1, 3000)` bounds, `pw <= 0f || ph <= 0f` guard, and horizontal scaling clamp, plus unit tests in `pro_csc_core_test.dart`.

### 3.27 Tool #27 — `imagesToPdf` (`Images to PDF`)
- **Files:** `pro_csc_tools/packages/pro_csc_core/lib/src/pure_ops.dart`, `pro_csc_tools/lib/screens/tool_screen.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. **Missing EXIF orientation bake & memory cap (`imagesToPdfBytes`):** Portrait phone camera photos carrying EXIF orientation metadata decoded sideways before `encodeJpg` stripped EXIF tags; uncompressed 12MP+ multi-photo batches could exhaust memory.
- **Fixes Applied:**
  1. Added `img.bakeOrientation(decoded)`, positive width/height validation, and `2400px` max-edge resizing in `imagesToPdfBytes` (multi-image drag reorder & order numbers already supported via `ToolScreen`), plus unit tests in `pro_csc_core_test.dart`.

### 3.28 Tool #28 — `pdfToImages` (`PDF to Images`)
- **Files:** `pro_csc_tools/packages/pro_csc_core/lib/src/backend.dart`, `pro_csc_tools/lib/engine/pdfrx_backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. Missing `0`-page guard: `pdfToImages` returned `[]`, causing `ToolDef` to call `zipNamedFiles([])` and throw `"Choose at least one file to zip."` instead of `"This PDF has no pages."`.
  2. Unvalidated `format` strings and unclamped `quality` integer parse.
- **Fixes Applied:**
  1. Added `src.pages.isEmpty` / `imgs.isEmpty` guards, `'png'`/`'jpg'` format normalization, and `.clamp(300, 4000).toInt()` resolution bounds in `PdfrxBackend.pdfToImages` and `backend.dart`, plus 1-page, multi-page ZIP, and empty tests in `pro_csc_core_test.dart`.

### 3.29 Tool #29 — `pdfToText` (`PDF to Text / Markdown`)
- **Files:** `pro_csc_tools/packages/pro_csc_core/lib/src/backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. On `0`-page PDFs or scanned image-only PDFs with no embedded text, `pdfToText` silently exported empty/heading-only `.md`/`.txt` files instead of telling the user to run OCR first.
- **Fixes Applied:**
  1. Added `pages.isEmpty` and `pages.every((t) => t.trim().isEmpty)` validation in `backend.dart` with helpful OCR guidance, and normalized `'txt'`/`'md'` format selection plus unit tests in `pro_csc_core_test.dart`.

### 3.30 Tool #30 — `pdfToDocx` (`PDF to Word (.docx)`)
- **Files:** `pro_csc_tools/packages/pro_csc_core/lib/src/pure_ops.dart`, `pro_csc_tools/packages/pro_csc_core/lib/src/backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. Empty-page crash / invalid `.docx`: `0`-page PDFs produced an empty `<w:body>`, and `buildDocxBytes` divided by `page.widthPt` / `page.heightPt` directly without clamping `>= 1`, which could throw `UnsupportedError: Infinity or NaN toInt` on zero-sized page records.
- **Fixes Applied:**
  1. Added `if (pages.isEmpty)` / `if (texts.isEmpty)` checks (`"This PDF has no pages."`) and `math.max(1, page.widthPt)` / `math.max(1, page.heightPt)` safe bounds in `buildDocxBytes` and `backend.dart` (`_escapeXml` already strips invalid XML control chars), plus unit tests in `pro_csc_core_test.dart`.

### 3.31 Tool #31 — `comparePdfs` (`Compare PDFs`)
- **Files:** `pro_csc_tools/packages/pro_csc_core/lib/src/pure_ops.dart`, `pro_csc_tools/packages/pro_csc_core/lib/src/backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. `comparePdfs` lacked empty-PDF validation (`pagesA.isEmpty || pagesB.isEmpty`), reporting `0 / 0` identical pages on empty files.
  2. `compareTextPages` used unordered `Set` difference (`setA`, `setB`), hiding repeated-line additions/deletions and leaving empty `## Page N` sections when only whitespace differed.
- **Fixes Applied:**
  1. Added `if (pagesA.isEmpty || pagesB.isEmpty)` validation in `backend.dart`.
  2. Upgraded `compareTextPages` (`pure_ops.dart`) to frequency-map (`countsA`/`countsB`) line diffing with whitespace-only fallback note, plus unit tests in `pro_csc_core_test.dart`.

### 3.32 Tool #32 — `workflow` (`PDF Workflow Builder`)
- **Files:** `pro_csc_tools/lib/screens/page_editors.dart`, `pro_csc_tools/packages/pro_csc_core/lib/src/backend.dart`, `pro_csc_tools/packages/pro_csc_core/test/pro_csc_core_test.dart`
- **Problems Found:**
  1. **Missing drag-to-reorder & leaked step `OptionsList` keys (`_WorkflowEditor`):** Used static up/down chevron buttons instead of smooth `ReorderableListView` drag handles (`Mdi.drag`), and unkeyed `OptionsList` could leak text controllers across step deletions/reorders.
  2. `runWorkflow` lacked empty-file validation (`files.isEmpty`), multi-PDF minimum checks (`cur.length < minReq` on `Merge`/`Mix`), and empty-output assertions.
- **Fixes Applied & Animations Restored:**
  1. Upgraded `_WorkflowEditor` (`page_editors.dart`) to `ReorderableListView.builder` with `ValueKey(step.id)`, `ReorderableDragStartListener` (`Mdi.drag`), elevated drag proxy, `ValueKey('wf-opts-${step.id}')` on `OptionsList`, and original `app/` step guidance text.
  2. Added `files.isEmpty`, `cur.length < minReq`, and empty-output checks in `runWorkflow` (`backend.dart`) plus unit tests in `pro_csc_core_test.dart`.







