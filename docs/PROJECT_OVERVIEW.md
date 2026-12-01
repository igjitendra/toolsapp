# Project Overview (`docs/PROJECT_OVERVIEW.md`)

## 1. Vision

**ProCscTools** exists to give every Indian Common Service Center (**CSC / जन सेवा केंद्र**), Lokvani/e-Mitra/Setu center, cyber cafe, stationery/photocopy shop, and power mobile user **one fast, offline-first, ad-free workspace** that handles **100+ daily document, photo, form, billing, and customer management tasks** cleanly.

Instead of switching between 6–8 ad-heavy scanner apps, web-based PDF uploaders, separate passport photo editors, handwritten khata notebooks, and calculator apps—risking customer Aadhaar/PAN leaks on untrusted cloud servers—**ProCscTools** processes everything **on-device**.

---

## 2. Problem Statement

CSC and digital seva operators face four chronic problems daily:
1. **Privacy & Compliance Risk:** Uploading customer Aadhaar, PAN, income/caste certificates, bank passbooks, and land records to random online PDF compressors or photo-background websites exposes sensitive citizen PII.
2. **Portal File Rejections:** Government portals (UPSC, SSC, NTA, State e-District, NSDL/UTIITSL PAN, PM-KISAN, Passport Seva) enforce strict KB limits (e.g., `20 KB`, `50 KB`, `200 KB`), exact pixel/mm dimensions, Name+DOP overlays, and clean signatures. Operators lose time resizing repeatedly.
3. **Fragmented Work Tracking & Udhar/Khata Leaks:** Operators juggle 20–80 pending customer applications daily (PAN corrections, caste certificates, Aadhaar prints, scholarships) on paper slips, forgetting pending balances (`उधार / बाकी`), portal acknowledgment numbers, and follow-up dates.
4. **Slow Mobile Hardware & Unstable Rural Internet:** Rural and semi-urban centers frequently lose internet connectivity; cloud-dependent tools halt counter operations completely.

---

## 3. Target Audience

| Segment | Primary Needs |
|---|---|
| **CSC / Jan Seva Kendra / e-Mitra / Setu Operators** | Fast multi-page PDF merge/compress/split, clean scanned certs, PVC ID print layouts, passport sheets, application status queue, customer khata, thermal/A4 receipts. |
| **Cyber Cafes & Photostat / Print Shops** | N-up booklet printing, passport photo 4×6/A4 sheets, photo+sign KB resizers, biodata/resume/rent-agreement PDF makers. |
| **Students & Exam Applicants** | Document scanning, compressing PDFs under 200 KB / 1 MB, resizing photo/signature under 20–50 KB with Name+DOP strip. |
| **Small Offices & Families** | Offline Fill & Sign, AES-256 PDF password protection, QR stamping, bill/receipt storage with optional personal Google Drive backup. |

---

## 4. Core Value Proposition

- **100% Local On-Device Execution:** Every PDF transform, ONNX edge detection, ML Kit OCR, passport studio render, and SQLite transaction runs locally with zero external upload required.
- **Zero Ads, Zero Subscriptions, Zero Analytics:** Clean Dark Red operator-grade interface built for 8+ hour counter shifts.
- **Cross-Platform Unity:** Shared pure-Dart business core (`pro_csc_core`) powers **Android**, **iOS**, **macOS**, and **Linux** counters, backed by native Android libraries (`PDFBox`, `OpenCV`, `ML Kit`, `ZXing`, `CameraX`) for maximum performance.
- **Scale to 100+ Tools:** Modular tool registry (`ToolDef` + `PdfBackend` + dedicated studio/desk modules) designed to expand cleanly from **32 live tools** (`v3.0.0`) to **108+ tools** across 12 CSC categories (`v4.0.0`).

---

## 5. Platform Scope

| Platform | Target Role | Execution Engine | Current Status |
|---|---|---|---|
| **Android** (API 24+) | Primary operator handheld & counter tablet | Flutter UI + `NativeAndroid` (PDFBox, OpenCV, DocAligner LC100 ONNX, ML Kit OCR, ZXing, CameraX) + PDFium (`pdfrx`) | **Live (`v3.0.0`)** — Release APK CI verified |
| **Linux Desktop** | CSC shop desktop PC / Ubuntu workstation | Flutter UI + `pdfrx` (PDFium) + Pure-Dart `pdf`/`image` + `tesseract`/`qpdf` | **Live source target** |
| **macOS** | Desktop power users & developers | Flutter UI + `pdfrx` + Vision/Tesseract/qpdf bridges | **Live source target** |
| **iOS** | Companion mobile scanner & PDF desk | Flutter UI + `pdfrx` + Camera + Vision OCR bridge | **Live source target** |
