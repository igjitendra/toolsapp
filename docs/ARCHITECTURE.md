# System Architecture (`docs/ARCHITECTURE.md`)

**ProCscTools** uses a layered, clean **Core → Engine → Presentation** architecture where pure business logic and SQLite/storage data models are isolated in `pro_csc_core`, platform engines live behind abstract interfaces (`PdfBackend`, `PlatformFiles`), and Flutter widgets consume reactive `AppState`.

---

## 1. High-Level Component Diagram

```mermaid
flowchart TB
    UI["Flutter Presentation Layer<br/>(pro_csc_tools/lib/screens/ + lib/app/kit.dart)<br/>Dark Red Palette · Responsive 360px–Desktop"]
    STATE["Application State Layer<br/>(AppState ChangeNotifier + Feature Controllers)"]
    CORE["Pure-Dart Domain Core (pro_csc_core)<br/>ToolDef Catalog · Geometry · Passport Ops<br/>Khata Paise Math · StorageManager · DriveSync · SQLite DAOs"]
    ENGINE["Platform Engine Bridges (lib/engine/)<br/>NativeAndroid MethodChannel · PdfrxBackend · PlatformFiles"]
    ANDROID["Android Native Layer (android_native/)<br/>MainActivity.kt · NativePdfEngine (PDFBox + ML Kit)<br/>DocVision + PageDetector + DocModel (OpenCV + ONNX + ZXing)"]
    DATA["Local Persistence & Sync<br/>Files (PDF Tools/ & scans/) · SQLite (pro_csc.db WAL)<br/>Encrypted .cscbak Backup · Google Drive Sync"]

    UI --> STATE
    STATE --> CORE
    STATE --> ENGINE
    CORE --> DATA
    ENGINE --> CORE
    ENGINE -->|Android File-Path IPC| ANDROID
    ANDROID -->|Reads/Writes Temp & App Paths| DATA
```

---

## 2. Repository & Feature-First Modular Structure

### Current Active Structure (`v3.1.0` — Live PDF + Scan + Passport + CSC Shop ERP)
```text
pro_csc_tools/
├── packages/pro_csc_core/             # Pure Dart (NO Flutter dependencies)
│   ├── lib/pro_csc_core.dart          # Barrel export
│   ├── lib/src/
│   │   ├── models.dart                # OptDef, SignItem, ScanShot, ScanPage, ScanDoc, PickedFile
│   │   ├── geometry.dart              # Page sizes, N-up/scan layouts, range/box math
│   │   ├── backend.dart               # PdfBackend interface + 32-tool ToolDef catalog
│   │   ├── pure_ops.dart              # Pure-Dart PDF/Image/DOCX/QR/ZIP builders
│   │   ├── passport_ops.dart          # Passport studio engine & 300 DPI sheet imposition
│   │   ├── photo_sign_ops.dart        # Photo & Signature Joiner (exam presets, clean ink, border SDF, KB cap)
│   │   ├── image_kb_ops.dart          # PAN & Image KB Studio (NSDL/UTI/SSC/UPSC, px/cm/mm/in, KB binary cap, ink clean)
│   │   ├── resume_ops.dart            # Resume & CV Builder (biodata sections, drafts, multi-page A4 vector PDF)
│   │   ├── pvc_print_ops.dart         # PVC & Multi-ID Print Studio + WhatsApp doc cleanup (CR-80, mirror tray, A4/4x6)
│   │   ├── calculator_ops.dart        # Age Cutoff, Date Diff, GST integer-paise, Loan EMI, Percentage & CGPA engines
│   │   ├── utility_makers_ops.dart    # Notebook Stickers PNG/A4 PDF, Cover Letter Maker & Farmer Registry directory
│   │   ├── forms_docs_ops.dart        # Self Declaration, CSC Stamp Affidavit & Integer-Paise Salary Slip PDFs
│   │   ├── quick_utility_ops.dart     # WhatsApp Direct/Bulk/QR, Cryptographic Password/PIN Gen & Typing Speed Test
│   │   ├── farmer_color_ops.dart      # Farmer / Kisan ID CR-80 PNG+PDF & Color Picker / WCAG / Image Palette engine
│   │   ├── erp_models.dart            # Integer-paise CSC Shop ERP domain models & formatters
│   │   ├── erp_receipt_pdf.dart       # Offline A4 / 80mm / 58mm PDF receipt + UPI QR builder
│   │   ├── erp_store.dart             # Atomic JSON ERP repository (Work Orders, Khata, Cashbook, Rates, Portals)
│   │   ├── storage.dart               # File/folder JSON preferences & scan draft storage
│   │   └── drive_sync.dart            # 3-way Google Drive sync state & manifest reconciler
│   └── test/pro_csc_core_test.dart
├── lib/
│   ├── main.dart                      # App bootstrap, Dark Red MaterialApp, 5-tab Responsive Shell
│   ├── app/
│   │   ├── theme.dart                 # BrandColors, lightPalette, darkPalette, ScanUiColors, AppType
│   │   ├── icons.dart                 # Verified Material Design Icons codepoints (mdi.ttf)
│   │   ├── kit.dart                   # Reusable widgets: ToolArtTile, AppBtn, GroupCard, HeaderScanButton
│   │   └── state.dart                 # AppState (ChangeNotifier) wiring storage, ERP, backend & Drive sync
│   ├── engine/
│   │   ├── native_bridge.dart         # NativeAndroid MethodChannel client (file-path IPC + YUV live)
│   │   ├── pdfrx_backend.dart         # PdfBackend impl: routes Android→NativeAndroid, else PDFium/Dart
│   │   └── platform_services.dart     # File pickers, share, SAF export, OCR/Encrypt, Drive OAuth
│   └── screens/                       # Home, ErpScreen + ErpSheets, AllTools, ToolScreen, PageEditors,
│                                      # Scanner, Review, ScanEditors, PassportPhotoScreen, PhotoSignJoinerScreen,
│                                      # ImageKbStudioScreen, IdCardStudioScreen, ResumeBuilderScreen, PvcPrintStudioScreen,
│                                      # CalculatorsScreen, UtilityMakersScreen, FormsDocsScreen, QuickUtilitiesScreen,
│                                      # FarmerColorStudioScreen, QrStudioScreen, Files, Viewer, Onboarding, Consent, Settings
```
└── android_native/
    ├── proguard-rules.pro             # R8 keep rules for OpenCV, PDFBox, ML Kit
    └── kotlin/com/procsctools/toolsapp/
        ├── MainActivity.kt            # Coroutines Dispatchers.IO MethodChannel dispatcher
        ├── NativePdfEngine.kt         # Vector PDFBox ops + ML Kit OCR + ZXing stamps
        ├── DocVision.kt               # EXIF bitmap load, live YUV + ZXing QR, warp/filter/strokes
        ├── PageDetector.kt            # OpenCV Canny/Hough/Contour + DocModel corner snapping
        └── DocModel.kt                # OpenCV DNN DocAligner LC100 ONNX session loader
