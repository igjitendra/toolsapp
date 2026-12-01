# Product & Engineering Roadmap (`docs/ROADMAP.md`)

Progression plan from the verified **32-tool `v3.0.0` release** to **108+ tools & complete CSC Work Management (`v4.0.0`)**.

```mermaid
flowchart LR
    V30["v3.0.0 (LIVE)<br/>32 PDF/Scan/Passport Tools<br/>Dark Red Theme + Native Android"] --> V31["v3.1.0<br/>SQLite Layer + CSC Customers<br/>Work Orders + Token Queue + Reminders"]
    V31 --> V32["v3.2.0<br/>CSC Billing + Khata Ledger (Paise)<br/>Cashbook + Thermal/A4 Receipts + Lock"]
    V32 --> V33["v3.3.0<br/>PVC ID Card Studio + Aadhaar Mask<br/>Affidavit/Resume Makers + Batch Presets"]
    V33 --> V34["v3.4.0<br/>Govt Portal KB Kits + Hindi Kruti<br/>Land/Age/GST/EMI Calculators"]
    V34 --> V40["v4.0.0<br/>108+ Total Tools + Full EN/HI/Hinglish<br/>Optional Counter LAN/QR Sync"]
```

---

## Phase 0 — `v3.0.0`: Foundation, Native Engine, Scanner & Dark Red Rebrand (**COMPLETE / LIVE**)
- [x] Pure-Dart `pro_csc_core` with 32 verified PDF/Scan/Passport tools + unit test suite.
- [x] Native Android Kotlin bridge (`MainActivity.kt`, `NativePdfEngine.kt`, `DocVision.kt`, `PageDetector.kt`, `DocModel.kt`) using PDFBox, OpenCV 4.12.0, DocAligner LC100 ONNX, ML Kit OCR, ZXing QR.
- [x] Live CameraX YUV edge detection, Auto/Manual steady capture, Crop Loupe, Cleanup/Markup editors, Page Reorder, Filter thumbnails, Apply-to-all.
- [x] Multi-slot Passport Photo Print Studio (`PassportWorkingImage`, manual brush/flood BG, multi-page `300 DPI` PDF/JPG & target KB compression).
- [x] Google Drive 2-way file sync (`DriveSyncManager`).
- [x] Dark Red (`#B91C1C` / `#DC2626`) visual theme and icons across the entire app.
- [x] Automated GitHub Actions release APK pipeline (`build-apk.yml`).

---

## Phase 1 — `v3.1.0`: SQLite Foundation, CSC Customer CRM, Work Orders & Reminders
**Goal:** Add zero-data-loss SQLite persistence (`pro_csc.db`) and daily counter workflow tracking (+10 tools -> **42 live tools**).
- Add SQLite database engine (`sqflite` / `sqlite3_flutter_libs`) with `WAL` mode, FK constraints, and `v1` schema in [`DATABASE_SCHEMA.md`](DATABASE_SCHEMA.md).
- Implement **CSC Work Desk** hub:
  - Customer CRM (`cscCustomers`) + masked ID tags + quick call/WhatsApp share.
  - Service Rate Card catalog (`cscServiceCatalog`) pre-seeded with 25+ common CSC services & paise prices.
  - Token Queue (`cscTokenQueue`) + Work Orders (`cscWorkOrders`) + specialized trackers (`panTracker`, `edistrictTracker`).
  - Document File Linker (`documentVaultLinks`) connecting scanned/merged PDFs directly to customer orders.
  - Local Notification Pickup & Renewal Reminders (`cscReminders`).

---

## Phase 2 — `v3.2.0`: CSC Billing, Udhar/Khata, Cashbook, Receipts & Security Lock
**Goal:** Complete financial counter operations in strict integer paise + protect customer data (+12 tools -> **54 live tools**).
- Quick CSC Counter Billing (`cscBillingPos`) with Govt Challan vs Service Charge margin breakdown.
- Customer **Udhar / Khata Book** (`khataLedger`) with atomic running balance updates & Khata Statement PDF (`khataStatementPdf`).
- Daily Cashbook (`dailyCashbook`), Portal Wallet Log (`walletTracker`), Shop Expense Log (`expenseLog`), Monthly Profit Report (`profitReport`).
- Bilingual **58mm / 80mm Thermal & A4 PDF Receipts** (`thermalReceiptPdf`, `a4InvoicePdf`) with embedded `NotoSansDevanagari` + UPI QR.
- **Security & Vault Upgrade (`appBackupPinVault`):** 4/6-digit PIN + Biometric Lock (`local_auth`) + encrypted `.cscbak` ZIP+SQLite backup/restore + Drive backup sync of DB snapshots.

---

## Phase 3 — `v3.3.0`: PVC ID Card Studio, Safe Aadhaar Tools & PDF Makers
**Goal:** Automate highest-volume physical print & certificate editing workflows (+20 tools -> **74 live tools**).
- **PVC / ID Card Print Studio (`pvcIdPrint`)** + **E-Aadhaar Smart Cut & Mask Print (`smartLongAadhaar`)** + **Auto 8-Digit Aadhaar Masking Redact (`maskAadhaarPdf`)**.
- Signature Extractor (`signatureStudio`), Shop Rubber Stamp (`rubberStamp`), QR/UPI Card Generator (`qrGeneratorStudio`).
- Extract/Delete/Insert/Reverse/Grayscale/Deskew/Flatten/Strip-Metadata PDF tools.
- Hindi/English Rich-Text Notice (`markdownToPdf`), Biodata/Resume Builder (`resumeMakerPdf`), Affidavit/Application Draft (`affidavitDraftPdf`), Shop Letterhead (`shopLetterheadPdf`), and 3 Preset Chains.

---

## Phase 4 — `v3.4.0`: Govt Exam Kits, Hindi Converter & Calculators
**Goal:** Eliminate external converter websites and calculator apps (+28 tools -> **102 live tools**).
- Exam Photo & Sign KB Kits (`kbPhotoResizer`, `sscUpscPresets`, `govtSchemeChecklist`, `thumbScanCrop`, `batchPhotoCompress`).
- Hindi **KrutiDev ↔ Unicode (Mangal)** converter (`krutiUnicodeConv`), Notice Composer (`hindiTranslitPad`), Bulk Renamer (`batchRenameTool`), Official `.gov.in` directory (`portalUrlDirectory`).
- 10 Offline Calculators & Indian Converters: Age Cut-Off, Land Area (`Bigha/Katha/Biswa/Hectare` state-wise), GST, Loan EMI, Cash Note Denomination Counter, Marks ↔ CGPA, Print Cost Estimator, Working Days, INR Number→Words (`EN/HI`), IFSC Validator.
- Remaining PDF Arrange/Convert utilities (Booklet Imposition, Margin Border, Header/Footer, Bates Number, CSV/Excel → PDF, Image Format Converter).

---

## Phase 5 — `v4.0.0`: 108+ Tools Full Polish, Localization & Optional LAN Counter Sync
**Goal:** Ship **108+ polished tools**, complete trilingual localization (`EN / HI / Hinglish`), and counter multi-device productivity (+6 tools -> **108+ live tools**).
- Full UI localization switch (`English`, `हिन्दी`, `Hinglish`) with `360×780` multi-script overflow verification.
- Optional **Shop Counter LAN / QR Sync** allowing a counter PC (Linux/macOS) and handheld phone scanner (Android) to transfer scans & work orders over local shop Wi-Fi without cloud uploads.
- Automated R8 release stress tests (`10,000` customer rows, `50-page` PDFs) and Play Store / Desktop release bundles.
