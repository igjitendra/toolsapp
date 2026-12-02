# Domain & Business Rules (`docs/DOMAIN_RULES.md`)

These rules govern ALL calculations, document pipelines, and CSC business data inside **ProCscTools**. Every rule below is immutable unless updated via an Architecture Decision Record (`DECISIONS.md`) and unit tests in `pro_csc_core`.

---

## 1. Financial & Currency Precision (NON-NEGOTIABLE)

1. **Integer Paise Everywhere:**
   - Every currency column in SQLite (`INTEGER`) and every monetary field in `pro_csc_core` (`int`) MUST store **paise** (`1 Rupee = 100 paise`).
   - Example: `₹149.50` = `14950` paise.
   - `double` / `float` MUST NEVER be stored, serialized, or summed for balances, totals, GST, commissions, or wallet balances.
2. **Tax / GST Rounding Rule:**
   - Percentage tax on line items: `taxPaise = (taxablePaise * gstRateBps + 5000) ~/ 10000` (where `gstRateBps` is basis points, e.g., `18%` = `1800 bps`), using half-up integer rounding.
   - CGST = `taxPaise ~/ 2`, SGST = `taxPaise - cgstPaise` (ensures `cgst + sgst == taxPaise` strictly without 1-paisa drift).
3. **Invoice & Payment Invariant:**
   - `invoice.total_paise = sum(line_total_paise) - discount_paise + tax_paise`.
   - `invoice.due_paise = total_paise - paid_paise` (`due_paise >= 0`).
   - When `due_paise > 0` for an attached customer, billing atomically inserts a matching `khata_entries` `debit_due` row inside the same SQLite transaction.
4. **Customer Khata Balance Invariant:**
   - `customer.balance_paise` ALWAYS equals `SUM(CASE WHEN entry_type = 'debit_due' THEN amount_paise ELSE -amount_paise END)` over non-deleted `khata_entries` for that customer. Positive = customer owes shop (`बकाया / उधार`), Negative = advance credit (`एडवांस जमा`).
5. **Currency Formatting:**
   - UI & receipts format integer paise via a single pure-Dart formatter using Indian digit grouping (`1,25,000.00` via `en_IN` style): e.g., `formatInr(12500050)` -> `"₹1,25,000.50"` (omit `.00` only in compact pill tags where specified).

---

## 2. CSC Work Order & Token Queue Rules

1. **Daily Token Sequence:** Counter tokens (`token_number`) reset per shop business day (`YYYY-MM-DD`, e.g., `T-001`, `T-002`...) or continue sequentially when queried per day.
2. **Valid Status Transitions (`work_orders.status`):**
   - `queued` → `in_progress` | `submitted` | `cancelled`
   - `in_progress` → `submitted` | `ready_for_pickup` | `cancelled`
   - `submitted` → `portal_hold` | `ready_for_pickup` | `delivered` | `cancelled`
   - `portal_hold` → `submitted` | `ready_for_pickup` | `cancelled`
   - `ready_for_pickup` → `delivered` | `cancelled`
   - `delivered` and `cancelled` are terminal unless reopened with an audit log entry (`audit_logs`).
3. **Referential Integrity on Delete:**
   - Deleting a customer MUST be blocked (`ON DELETE RESTRICT`) if that customer has non-zero `balance_paise` OR active non-terminal `work_orders`; offer soft-archive (`is_archived = 1`) instead.
   - All financial/work order deletions are **soft-deletes** (`deleted_at` timestamp + `audit_logs` record) to prevent accidental cashbook/khata corruption and support 2-way sync tombstones.

---

## 3. Passport Photo & PVC ID Studio Rules

1. **Physical Dimensions & 300 DPI Sheet Calculation:**
   - `1 inch = 25.4 mm`, `1 PDF point = 1/72 inch`.
   - `300 DPI` pixel conversion: `px = round(mm * 300.0 / 25.4)`.
   - Passport photo border width is clamped to `[0.03, 5.0] mm`; rendered border uses crisp 4-edge `fillRect` after enhancements and optional Name+DOP strip so grayscale/contrast filters never distort border color.
2. **Print Sheet Imposition (`computePrintSheetPlan`):**
   - `slotCopies[i]`: `< 0` = skip person, `0` = max fit remaining/page slots, `> 0` = exact copy count across 1 or more overflow sheets (`pages`).
   - Portrait vs Landscape sheet orientation in `auto` mode chooses whichever fits strictly more slots (`cols * rows`), defaulting to portrait on ties.
3. **PVC Card Standard Sizing (`CR-80`):**
   - Physical size: `85.60 mm × 53.98 mm` (`242.65 × 153.01 pt` — matches `_isoCardW` in `pro_csc_core/lib/src/geometry.dart`).
   - Standard A4 PVC tray template prints up to 5 front+back pairs side-by-side (or mirrored if specified) cleanly inside `10 mm` printable safe margins.
