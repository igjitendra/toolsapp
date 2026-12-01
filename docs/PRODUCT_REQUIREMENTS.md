# Product Requirements Document (`docs/PRODUCT_REQUIREMENTS.md`)

**Product:** ProCscTools (`com.procsctools.toolsapp`)  
**Current Baseline:** `v3.0.0` (32 tools live) → **Target Milestone:** `v4.0.0` (108+ CSC Tools & Complete Work Desk)

---

## 1. Functional Requirements Matrix

### Module F1 — Document Scanner & Vision (Live `v3.0.0`)
- **FR-1.1:** Live mobile CameraX preview with `YUV_420_888` frame streaming, native OpenCV + DocAligner LC100 ONNX quad detection, and animated corner overlay.
- **FR-1.2:** Toggle between **Auto capture** (1100ms steady hold trigger + shutter ring progress) and **Manual capture**, plus flash control (`Off / Auto / On`) and front/rear camera switching.
- **FR-1.3:** Live ZXing **QR code detection banner** with instant URL open & text share actions.
- **FR-1.4:** Multi-mode capture: `Document`, `Book` (auto 2-page split preview & PDF export), `ID Card` (front + back two-shot flow laid onto 1 ISO sheet), `Card`, and `Whiteboard`.
- **FR-1.5:** Fullscreen **Review editors**: 4-corner Crop with **2.5x magnifier loupe**, Cleanup (`Brush`/`Area`/`Auto` bg color/`Eyedropper`), Markup (`Pen`/`Rect`/`Ellipse`), drag-and-drop page Reorder, Rotate, live Filter thumbnails (`Original`, `Auto-color`, `Light text`, `Grayscale`, `Whiteboard`), Brightness/Contrast, Page Resize, and **Apply to all pages**.
- **FR-1.6:** Offline searchable PDF export (ML Kit on Android, Tesseract on desktop).

### Module F2 — Passport & ID Print Studio (`v3.0.0` Live → `v3.3.0` PVC Expansion)
- **FR-2.1 (Live):** Support multiple people/slots in one batch with country presets (`India 35×45 mm`, `India PAN 25×35 mm`, `US 2×2 in`, `UK/Schengen`, custom mm).
- **FR-2.2 (Live):** Pre-decoded `PassportWorkingImage` buffer for real-time zoom/pan/straighten sliders, auto border flood-fill BG removal + manual Erase/Restore brush, clothing/light studio tweaks, Name + DOP strip, border styling, multi-page `300 DPI` sheet imposition (`4×6`, `5×7`, `A4`, `A5`, `Letter`) with tick/dashed cut marks, and exact **KB-limit encoder** (`20 / 50 / 100 / custom KB`).
- **FR-2.3 (Phase v3.3):** **PVC / ID Card Layout Studio** — Dual-side (`Front + Back`) CR-80 (`85.6 × 54 mm`) exact sizing, auto bleed/trim guides, 1-up / 5-up A4 PVC tray imposition for Aadhaar, PAN, Voter EPIC, Ayushman, ABHA, and Driving Licence scans.

### Module F3 — Core PDF Manipulation & Workflows (Live `v3.0.0`, 30 Tools)
- **FR-3.1:** Support all 30 non-capture PDF tools defined in [`FEATURES.md`](FEATURES.md) via unified `ToolDef` / `PdfBackend` contracts, running losslessly on Android (`PDFBox`) and seamlessly across desktop/iOS (`pdfrx` + pure-Dart `pdf`).
- **FR-3.2:** Multi-step sequential **Workflow Builder** (`workflow`) allowing any valid chain of steps without temp disk bloat.

