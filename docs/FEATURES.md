# Complete Feature & Tool Catalogue (`docs/FEATURES.md`)

**ProCscTools** scales cleanly from **32 live tools (`v3.0.0`)** to **108 tools across 12 CSC Categories (`v4.0.0`)**.

> **Governance Rule:** Whenever a tool is added, renamed, promoted from `Planned` to `Live`, or removed, update this table and [`PROJECT_STATUS.md`](PROJECT_STATUS.md) + [`CHANGELOG.md`](CHANGELOG.md) in the same commit.

---

## Summary Count by Category

| # | Category | Live (`v3.0.0`) | Planned (`v3.1–v4.0`) | Total Target |
|---|---|---|---|---|
| 0 | **Capture & ID Photo Studio** | 7 | 3 | 10 |
| 1 | **Combine & Split PDF** | 11 | 1 | 12 |
| 2 | **Arrange & Clean PDF Pages** | 7 | 3 | 10 |
| 3 | **Fill, Stamp & Sign PDF** | 7 | 3 | 10 |
| 4 | **Protect, Shrink & OCR** | 4 | 4 | 8 |
| 5 | **Convert, Extract & Compare** | 6 | 4 | 10 |
| 6 | **Automate & Batch Chains** | 1 | 5 | 6 |
| 7 | **CSC Customer & Work Desk** | 0 | 10 | 10 |
| 8 | **CSC Billing, Khata & Cashbook** | 0 | 10 | 10 |
| 9 | **Govt Form & Portal Helpers** | 4 | 4 | 8 |
| 10 | **Calculators & Indian Converters** | 1 | 9 | 10 |
| 11 | **Templates, Makers & Shop Utilities** | 7 | 0 | 7 |
| — | **TOTAL** | **55** | **56** | **111** |

---

## Category 0–11: Current Live 55 Tools (`v3.1+` Verified)

*(Exact `id` and `section` match `pro_csc_tools/packages/pro_csc_core/lib/src/backend.dart`.)*