```

### Planned Feature-First Expansion Layout (`v3.1.0 – v4.0.0`)
New CSC Business, Khata, PVC Card, Calculator, and Security modules extend cleanly alongside existing packages without rewriting `v3.0.0` modules:
```text
pro_csc_tools/packages/pro_csc_core/lib/src/
├── db/
│   ├── database.dart                  # SQLite schema DDL, WAL setup, user_version migrations
│   └── daos/                          # customer_dao, work_order_dao, khata_dao, invoice_dao, reminder_dao
├── csc/                               # Token queue, billing/paise math, GST, land/age calculators, Kruti↔Unicode
└── security/                          # PIN PBKDF2 hashers, .cscbak AES-256-GCM zip packager

pro_csc_tools/lib/screens/
├── csc_desk/                          # WorkOrdersScreen, CustomerCrmScreen, TokenBoardScreen
├── khata_billing/                     # KhataLedgerScreen, BillingPosScreen, ReceiptPreviewScreen
├── studios/                           # PvcIdCardScreen, FormMakersScreen
└── utilities/                         # CalculatorsScreen, ConvertersScreen, PortalHelpersScreen
```

---

## 3. State Management & Data Flow Pattern

1. **`AppState` + Domain Repositories:**
   - Top-level `AppState` (`ChangeNotifier`) owns initialized `StorageManager`, `PdfrxBackend`, `DriveSyncManager`, and planned `CscDatabase` + `PinLockController`.
   - Complex screen workflows (`ScannerScreen`, `ReviewScreen`, `PassportPhotoScreen`, planned `WorkOrderDesk`) hold local transient UI state in focused `StatefulWidget` / screen controllers, committing durable changes back through repositories/DAOs and notifying `AppState` (`storage.notifyChanged()`).
2. **Thread & Memory Safety:**
   - Heavy native PDF/OpenCV/ML Kit execution on Android runs off the Main thread via `CoroutineScope(Dispatchers.IO)` in `MainActivity.kt`.
   - Heavy passport previews pre-decode once into `PassportWorkingImage` (`<= 900px`) and render previews at `<= 340px` (`Interpolation.linear`) so sliders stay 60fps.
   - Multi-page scans & PDFs NEVER accumulate raw full-resolution bitmaps across Binder IPC.
