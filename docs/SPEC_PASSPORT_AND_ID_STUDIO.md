# Deep-Dive Spec: Passport Photo & PVC ID Card Studio (`docs/SPEC_PASSPORT_AND_ID_STUDIO.md`)

**Components:** [`passport_ops.dart`](../pro_csc_tools/packages/pro_csc_core/lib/src/passport_ops.dart), [`passport_photo_screen.dart`](../pro_csc_tools/lib/screens/passport_photo_screen.dart), planned `pvcIdPrint` (`v3.3.0`), and [`geometry.dart`](../pro_csc_tools/packages/pro_csc_core/lib/src/geometry.dart).

---

## 1. Fast Interactive Studio Engine (`PassportWorkingImage`)

Decoding a 12MP camera image on every brightness/pan slider drag lags UI frames. ProCscTools solves this via two-tier rendering:
1. **`preparePassportWorkingImage(sourceBytes, maxEdgePx: 900)`:** Runs ONCE per picked photo: decodes bytes, calls `img.bakeOrientation(src)` so EXIF rotation is permanently normalized, scales down to `<= 900px` long side, and stores compact packed RGBA (`PassportWorkingImage`).
2. **`renderPassportPhotoFromWorking(working, opts, targetWidthPx: 340)`:** Interactive slider/gesture/brush previews re-render from RAM in milliseconds using `Interpolation.linear`.
3. **Final High-Resolution Print Export:** Calls `renderPassportPhotoImage(sourceBytes, opts)` from original unscaled bytes using `Interpolation.cubic` at `300 DPI` (`round(mm * 300 / 25.4)`).

---

## 2. Background Removal & Studio Enhancement Pipeline

Order of operations inside `_renderPassportFromBaked` (strict order must be preserved):
1. `rotateTurns` (90° steps) → `flipH` → `straightenDeg` (-15° to +15°).
2. Aspect-ratio crop window with `zoom` (`1.0–5.0`) and `panX / panY` (`-1.0..1.0`).
3. Resize to `outW × outH`.
4. **Foreground Alpha Mask (`255 = person, 0 = background`):**
   - If `autoBgClean`: `_applyBorderFloodMask` samples median perimeter RGB (top + 72% upper sides so shoulders don't skew sample) using perceptually weighted RGB distance + 1px soft feathering.
   - Replay manual `bgStrokes` (`erase: true` paints `0`, `erase: false` restores `255` with smooth interpolated circles along stroke path).
   - Composite onto `bgColorHex` (supports presets, Slate/Black/White/Navy, and full HSV custom color picker).
5. Color/light pass: `autoEnhance`, `shadowLift` (gamma), `contrast`, `brightness`, `warmth`, `saturation`, `_sharpen`, optional `grayscale`.
6. **Optional Name + DOP Strip:** White bottom band (`max(24, round(outH * 0.145))` px), crisp hairline divider, centered uppercase `personName` + `photoDate` in `arial24` / `arial14`.
7. **Crisp Inner Border (`fillRect` on 4 edges):** Drawn LAST (`borderMm` clamped cleanly) so earlier filters never tint the border.

---

## 3. Multi-Slot Multi-Page Print Imposition (`computePrintSheetPlan`)

- **Mixed Batch Support:** Multiple people (`_PhotoSlot`) can share one sheet (e.g. Person A: `4 copies`, Person B: `6 copies`, Person C: `Skipped (-1)` or `Max Fit (0)`).
- **Automatic Overflow Pagination:** `computePrintSheetPlan` returns `pages: List<List<PrintSheetPlacement>>`. If requested copies exceed `maxCapacity` of chosen paper (`4×6`, `5×7`, `A4`, `A5`, `Letter`), additional sheets are generated automatically (`buildPassportSheetPdf` multi-page PDF or `buildPassportSheetJpegs` page ZIP/JPGs) with optional `CutMarksStyle.ticks` or `dashedGrid`.
- **Single Exam KB Optimizer (`encodeSinglePassportJpeg`):** Iteratively steps scale (`1.0, 0.85, 0.70, 0.55`) and JPEG quality (`92 → 24`) to fit strictly under govt form upload limits (`<= maxKb * 1024` bytes).

---

## 4. Planned Expansion: PVC / ID Card Print Studio (`v3.3.0`)

Reuses exact `ScanShot` crop/perspective + `layoutScanPage` geometry (`CR-80`: `85.60 × 53.98 mm`, `_isoCardW = 242.65 pt`):
- **Single-Card & E-Aadhaar Smart Cut:** Drag/auto-detect Front & Back cards independently, apply contrast/sharpness boost (`autoEnhance` for blurry laminated scans), optionally mask first 8 digits (`XXXX-XXXX-1234`), and export:
  - **1-Card / 5-Card A4 PVC Sheet PDF (`300 DPI`)** with exact tray slot spacing & scissor trim ticks.
  - **2-Up Side-by-Side Photo Print Layout** (`4×6` or `A4`) for instant lamination shop output.