| Sec | Tool ID | Title | Input Kind | Primary Engine (Android / Cross-Platform) | Status |
|---|---|---|---|---|---|
| 0 | `scan` | Scan Document | `images` | CameraX + DocAligner ONNX + OpenCV + ML Kit / pure-Dart fallback | **Live (`v3.0`)** |
| 0 | `passportPhoto` | Passport Photo Print | `images` | `PassportWorkingImage` flood/brush studio + PDF/300DPI JPG | **Live (`v3.0`)** |
| 0 | `photoSignJoiner` | Photo & Sign Joiner | `images` | Pure-Dart `photo_sign_ops.dart` (14+ exam presets, crop/rotate, signature pad & paper whiten, dashed/dotted/rounded borders, target KB PNG/JPG) | **Live (`v3.1.0`)** |
| 0 | `imageKbStudio` | PAN & Image KB Studio | `images` | Pure-Dart `image_kb_ops.dart` (NSDL/UTI PAN, SSC, IBPS, UPSC presets, `px`/`cm`/`mm`/`inch` @ 96–300 DPI + JFIF DPI density, binary target KB compression, crop/rotate/flip, signature clean ink, sharpen, Name+DOP strip, JPG/PNG/PDF + batch) | **Live (`v3.1.0`)** |
| 0 | `resumeBuilder` | CSC Resume & CV Builder | `images` | Pure-Dart `resume_ops.dart` (`ResumeDocument` 9 biodata sections + custom sections, Passport Photo, Drawn Signature, Classic/Modern/Minimal ATS templates, Draft Store & multi-page A4 vector PDF) | **Live (`v3.1.0`)** |
| 0 | `pvcPrintStudio` | PVC & Multi-ID Print Studio | `images` | Pure-Dart `pvc_print_ops.dart` (`cr80WidthMm` `85.6×53.98mm`, Aadhaar/PAN/Voter/Ayushman/WA Doc, locked PDF auto-unlock & page render, mirror PVC tray, Crisp Color & Clean B&W filters, A4/4×6 PDF & high-DPI JPG) | **Live (`v3.1.0`)** |
| 0 | `cscIdCardMaker` | CSC ID Card Maker | `images` | Pure-Dart `id_card_ops.dart` (Code128-B + QR + Signature PNG + 5 ProCsc Card Styles + CR-80 PNG/PDF + A4 Sheet) | **Live (`v3.0+`)** |
| 1 | `merge` | Merge PDFs | `pdfs` | PDFBox lossless / pdfrx | **Live (`v3.0`)** |
| 1 | `alternate` | Alternate & Mix PDF | `pdfs` | PDFBox lossless / pdfrx | **Live (`v3.0`)** |
| 1 | `split` | Split PDF | `pdf` | PDFBox lossless / pdfrx | **Live (`v3.0`)** |
| 1 | `splitText` | Split PDF by Text | `pdf` | PDFBox `PDFTextStripper` / pdfrx | **Live (`v3.0`)** |
| 1 | `splitBookmarks` | Split PDF by Bookmarks | `pdf` | PDFBox outlines / pdfrx | **Live (`v3.0`)** |
| 1 | `splitHalf` | Split PDF in Half | `pdf` | PDFBox crop halves / pdfrx | **Live (`v3.0`)** |
| 1 | `splitSize` | Split PDF by Size | `pdf` | PDFBox size chunker / pdfrx | **Live (`v3.0`)** |
| 1 | `zip` | PDF to ZIP | `pdf` | `archive` ZIP + JPEG pages | **Live (`v3.0`)** |
| 1 | `extractPages` | Extract Specific Pages | `pdf` | Range parser + `organizePages` vector extract | **Live (`v3.1`)** |
| 1 | `deletePages` | Remove Selected Pages | `pdf` | Range complement + `organizePages` vector delete | **Live (`v3.1`)** |
| 1 | `reversePdf` | Reverse Page Order | `pdf` | Reversed page order via `organizePages` | **Live (`v3.1`)** |
| 2 | `organize` | Organize Pages | `pdf` | PDFBox page reorder / pdfrx | **Live (`v3.0`)** |
| 2 | `rotate` | Rotate PDF | `pdf` | PDFBox rotation vector / pdfrx | **Live (`v3.0`)** |
| 2 | `flip` | Flip PDF | `pdf` | PDFBox matrix transform / pdfrx | **Live (`v3.0`)** |
| 2 | `nup` | Multiple Pages Per Sheet | `pdf` | PDFBox FormXObject 2/4/6/9/16-up / pdfrx | **Live (`v3.0`)** |
| 2 | `crop` | Crop & Resize | `pdf` | PDFBox CropBox/MediaBox + Auto-crop OpenCV | **Live (`v3.0`)** |
| 2 | `removeBlankPages` | Remove Blank Pages | `pdf` | PDFBox + MD5 duplicate + blank detection | **Live (`v3.0`)** |
| 2 | `grayscalePdf` | Convert PDF to Grayscale | `pdf` | Luminance grayscale render + pure-Dart JPEG PDF | **Live (`v3.1`)** |
| 3 | `fillSign` | Fill & Sign | `pdf` | PDFBox vector text/draw/image overlay | **Live (`v3.0`)** |
| 3 | `watermark` | Add Watermark | `pdf` | PDFBox vector rotated text / pdfrx | **Live (`v3.0`)** |
| 3 | `pageNumbers` | Add Page Numbers | `pdf` | PDFBox margin numbers / pdfrx | **Live (`v3.0`)** |
| 3 | `redact` | Redact PDF | `pdf` | PDFBox solid black box + safe raster bake | **Live (`v3.0`)** |
| 3 | `metadata` | Edit PDF Details | `pdf` | PDFBox `PDDocumentInformation` / pure-Dart | **Live (`v3.0`)** |
| 3 | `qrPdf` | QR Stamp on PDF | `pdf` | PDFBox + ZXing QR / pure-Dart `qr` | **Live (`v3.0`)** |
| 3 | `rubberStamp` | CSC Shop / Approved Stamp | `pdf` | Pure-Dart stamp PNG + `fillAndSign` overlay | **Live (`v3.1`)** |
| 4 | `compress` | Compress PDF | `pdf` | PDFBox quality/downscale / pure-Dart | **Live (`v3.0`)** |
| 4 | `ocr` | OCR Scanned PDF | `pdf` | ML Kit Text Recognition (Android) / Tesseract | **Live (`v3.0`)** |
| 4 | `unlock` | Remove Password | `pdf` | PDFBox decryption / pdfrx | **Live (`v3.0`)** |
| 4 | `password` | Set Password | `pdf` | PDFBox AES-256 encryption / qpdf | **Live (`v3.0`)** |
| 5 | `imagesToPdf` | Images to PDF | `images` | `ImagesToPdfScreen` + `buildImagesPdfFromItems` (thumbnails, 90° rotate, sort, A4/Fit/Letter/A5/Legal, Auto/Portrait/Landscape, 0/10/20mm margin, 30–100% quality) | **Live (`v3.0+`)** |
| 5 | `pdfToImages` | PDF to Images | `pdf` | `pdfrx` high-DPI JPG/PNG | **Live (`v3.0`)** |
| 5 | `pdfToText` | PDF to Text / Markdown | `pdf` | PDFBox / `pdfrx` text extraction | **Live (`v3.0`)** |
| 5 | `pdfToDocx` | PDF to Word (.docx) | `pdf` | Pure-Dart OOXML `.docx` builder | **Live (`v3.0`)** |
| 5 | `comparePdfs` | Compare PDFs | `pdfs` | Unified text diff viewer | **Live (`v3.0`)** |
| 5 | `qrGeneratorStudio` | QR & UPI Generator | `images` | Pure-Dart `qr` + `image` + `pdf` (URL/UPI/WiFi/vCard/Text, Logo, PNG/SVG/PDF Poster) | **Live (`v3.0+`)** |
| 6 | `workflow` | PDF Workflow Builder | `pdf` | Sequential pure-Dart chain engine | **Live (`v3.0`)** |
| 7 | `cscCalculators` | CSC Calculators Suite | `images` | Pure-Dart `calculator_ops.dart` (Exam Age Cutoff, GST integer-paise CGST/SGST/IGST, Loan EMI + Yearly Amortization, CGPA ↔ %, Marks Percentage, Date Diff + Working Days) | **Live (`v3.1.0`)** |
| 7 | `notebookSticker` | Notebook Name Stickers | `images` | Pure-Dart `utility_makers_ops.dart` (5 themes, Student photo, vector emblems, Hinglish/English labels, 960×540 PNG & 2×5 A4 10-up Print PDF) | **Live (`v3.1.0`)** |
| 7 | `coverLetter` | Job Cover Letter Maker | `images` | Pure-Dart `utility_makers_ops.dart` (4 ATS styles, instant live composer, word count, Copy/Share & formatted A4 Vector PDF) | **Live (`v3.1.0`)** |
| 7 | `farmerDirectory` | AgriStack & Farmer Portals | `images` | Pure-Dart `utility_makers_ops.dart` (9 official National mKisan & State AgriStack Farmer Registry links + live search & CSC ID shortcut) | **Live (`v3.1.0`)** |
| 7 | `selfDeclaration` | Self Declaration PDF | `images` | Pure-Dart `forms_docs_ops.dart` (Income, Residence, Age/DOB, Missing Doc, Name Variation Swaghoshna Patra with Aadhaar masking, signature image & A4 PDF) | **Live (`v3.1.0`)** |
| 7 | `cscAffidavit` | CSC Affidavit Generator | `images` | Pure-Dart `forms_docs_ops.dart` (Name/Address/DOB/Certificate/Passport correction affidavits formatted with ₹10/₹20/₹50/₹100 physical stamp top margin) | **Live (`v3.1.0`)** |
| 7 | `salarySlip` | Salary Slip Maker | `images` | Pure-Dart `forms_docs_ops.dart` (Strict integer-paise Earnings/Deductions, Indian Crore/Lakh net salary words & Corporate A4 PDF) | **Live (`v3.1.0`)** |
| 7 | `whatsappDirect` | WhatsApp Direct & Bulk | `images` | Pure-Dart `quick_utility_ops.dart` (No-save `+91` direct link, CSC customer templates, Bold/Italic/Strike formatter, Branded QR PNG & Bulk broadcast list) | **Live (`v3.1.0`)** |
| 7 | `passwordGen` | Password & PIN Gen | `images` | Pure-Dart `quick_utility_ops.dart` (`Random.secure()` passwords, pronounceable mode, 4/6-digit PINs, entropy bits & 5-item batch list) | **Live (`v3.1.0`)** |
| 7 | `typingTest` | CPCT / SSC Typing Test | `images` | Pure-Dart `quick_utility_ops.dart` (`30s/60s/120s` live timer, offline CSC/India passages, Gross/Net WPM, accuracy % & best-score tracker) | **Live (`v3.1.0`)** |
| 7 | `farmerIdCard` | Farmer / Kisan ID Maker | `images` | Pure-Dart `farmer_color_ops.dart` (AgriStack Kisan Identity CR-80 Front+Back PDF with masked Aadhaar, Farmer QR, photo & Land/Survey holdings table + 1011×638 PNG) | **Live (`v3.1.0`)** |
| 7 | `colorPicker` | Color Picker & Palette | `images` | Pure-Dart `farmer_color_ops.dart` (HEX/RGB/HSL/HSV live converter, WCAG contrast checker, image pixel eyedropper & 6-color quantized palette extractor) | **Live (`v3.1.0`)** |

