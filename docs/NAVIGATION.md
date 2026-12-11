# Navigation & Route Architecture (`docs/NAVIGATION.md`)

**ProCscTools** uses a responsive 5-tab shell (`_MainShell` in [`main.dart`](../pro_csc_tools/lib/main.dart)) paired with focused full-screen workflows pushed over `Navigator.of(context)`.

---

## 1. Primary Shell Tabs (`AppTab`)

| Tab Enum | Display Label | Layout | Target Screen | Status |
|---|---|---|---|---|
| `AppTab.tools` | `Home` | Hero Scan card, Quick Scan/Bill/Khata Actions, Today's ERP Summary, Pending Khata & Work Orders, Pinned Tools shortcuts, Recent files & Pull-to-Refresh (full catalog strictly in `Tools` tab) | `HomeScreen` | **Live (`v3.1.0`)** |
| `AppTab.erp` | `ERP` | Pro CSC Shop ERP Hub: Overview Dashboard (`+ New Bill POS` / Quick Actions / Payment Split), Bills & Date-Range Reports, Work Order Tokens, Customer Khata, Pull-to-Refresh, Setup & JSON Backup | `ErpScreen` | **Live (`v3.1.0`)** |
| `AppTab.allTools` | `Tools` (`All Tools` on desktop) | Live search, Category filter chips, Pinned section + Pin/Input filters, Pull-to-Refresh & Grid/List toggle | `AllToolsScreen` | **Live (`v3.1.0`)** |
| `AppTab.files` | `Files` | Folders, Saved PDFs/scans/receipts, Google Drive synced browser, Multi-select & export | `FilesScreen` | **Live (`v3.0.0`)** |
| `AppTab.settings` | `Settings` | Theme (System/Light/Dark), OCR toggle, Google Drive sync, Storage, Privacy | `SettingsScreen` | **Live (`v3.0.0`)** |

---

## 2. Route-to-Screen Mapping Table

