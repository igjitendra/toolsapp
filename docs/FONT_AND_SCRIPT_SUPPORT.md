# Font & Script Support (`docs/FONT_AND_SCRIPT_SUPPORT.md`)

Proper script rendering for **Devanagari (Hindi)** and **Latin (English / Hinglish)** across Flutter UI widgets, CustomPainters, and offline generated PDF documents.

---

## 1. Flutter UI & Icon Font Assets (`pro_csc_tools/assets/fonts/`)

| Font Asset | Family Name | Weights | Current Status | Usage |
|---|---|---|---|---|
| `poppins_regular.ttf`, `_medium.ttf`, `_semibold.ttf` | `Poppins` | 400, 500, 600 | **Bundled (`v3.0.0`)** | Primary UI typography (`AppType`) |
| `caveat.ttf` | `Caveat` | 400 | **Bundled (`v3.0.0`)** | Signature handwriting style inside Fill & Sign |
| `mdi.ttf` | `Mdi` | 400 | **Bundled (`v3.0.0`)** | All `MdiIcon` glyphs mapped in [`icons.dart`](../pro_csc_tools/lib/app/icons.dart) |
| `NotoSansDevanagari-Regular.ttf`, `-Bold.ttf` | `NotoSansDevanagari` | 400, 600 | **Planned (`v3.1.0`)** | Crisp UI Devanagari fallback + offline Hindi PDF generation |

- **Font Fallback Rule (`AppType`):** Configure `fontFamilyFallback: const ['NotoSansDevanagari']` on `AppType` styles when `NotoSansDevanagari` ships so mixed Hinglish + Devanagari strings (`"राशन कार्ड Status"`) align cleanly on the same baseline without system font height jumps.

---

## 2. Offline PDF Unicode / Devanagari Rendering Rule

- **Why Special Handling Is Required:** Both Apache PDFBox (`PDType1Font.HELVETICA`) and Dart `pdf` (`pw.Font.helvetica()`) support ONLY Windows-1252 (Latin) encodings. Passing Hindi text like `"ग्राहक रसीद"` into Type1 Helvetica either throws encoding errors or renders blank/garbled glyphs (`□□□`).
- **Required Architecture:**
  1. **Latin-Only PDF Tools (`watermark`, `pageNumbers`):** Continue using fast built-in Helvetica + `winAnsi(...)` validation unless Unicode mode is requested cleanly.
  2. **Hindi & Bilingual Document Makers (`thermalReceiptPdf`, `a4InvoicePdf`, `khataStatementPdf`, `affidavitDraftPdf`, `resumeMakerPdf`, `markdownToPdf`, `shopLetterheadPdf`):**
     - **Dart `pdf` generator:** Load `pw.Font.ttf(byteData)` from `NotoSansDevanagari-Regular.ttf` / `Poppins-Regular.ttf`.
     - **Android PDFBox (`NativePdfEngine.kt`):** Load `PDType0Font.load(doc, assetManager.open("flutter_assets/assets/fonts/NotoSansDevanagari-Regular.ttf"))` when rendering non-ASCII Unicode text.
  3. **Complex Devanagari Shaping Note:** On Android / pure Dart `pdf`, verify conjunct consonants (`क्ष, त्र, ज्ञ, श्र`) and matras (`ि, ी, ु, ू, े`) visually in generated PDFs (render fallback canvas/Skia raster strip onto PDF when OpenType GSUB shaping is complex in pure-Dart `pdf` Type0 fonts).

---

## 3. Script & Bi-Directional Safety

- ProCscTools targets LTR scripts (`en`, `hi`, `en_IN`). Keep `Directionality.ltr` explicit cleanly while verifying `24px–32px` Hindi titles on `360px` screens never collide vertically (`lineHeight >= 1.38 * fontSize` for Devanagari matras!).