---

## Category 0–6 Expansion: 27 Planned Document & Studio Tools (`v3.3 – v4.0`)

| Sec | Planned ID | Title | Module Summary | Target Phase |
|---|---|---|---|---|
| 0 | `pvcIdPrint` | PVC ID Card Print Maker | Aadhaar/PAN/Voter/Ayushman Front+Back CR-80 1-up & 5-up A4 sheet | `v3.3.0` |
| 0 | `smartLongAadhaar` | E-Aadhaar Smart Cut & Print | Auto-crop bottom smart card from masked/regular e-Aadhaar PDF (with PIN unlock) | `v3.3.0` |
| 0 | `signatureStudio` | Transparent Sign Extractor | Photo signature cleanup → crisp black/blue PNG with transparent background | `v3.3.0` |
| 0 | `kbPhotoResizer` | Exam Photo & Sign KB Resizer | Exact px/DPI + target KB (`10–200 KB`) for SSC, UPSC, NTA, IBPS, RRB | `v3.4.0` |
| 0 | `batchPhotoCompress` | Batch Image Compressor | Bulk JPG/WEBP shrink for multi-doc CSC uploads | `v3.4.0` |
| 0 | `thumbScanCrop` | Biometric/Thumb Scan Prep | High-contrast thumbprint & left/right hand cropper for portal forms | `v3.4.0` |
| 1 | `insertPdfAt` | Insert PDF / Cover Page | Inject form/cover sheet at page `N` | `v3.3.0` |
| 2 | `bookletMaker` | Booklet / 2-Up Duplex Imposition | Fold-ready saddle-stitch page order | `v3.4.0` |
| 2 | `deskewPdf` | Auto-Straighten PDF Pages | OpenCV Hough deskew per scanned PDF page | `v3.3.0` |
| 2 | `addMarginBorder` | Add Margin / Stamp Border | Legal binding margin & frame addition | `v3.4.0` |
| 3 | `headerFooterPdf` | Add Header & Footer | Shop contact, ref ID, date header/footer batch stamp | `v3.4.0` |
| 3 | `batesNumberPdf` | Bates / Legal File Numbering | Sequential legal case/bundle page prefixing | `v3.4.0` |
| 3 | `maskAadhaarPdf` | Mask Aadhaar 8-Digit Redact | Auto-detect 12-digit patterns → mask first 8 digits visually + burn black redaction | `v3.3.0` |
| 4 | `stripMetadata` | Deep Metadata & Privacy Clean | Scrub producer, author, XMP, and embedded thumbnails | `v3.3.0` |
| 4 | `repairPdf` | Rebuild / Flatten Broken PDF | Re-encode malformed portal PDFs cleanly | `v3.4.0` |
| 4 | `flattenAnnotations` | Flatten PDF Form & Ink | Lock form fields & signatures permanently | `v3.3.0` |
| 4 | `pdfIntegrityHash` | File SHA-256 & Size Verifier | Verify portal checksums & integrity | `v4.0.0` |
| 5 | `csvToPdf` | CSV / Excel Table to PDF | Clean tabular register / beneficiary list PDF | `v3.4.0` |
| 5 | `markdownToPdf` | Hindi/English Rich Text to PDF | NotoSansDevanagari + Poppins Unicode PDF writer | `v3.3.0` |
| 5 | `imagesToZip` | Batch Export Images to ZIP | Export photo/scan sets neatly zipped | `v3.4.0` |
| 5 | `webpPngJpgConvert` | Image Format Converter | Offline JPG ↔ PNG ↔ WEBP conversion | `v3.4.0` |
| 6 | `chainScanOcrShrink` | Preset: Scan → OCR → 200KB | One-tap CSC portal-ready PDF chain | `v3.3.0` |
| 6 | `chainAadhaarPrint` | Preset: Unlock → Mask → PVC | Safe e-Aadhaar print workflow | `v3.3.0` |
| 6 | `chainBundleDocs` | Preset: Docs + Certs Merge + Compress | Merge 5+ docs & fit under portal MB cap | `v3.3.0` |
| 6 | `chainExamUpload` | Preset: Photo + Sign + PDF Kit | Complete exam form upload pack builder | `v3.4.0` |
| 6 | `batchFolderPdf` | Batch Folder Image → PDFs | Convert subfolders into separate PDFs offline | `v4.0.0` |

