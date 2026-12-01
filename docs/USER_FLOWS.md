# End-to-End User Flows (`docs/USER_FLOWS.md`)

Visualizes the core journeys across **ProCscTools** (`v3.0.0` live + `v3.1–v3.2` CSC workflows). Route names match [`NAVIGATION.md`](NAVIGATION.md) and SQLite table names match [`DATABASE_SCHEMA.md`](DATABASE_SCHEMA.md).

---

## 1. App Startup, Consent & Security Gate

```mermaid
flowchart TD
    START["App Launch (main.dart)"] --> INIT["AppState.init() -> Load StorageManager & Preferences"]
    INIT --> AGREE{"termsAccepted()?"}
    AGREE -->|No| CONSENT["ConsentScreen (/consent)"]
    CONSENT -->|Accept| SHELL
    AGREE -->|Yes| LOCK{"PIN Lock Enabled? (v3.2+)"}
    LOCK -->|Yes| PINGATE["PinLockScreen (/security/pin-lock)<br/>PIN or OS Biometric"]
    PINGATE -->|Verified| SHELL
    LOCK -->|No| SHELL["_MainShell (Home / All Tools / Files / Settings)"]
```

---

## 2. Document Scanner → Review Editors → OCR PDF Export (`Live`)

```mermaid
sequenceDiagram
    participant U as Operator
    participant S as ScannerScreen (/scanner)
    participant N as NativeAndroid (DocVision / PDFBox)
    participant R as ReviewScreen & Editors
    participant ST as StorageManager & Viewer

    U->>S: Open Scanner (choose Doc / Book / ID Card / Whiteboard)
    S->>N: Decimated YUV frame (<=540px wide) via detectLiveYuv
    N-->>S: Live corners[8] + QR text
    U->>S: Auto Steady Hold (1100ms) or Tap Shutter / Import Photo
    S->>N: detectScanFile(srcPath) -> DocAligner ONNX + OpenCV corners
    S->>N: processScanImage (warp + flatten + filter + strokes)
    U->>R: Open Review -> Crop Loupe / Cleanup / Markup / Reorder / Filters
    U->>R: Tap Save PDF
    R->>N: buildScanPdf(sheets, imagePaths)
    opt Scan Searchable Enabled
        R->>N: ocrPdfFile (ML Kit Text Recognition)
    end
    R->>ST: saveBytes(name, 'pdf') -> cleanScanFiles -> Open /viewer
```

---

## 3. Passport Photo Print Studio (`Live`)

```mermaid
flowchart LR
    PICK["Pick 1+ Photos & Country/Exam Preset"] --> WORK["preparePassportWorkingImage (<=900px baked RGBA)"]
    WORK --> EDIT["Zoom/Pan/Straighten + Auto Flood BG / Manual Erase-Restore Brush + Studio Light + Name/DOP Strip"]
    EDIT --> MODE{"Export Mode?"}
    MODE -->|Print Sheet| PLAN["computePrintSheetPlan (4x6 / 5x7 / A4 / A5 / Letter, multi-page overflow)"]
    PLAN --> OUTPDF["Save 300 DPI Sheet PDF or JPGs -> /viewer or Share"]
    MODE -->|Single Exam Upload| KBFIT["encodeSinglePassportJpeg (20KB / 50KB / 100KB target loop)"]
    KBFIT --> SAVEJPG["Save Compressed JPG to ProCscTools/PDF Tools/"]
```

---

## 4. CSC Work Order → Billing → Khata → Receipt (`Planned v3.1–v3.2`)

```mermaid
flowchart TD
    NEW["Home / CSC Desk -> New Token & Work Order"] --> CUST["Select or Create Customer in `customers`"]
    CUST --> SVC["Pick Service (`service_catalog`) -> Auto-fill Govt Challan + Service Fee (paise)"]
    SVC --> SAVEWO["Insert `work_orders` (status='queued', token_date, token_number) + Optional Pickup Reminder"]
    SAVEWO --> ATTACH["Scan / Merge Customer Docs -> Attach to `work_order_files`"]
    ATTACH --> STATUS["Update status: queued -> submitted (Portal Ref No.) -> ready_for_pickup"]
    STATUS --> BILL["Open Billing POS (/csc/billing) -> Generate `invoices` + `invoice_items`"]
    BILL --> PAY{"due_paise > 0?"}
    PAY -->|Yes (Udhar / Partial)| KHATA["Transactional INSERT `khata_entries` ('debit_due') + UPDATE `customers.balance_paise`"]
    PAY -->|Paid Full (Cash/UPI)| RECEIPT
    KHATA --> RECEIPT["Render 58mm/80mm Thermal or A4 PDF Receipt (NotoSansDevanagari + UPI QR)"]
    RECEIPT --> DONE["Mark Work Order 'delivered' -> Share Receipt via WhatsApp / Print"]
```

---

## 5. Search, Filter, Reminders & Encrypted Backup Restore

```mermaid
flowchart LR
    R1["Scheduled Reminder Fires"] --> R2["Notification Tap: procsctools://reminder?workOrderId=..."]
    R2 --> R3["Unlock PIN Gate (if enabled) -> Open WorkOrderDetailScreen"]

    B1["Settings -> Backup & Restore"] --> B2["Export .cscbak (VACUUM INTO pro_csc.db + PDF Tools/ + manifest.json)"]
    B2 --> B3["Encrypt with AES-256-GCM (User Passphrase) -> Save Local / Upload Drive"]
    B3 --> B4["Restore checks GCM tag + SHA-256 + PRAGMA integrity_check before atomic swap"]
```