4. **KB-Targeted Form Exports:**
   - Binary/stepped scale + JPEG quality loop MUST always produce an image `<= targetKb * 1024` bytes (or fail gracefully with `UserError` if minimum threshold cannot physically be met without destroying legibility).

---

## 4. Document Scanner & PDF Engine Invariants

1. **Coordinate Conventions:**
   - Normalized corner quads `[x0, y0, x1, y1, x2, y2, x3, y3]` are always in `[0.0, 1.0]` **unrotated source image space** ordered clockwise from top-left (`TL, TR, BR, BL`).
   - `ScanCrop(x, y, w, h)` uses top-left normalized `[0..1]`; `ScanPlaced(img, crop, x, y, w, h)` uses PDF bottom-left Y coordinates (converted properly by both `buildScanPdfBytes` and `NativePdfEngine.buildScanPdf`).
2. **Vector Preservation First:**
   - On Android (`PDFBox`), `merge`, `alternate`, `split*`, `organize`, `rotate`, `flip`, `nup`, `crop`, `fillSign`, `watermark`, `pageNumbers`, `metadata`, `stampQrOnPdf`, `setPassword`, `unlockPdf`, `removePassword` MUST preserve existing vector text/streams without rasterizing unless explicit raster-flattening is requested (`redact`, image `compress`, `ocr` image layer).
3. **Safe User Errors:**
   - All validation errors meant for display throw `UserError` via `failUser(message)` (or `USER_ERROR` over Android MethodChannel) — never raw stack traces.
4. **Aadhaar / PII Redaction & Vault Hygiene:**
   - Never persist raw 12-digit Aadhaar numbers or bank PINs in unencrypted customer notes or logs. Mask first 8 digits visually as `XXXX-XXXX-1234`.
   - `maskAadhaarPdf` MUST render solid black/dark-red filled vector rectangles AND/OR flatten page raster so underlying selectable text cannot be copied from masked PDF areas.
5. **Non-Latin (Hindi/Devanagari) PDF Rendering:**
   - WinAnsi helper (`winAnsi(...)`) is ONLY for Latin-1 Type1 fonts (`watermark`, `pageNumbers`, simple English `fillSign`). Any Hindi/Devanagari receipt, affidavit, resume, or notice MUST embed a Unicode TrueType font (`NotoSansDevanagari-Regular.ttf`).
6. **QR & UPI Studio Payload Rules (`qr_ops.dart`):**
   - **UPI QR (`upi://pay`):** Validate VPA contains `@` and payee name is non-empty. Optional `amount` (`am=`) MUST parse via `parseQrAmountPaise` to exact integer paise (`formatPaiseForUpi`) with zero float arithmetic and append `&cu=INR`.
   - **WiFi QR:** Escape `\`, `;`, `,`, and `:` in SSID and password per ZXing `WIFI:S:...;T:<WPA|WEP|nopass>;P:...;;`.
   - **Logo ECC Lock:** Whenever a center logo (`cscCrown`, `upiBadge`, or custom gallery image) is active, force Error Correction Level to **`H (30%)`** (`effectiveErrLevel`) so the center backing pad never breaks scannability.
7. **CSC ID Card Maker Rules (`id_card_ops.dart`):**
   - **CR-80 Card Print Geometry:** `86.0 × 54.0 mm` (`landscape`) or `54.0 × 86.0 mm` (`portrait`); pure-Dart 300-DPI PNG exports render `1016 × 638 px` / `638 × 1016 px`.
   - **Validation & Machine Codes:** `validateIdCardData` requires non-empty `fullName` and `idNumber` (`failUser`). QR payload encodes JSON `{name, id, center, mobile, email}` at ECC `H`; linear barcode encodes `idNumber` via ISO/IEC 15417 Code128 Subset B with weighted modulo-103 checksum and `106` stop pattern.

---

## 5. CSC Domain Terminology Glossary

| Term | Meaning in App |
|---|---|
| **Token (`टोकन`)** | Daily walk-in customer ticket number (`T-001`, `T-002`) for counter queue management. |
| **Work Order (`काम / आवेदन`)** | Specific service job requested by a customer (e.g., New PAN, Income Certificate, e-KYC) with portal ref ID and file attachments. |
| **Khata / Udhar (`खाता / उधार`)** | Per-customer running credit/debit balance (`INTEGER` paise) tracking pending dues (`बकाया`) and payments (`जमा`). |
| **Challan / Govt Fee (`सरकारी शुल्क`)** | Official portal fee paid by operator, separated cleanly from operator **Service Charge** for accurate profit reporting. |
| **DOP Strip** | White bottom strip on passport photos containing uppercase Applicant Name + Date of Photo (`DOP: DD/MM/YYYY`), mandatory for many Indian govt exams. |