---

## Category 7–11: 44 Planned CSC Operations, CRM, Khata, Govt Portal & Calculator Tools

| Sec | Planned ID | Title | Summary | Target Phase |
|---|---|---|---|---|
| 7 | `cscWorkOrders` | CSC Work Order Desk | Full customer job queue (`queued → submitted → ready → delivered`) | `v3.1.0` |
| 7 | `cscTokenQueue` | Daily Counter Token Board | Token `#001` counter queue & wait tracker | `v3.1.0` |
| 7 | `cscCustomers` | Customer CRM & Directory | Searchable citizen phonebook, village/ward, work & khata links | `v3.1.0` |
| 7 | `cscServiceCatalog` | Service Rate Card Manager | Default govt + CSC fee templates (paise pricing) | `v3.1.0` |
| 7 | `cscReminders` | Pickup & Renewal Reminders | Due date alerts for certificates, insurance, PAN, renewals | `v3.1.0` |
| 7 | `panTracker` | PAN NSDL/UTIITSL Job Tracker | Ack no., status checklist & doc link template | `v3.1.0` |
| 7 | `edistrictTracker` | Caste/Income/Domicile Tracker | Token/application number tracking & renewal alerts | `v3.1.0` |
| 7 | `pmKisanTracker` | PM-KISAN & Ration Follow-up | Farmer/family KYC & correction job checklist | `v3.2.0` |
| 7 | `documentVaultLinks` | Job File & Receipt Vault | Link local PDFs/scans directly to customer work orders | `v3.1.0` |
| 7 | `dailyWorkSummary` | Daily Job Completion Report | Export end-of-day PDF summary of completed/pending jobs | `v3.2.0` |
| 8 | `cscBillingPos` | Quick CSC Counter Bill | Fast itemized checkout (`cash / upi / khata`) in integer paise | `v3.2.0` |
| 8 | `khataLedger` | Customer Udhar / Khata Book | Debit/Credit ledger per customer with instant balance & reminders | `v3.2.0` |
| 8 | `dailyCashbook` | Daily Cash-In / Cash-Out | Opening/closing cash + UPI register | `v3.2.0` |
| 8 | `walletTracker` | CSC / AEPS / Portal Wallet Log | Track Digipay, CSC Wallet, NSDL/UTI wallet top-ups & spends | `v3.2.0` |
| 8 | `thermalReceiptPdf` | 58mm / 80mm Thermal Receipt | Print/share compact Hindi/English POS receipt PDF | `v3.2.0` |
| 8 | `a4InvoicePdf` | A4 GST / Non-GST Invoice PDF | Full branded CSC shop invoice with UPI QR | `v3.2.0` |
| 8 | `expenseLog` | Shop Expense & Paper/Toner Log | Track rent, electricity, ink, paper roll costs | `v3.2.0` |
| 8 | `profitReport` | Monthly Revenue & Profit PDF | Service-wise income vs govt fee vs expenses report | `v3.2.0` |
| 8 | `khataStatementPdf` | Customer Khata Statement PDF | Download/share itemized ledger statement for dues recovery | `v3.2.0` |
| 8 | `commissionCalc` | CSC / Banking Commission Log | Track AEPS, BBPS, PAN, Insurance commission totals | `v3.4.0` |
| 9 | `sscUpscPresets` | SSC / UPSC / NTA Photo Kit | Verified dimension + KB + Name/DOP presets | `v3.4.0` |
| 9 | `govtSchemeChecklist` | Govt Scheme Document Checklists | Offline list of required docs (Aadhaar, Khatauni, Income, Bank, Photo) per service | `v3.4.0` |
| 9 | `krutiUnicodeConv` | KrutiDev ↔ Unicode (Mangal) | Offline Hindi legacy font to Unicode text converter | `v3.4.0` |
| 9 | `hindiTranslitPad` | Hinglish / Hindi Notice Composer | Write Hindi shop notices & save Unicode PDF | `v3.4.0` |
| 9 | `aadhaarMaskHelper` | Aadhaar Masking Guide & Tool | Check 8-digit mask rule before sharing | `v3.3.0` |
| 9 | `portalUrlDirectory` | Verified Official Portal Links | Categorized official `.gov.in` bookmarks + QR opener (no fake clones) | `v3.4.0` |
| 9 | `docExpiryChecker` | Certificate & ID Validity Tracker | Track Income cert (1/3 yr), Insurance, & Ration eKYC due dates | `v3.2.0` |
| 9 | `batchRenameTool` | Portal File Bulk Renamer | Clean file naming (`name_docType_date.pdf`) for uploads | `v3.4.0` |
| 10 | `ageEligibilityCalc` | Exam Age & Cut-Off Calculator | Exact Years-Months-Days age on a specific exam cut-off date | `v3.4.0` |
| 10 | `landAreaConverter` | Bigha / Katha / Hectare Converter | UP, Bihar, MP, Rajasthan, Haryana, Punjab state-specific land units | `v3.4.0` |
| 10 | `gstCalculator` | GST / Reverse GST Calculator | Exact paise-accurate 5%, 12%, 18%, 28% CGST/SGST split | `v3.4.0` |
| 10 | `loanEmiCalc` | Loan / EMI & Interest Calculator | Mudra / KCC / shop loan EMI + simple/compound interest | `v3.4.0` |
| 10 | `cashDenomCounter` | Cash Note Denomination Counter | Fast counter closing tally (`₹500, ₹200, ₹100, ₹50, ₹20, ₹10, coins`) | `v3.4.0` |
| 10 | `percentCgpaCalc` | Marks % ↔ CGPA Converter | Form-filling exam percentage/CGPA calculator | `v3.4.0` |
| 10 | `printCostEstimator` | Print / Photocopy / Lamination Pricing | Instant B&W/Color page + binding rate calculator | `v3.4.0` |
| 10 | `dateDiffWorkingDays` | Due Date & Working Days Calc | Estimate certificate turnaround dates offline | `v3.4.0` |
| 10 | `numberToWordsInr` | INR ₹ Number → Words (EN/HI) | Convert `₹12,450` to English & Hindi cheque/receipt words | `v3.4.0` |
| 10 | `ifscBranchLookup` | Offline IFSC Structure Validator | Validate 11-char IFSC format & bank code prefix offline | `v3.4.0` |
| 11 | `resumeMakerPdf` | Biodata / Resume PDF Builder | Job / marriage biodata offline multi-template PDF | `v3.3.0` |
| 11 | `affidavitDraftPdf` | Affidavit / Application Letter Maker | Offline structured application/declaration PDF templates (EN/HI) | `v3.3.0` |
| 11 | `rentReceiptMaker` | Rent Agreement / HRA Receipt PDF | Stamp-paper margin ready receipt & agreement builder | `v3.4.0` |
| 11 | `shopLetterheadPdf` | CSC Shop Letterhead & Notice Board | Printable PDF shop rate chart & "Aaj Kya Docs Layein" notice | `v3.3.0` |
| 11 | `certFrameMaker` | Certificate & Award Border Studio | Decorative border frame layout on A4/Landscape PDFs | `v4.0.0` |
| 11 | `appBackupPinVault` | Encrypted `.cscbak` Vault & App Lock | PIN/Biometric lock + encrypted SQLite & file archive backup/restore | `v3.2.0` |
