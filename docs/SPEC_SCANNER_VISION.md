# Deep-Dive Spec: Document Scanner & AI Vision (`docs/SPEC_SCANNER_VISION.md`)

**Components:** [`scanner_screen.dart`](../pro_csc_tools/lib/screens/scanner_screen.dart), [`review_screen.dart`](../pro_csc_tools/lib/screens/review_screen.dart), [`scan_editors.dart`](../pro_csc_tools/lib/screens/scan_editors.dart), [`DocVision.kt`](../pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/DocVision.kt), [`PageDetector.kt`](../pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/PageDetector.kt), [`DocModel.kt`](../pro_csc_tools/android_native/kotlin/com/procsctools/toolsapp/DocModel.kt).

---

## 1. End-to-End Capture & Processing Pipeline

```mermaid
flowchart LR
    CAM["CameraX YUV_420_888 Stream"] --> DEC["_decimateYuv (<=540px wide, ~250KB)"]
    DEC --> YUV["Native: DocVision.detectLiveYuv"]
    YUV --> ONNX["PageDetector + DocAligner LC100 ONNX + ZXing QR"]
    ONNX --> OVERLAY["Flutter _LiveQuadPainter + Steady Progress Ring + QR Banner"]
    OVERLAY -->|1100ms Steady or Manual Tap| PHOTO["Stop Stream -> takePicture() -> copy src.jpg"]
    PHOTO --> DETECT["DocVision.detectScanFile (EXIF Upright + Exact Corners)"]
    DETECT --> PROC["DocVision.processScanImage (Perspective Warp + Shadow Flatten + Filter + Strokes)"]
    PROC --> REVIEW["ReviewScreen (Book Split / ID Sheet / Editors)"]
    REVIEW --> PDF["buildScanPdf + Optional ML Kit OCR -> ViewerScreen"]
```

---

## 2. Live YUV Decimation & Coordinate Alignment

- **Binder IPC Safety:** `CameraController` at `ResolutionPreset.high` produces 1280×720+ YUV planes (~1.5 MB raw). `_decimateYuv()` in Dart computes integer step `max(1, (img.width / 540).ceil())` producing contiguous even-sized `y`, `u`, `v` planes (`uvPixelStride = 1`, total ~250–350 KB).
- **Throttle:** Maximum 1 native call in flight (`_frameInFlight`) with `>= 130 ms` gap between frames.
- **Viewfinder Lock:** Live preview uses `FittedBox(fit: BoxFit.cover)` over a `SizedBox(width: uprightW, height: uprightH)` containing BOTH `CameraPreview` and `CustomPaint(_LiveQuadPainter)` so `[0..1, 0..1]` corners align pixel-for-pixel with the upright portrait video feed.
- **Auto Steady Hold:** Smooth exponential interpolation (`alpha = 0.45`) reduces quad jitter; if `maxCornerDelta < 0.038` and quad area `>= 0.06` continuously for `1100 ms` (with `1800 ms` post-capture cooldown), shutter fires automatically with crisp white blink feedback.

---

## 3. Scan Modes & Sheet Layout (`layoutScanPage`)

| Mode (`kind`) | Capture Rule | Default Filter & Crop | PDF Layout |
|---|---|---|---|
| `doc` | Single photo per page | `auto` + AI detected quad | 1 page per sheet (`fit` or standard A4/A5/Letter/Legal) |
| `book` | Spread photo | `auto` + AI detected quad | Splits left `[0..0.5]` & right `[0.5..1]` onto 2 sequential PDF sheets |
| `id` | Two shots (`Front` then `Back`) | `original` + AI detected quad | Both shots stacked cleanly on 1 A4 sheet at ISO `85.6 mm` width |
| `card` | Single photo per page | `original` + AI detected quad | Default `252 pt` compact width or chosen paper size |
| `whiteboard` | Live quad off (`detectDoc: false`) | `whiteboard` + no crop | Single landscape/fit enhanced sheet |

---

## 4. Fullscreen Review Editors (`scan_editors.dart`)

- **`ScanCropEditor`:** Works in unrotated photo space; renders dimmed outer mask, 4 draggable handles, **2.5x circular magnifier loupe** placed in opposite top corner during drag, `Auto-detect`, `No crop`, `Reset`, and `Front / Back` tabs for `id` mode.
- **`ScanDrawEditor`:** Renders un-stroked base preview (`maxSize: 1600`) so **Undo** and **Clear** act cleanly on existing strokes without double-baking! Supports **Cleanup** (`Brush`, `Area`, 3 stroke sizes, `Auto` sampled bg hex, `White`, `Black`, `Pick` live pixel eyedropper) and **Markup** (`Pen`, `Rect`, `Ellipse`, 7 color swatches led by `#B91C1C` dark red).
- **`ScanReorderSheet`:** Drag-and-drop `ReorderableListView` with page thumbnails.
- **Live Filter Thumbnails & Apply-to-All:** Async cached `180px` thumbnails per filter + toggleable `"Apply edits to all pages"` across Filters, Adjust, and Resize.