### Module F4 — CSC Work Tracker, Customer CRM & Token Queue (Phase `v3.1.0`)
- **FR-4.1:** Register customers (`customers`) with phone number, village/ward, optional last-4 masked ID ref (never store full raw Aadhaar numbers in plain notes!), and history.
- **FR-4.2:** Create daily **Token Queue** & **Work Orders** (`work_orders`) mapped to a **Service Catalog** (`service_catalog`, e.g., PAN New, Caste Cert, Income Cert, Domicile, Ayushman Print, Passport, PM-KISAN KYC) storing portal acknowledgment/reference ID, promised delivery timestamp, status (`queued → submitted → portal_pending → ready_for_pickup → delivered | cancelled`), and attached local scan/PDF links (`work_order_files`).

### Module F5 — CSC Billing, Cashbook, Khata & PDF Receipts (Phase `v3.2.0`)
- **FR-5.1:** All fees, govt challan costs, service margins, discounts, GST, payments, and udhar balances MUST use **exact integer paise (`int`)**.
- **FR-5.2:** Record customer **Khata / Udhar ledger entries** (`khata_entries` — `debit_due` / `credit_paid`) with atomic running balance updates and WhatsApp-ready payment summary text.
- **FR-5.3:** Generate bilingual (English / Hindi Devanagari) **Thermal (58mm / 80mm)** and **A4 PDF Receipts** (`invoices` + `invoice_items`) with shop header, receipt number, itemized breakdown, payment mode (`cash / upi / bank / khata`), and embedded QR code.

### Module F6 — Govt Form Utilities, Templates, Calculators & Converters (Phase `v3.3.0 – v3.4.0`)
- **FR-6.1:** Ready offline form & document makers: Resume/Biodata Maker, Rent Agreement / Affidavit Draft Builder, Shop Letterhead / Quotation PDF, Certificate Border Frame Maker.
- **FR-6.2:** Exam & Govt Portal Helpers: SSC/UPSC/NTA/IBPS Photo+Sign Bundle Resizer, Batch Image KB Compressor, Aadhaar/PAN Visual Masking Redactor presets, Hindi **KrutiDev-010 ↔ Unicode (Mangal)** converter.
- **FR-6.3:** Offline Calculators: Cut-off Age & Eligibility Calculator, Indian Land Area Converter (`Bigha / Katha / Biswa / Dhur / Hectare / Acre / SqFt` with state presets), GST & Reverse GST, Loan EMI, Cash Note Denomination Counter, CSC Commission Estimator.

### Module F7 — Security, Reminders, Multi-Language & Sync (`v3.1.0 – v4.0.0`)
- **FR-7.1:** Local pickup & follow-up due **Reminders** (`reminders`) with notification deep links straight to the matching Work Order or Khata account.
- **FR-7.2:** Optional **4/6-digit App PIN + Biometric Lock** guarding Customer Desk, Khata/Cashbook, or whole app launch, plus encrypted `.cscbak` ZIP+SQLite backup.
- **FR-7.3:** Full **English, Hindi (देवनागरी), and Hinglish** runtime switching with zero layout clipping.

---

## 2. Non-Functional Requirements (NFRs)

| Category | Measurable Target |
|---|---|
| **Offline Availability** | **100%** of PDF, Scan, Passport, Work Order, Khata, Calculator, & Converter workflows succeed in Airplane Mode. |
| **Numeric & Financial Accuracy** | Zero floating-point drift on INR amounts (`int` paise everywhere; unit-tested to ₹0.00 discrepancy). |
| **Responsive UI** | Zero `RenderFlex` overflow across `360×780` portrait phones, foldable screens, tablets, and `1280×800` desktops. |
| **Scanner Latency** | Live quad detection <= `150ms`/frame on mid-range Android (decimated YUV `<= 540px` wide); Binder IPC always `< 500 KB` per call (well under Android 1 MB limit). |
| **Data Durability** | SQLite `PRAGMA journal_mode = WAL`, `PRAGMA foreign_keys = ON`, transactional writes (`BEGIN IMMEDIATE`), and zero-data-loss restore validation. |
| **Privacy** | Zero third-party analytics/ad SDKs; user files never leave device except explicit user-enabled Google Drive sync (`drive.file` app scope). |