| Logical Route Name / Entry | Widget / Screen File | Arguments / Payload | Presentation | Status |
|---|---|---|---|---|
| `/consent` | `ConsentScreen` (`consent_screen.dart`) | `appState`, `onAccept` / `onClose` | Root gate (first launch) or modal | **Live** |
| `/onboarding` | `OnboardingScreen` (`onboarding_screen.dart`) | `appState`, `onDone` | Fullscreen wizard | **Live** |
| `/shell` | `_MainShell` (`main.dart`) | `appState` (`AppTab`) | Persistent adaptive shell | **Live** |
| `/tool/:toolId` | `ToolScreen` (`tool_screen.dart`) | `toolId`, `resume`, `onOpenViewer`, `onOpenFiles` | Fullscreen push | **Live** |
| `/tool/:toolId/editor` | `ToolEditorHost` (`page_editors.dart`) | `toolId`, `file`, `opts` (`organize/crop/fillSign/redact`) | Inline / fullscreen interactive canvas | **Live** |
| `/scanner` | `ScannerScreen` (`scanner_screen.dart`) | `scanId?`, `onOpenViewer` | Dark studio push | **Live** |
| `/scanner/review` | `ReviewScreen` (`review_screen.dart`) | `ScanDoc`, callbacks | Embedded review mode inside Scanner | **Live** |
| `/scanner/crop` | `ScanCropEditor` (`scan_editors.dart`) | `ScanPage` | `fullscreenDialog` push | **Live** |
| `/scanner/draw` | `ScanDrawEditor` (`scan_editors.dart`) | `ScanShot`, `cleanup: bool` | `fullscreenDialog` push | **Live** |
| `/scanner/reorder` | `ScanReorderSheet` (`scan_editors.dart`) | `List<ScanPage>` | `fullscreenDialog` push | **Live** |
| `/passport-studio` | `PassportPhotoScreen` (`passport_photo_screen.dart`) | `appState`, `onOpenViewer`, `onOpenFiles` | Fullscreen studio push | **Live** |
| `/studio/photo-sign-joiner` | `PhotoSignJoinerScreen` (`photo_sign_joiner_screen.dart`) | `appState`, `onOpenViewer`, `onOpenFiles` | Fullscreen studio push (`_smoothSlideRoute`) | **Live** |
| `/studio/image-kb` | `ImageKbStudioScreen` (`image_kb_studio_screen.dart`) | `appState`, `onOpenViewer`, `onOpenFiles` | Fullscreen studio push (`_smoothSlideRoute`) | **Live** |
| `/studio/resume-builder` | `ResumeBuilderScreen` (`resume_builder_screen.dart`) | `appState`, `onOpenViewer`, `onOpenFiles` | Fullscreen studio push (`_smoothSlideRoute`) | **Live** |
| `/studio/pvc-print` | `PvcPrintStudioScreen` (`pvc_print_studio_screen.dart`) | `appState`, `onOpenViewer`, `onOpenFiles` | Fullscreen studio push (`_smoothSlideRoute`) | **Live** |
| `/studio/csc-id-card` | `IdCardStudioScreen` (`id_card_studio_screen.dart`) | `appState`, `onOpenViewer`, `onOpenFiles` | Fullscreen studio push (`_smoothSlideRoute`) | **Live** |
| `/studio/images-to-pdf` | `ImagesToPdfScreen` (`images_to_pdf_screen.dart`) | `appState`, `onOpenViewer`, `onOpenFiles` | Fullscreen studio push (`_smoothSlideRoute`) | **Live** |
| `/studio/qr-generator` | `QrStudioScreen` (`qr_studio_screen.dart`) | `appState`, `onOpenViewer`, `onOpenFiles`, `onOpenQrStampTool` | Fullscreen studio push (`_smoothSlideRoute`) | **Live** |
| `/viewer` | `ViewerScreen` (`viewer_screen.dart`) | `path`, `name` | Fullscreen PDFium viewer | **Live** |
| `/csc/work-orders` | `WorkOrderDeskScreen` | `filterStatus?`, `tokenDate?` | Fullscreen push | **Planned (`v3.1.0`)** |
| `/csc/work-orders/:id` | `WorkOrderDetailScreen` | `workOrderId` | Fullscreen push | **Planned (`v3.1.0`)** |
| `/csc/customers` | `CustomerCrmScreen` | `pickMode?` | Fullscreen push / picker | **Planned (`v3.1.0`)** |
| `/csc/khata` | `KhataLedgerScreen` | `customerId?` | Fullscreen push | **Planned (`v3.2.0`)** |
| `/csc/billing` | `BillingPosScreen` (`billing_pos_screen.dart`) | `appState`, `onOpenViewer`, `initialCustomer?` | Fullscreen push | **Live (`v3.1.0`)** |
| `/studio/pvc-card` | `PvcIdCardScreen` | `cardPreset` (`aadhaar/pan/voter/abha`) | Fullscreen studio push | **Planned (`v3.3.0`)** |
| `/utilities/calculators` | `CalculatorsScreen` (`calculators_screen.dart`) | `appState` | Fullscreen push (`_smoothSlideRoute`) | **Live (`v3.1.0`)** |
| `/utilities/makers` | `UtilityMakersScreen` (`utility_makers_screen.dart`) | `appState`, `initialMode`, `onOpenViewer`, `onOpenFiles`, `onOpenTool` | Fullscreen push (`_smoothSlideRoute`) | **Live (`v3.1.0`)** |
| `/utilities/forms` | `FormsDocsScreen` (`forms_docs_screen.dart`) | `appState`, `initialMode`, `onOpenViewer`, `onOpenFiles` | Fullscreen push (`_smoothSlideRoute`) | **Live (`v3.1.0`)** |
| `/utilities/quick` | `QuickUtilitiesScreen` (`quick_utilities_screen.dart`) | `appState`, `initialMode`, `onOpenFiles` | Fullscreen push (`_smoothSlideRoute`) | **Live (`v3.1.0`)** |
| `/utilities/farmer-color` | `FarmerColorStudioScreen` (`farmer_color_studio_screen.dart`) | `appState`, `initialMode`, `onOpenViewer`, `onOpenFiles` | Fullscreen push (`_smoothSlideRoute`) | **Live (`v3.1.0`)** |
| `/security/pin-lock` | `PinLockScreen` | `mode` (`unlock/setup/change`) | Fullscreen modal gate | **Planned (`v3.2.0`)** |

---

## 3. Deep Links & Notification Payloads (`v3.1.0+`)

| Trigger | Payload URI / Intent Extra | Destination Behavior |
|---|---|---|
| Local Pickup / Renewal Notification | `procsctools://reminder?workOrderId=<id>` | Opens `WorkOrderDetailScreen` directly (after PIN Gate if Lock enabled). |
| Payment Due Reminder Notification | `procsctools://khata?customerId=<id>` | Opens `KhataLedgerScreen` filtered to that customer. |
| System `"Open With / Share PDF"` Intent | `content://...` or `file://...` | Opens `ViewerScreen` or offers quick Tool picker (`Merge / Compress / OCR / Sign`). |
| Live Scanner QR Detection Banner | `http(s)://...` or text | Opens via `url_launcher` or shares via `share_plus` without leaving Scanner. |
