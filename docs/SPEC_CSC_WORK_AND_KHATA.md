# Deep-Dive Spec: CSC Work Desk, Khata & Billing (`docs/SPEC_CSC_WORK_AND_KHATA.md`)

**Target Milestones:** `v3.1.0` (CRM + Work Orders + Token Queue + Reminders) → `v3.2.0` (POS Billing + Khata Ledger + Thermal/A4 Receipts).  
**Schema Reference:** [`DATABASE_SCHEMA.md`](DATABASE_SCHEMA.md) | **Domain Rules:** [`DOMAIN_RULES.md`](DOMAIN_RULES.md)

---

## 1. Counter Workflow Design

Designed around how real Indian CSC / जन सेवा केंद्र counters operate under heavy footfall:
1. **Token First or Direct Job (`< 8 seconds` entry):** Tap `+ Naya Kaam` → auto-assign today's next token (`T-014`) → pick/type Customer (`name + 10-digit phone`) → pick Service from rate card (e.g., `Caste Certificate` — Govt fee `₹15`, Service charge `₹50`, Total `₹65` stored as `6500` paise).
2. **Portal Progress Tracking:** Record portal submission timestamp, `portal_ref_no` (NSDL Ack / e-District Reg / Ration ID), promised `due_at` date, and attach local scanned PDFs (`work_order_files`).
3. **One-Tap Status Chips:** Filter counter board immediately by `Queued`, `Submitted`, `Portal Hold`, `Ready for Pickup` (triggers WhatsApp/share `"Aapka certificate taiyar hai"` message!), or `Delivered`.

---

## 2. Integer-Paise Khata & Billing Rules

Every financial operation executes inside a single atomic SQLite transaction (`BEGIN IMMEDIATE ... COMMIT`):

### Checkout Flow (`BillingPosScreen`)
```text
Itemized Subtotal (paise)
  - Discount (paise)
  + Optional GST (half-up integer bps calculation, split equally into CGST + SGST)
  = Total Payable (`total_paise`)
```
- **Full Cash / UPI / Bank Payment:** `paid_paise = total_paise`, `due_paise = 0`.
- **Partial Payment or Full Udhar (`Khata`):** `due_paise = total_paise - paid_paise` (`> 0`). Requires non-null `customer_id`; atomically inserts `khata_entries(entry_type: 'debit_due', amount_paise: due_paise)` and increments `customers.balance_paise += due_paise`.
- **Udhar Recovery (`Jama / Receive Payment`):** Inserts `khata_entries(entry_type: 'credit_paid', amount_paise: paid_paise)` and decrements `customers.balance_paise -= paid_paise` cleanly.

### Ledger Integrity Guarantee
`customers.balance_paise` is backed by a periodic & migration verification check:
```sql
SELECT c.id, c.balance_paise,
       COALESCE(SUM(CASE WHEN k.entry_type = 'debit_due' THEN k.amount_paise ELSE -k.amount_paise END), 0) AS calc
FROM customers c
LEFT JOIN khata_entries k ON k.customer_id = c.id AND k.deleted_at IS NULL
GROUP BY c.id
HAVING c.balance_paise != calc;
```
Zero drift is tolerated; test suites verify random sequences of debits, credits, partial bills, and soft-deletes.

---

## 3. Bilingual PDF Receipts (`58mm / 80mm Thermal` & `A4`)

- **Formats Supported:**
  - `thermal_58`: `164 pt` wide (`58 mm`), auto-height compact POS roll
  - `thermal_80`: `226 pt` wide (`80 mm`), auto-height POS roll
  - `a4_invoice`: `595.28 × 841.89 pt` full shop GST/non-GST receipt
- **Required Receipt Content:** Shop Name & Address (`document_templates` `shop_profile`), `receipt_no`, Date `DD/MM/YYYY HH:mm`, Customer Name/Phone, Token/Ref No., Item table (Service, Qty, Amount `₹`), Subtotal, Discount, Paid, Balance Due (`बकाया`), and optional **UPI Pay QR Code** (`upi://pay?pa=...&am=...&cu=INR`) rendered offline via pure-Dart `qr`!
- **Fonts:** Embeds `Poppins` + `NotoSansDevanagari` so Hindi shop headers & service names render cleanly ([`FONT_AND_SCRIPT_SUPPORT.md`](FONT_AND_SCRIPT_SUPPORT.md)).
- **Pro Billing POS (`BillingPosScreen`), 9-Module ERP (`ErpScreen` + `ErpMoreViews`), Daily Income Chart & 4-in-1 Google Sheets Sync:**
  - Sequential `CSC-0001` bill numbering (`lastBillNumber` persisted in `ErpStore`), exact integer-paise discount-then-GST billing (`computeCscBillBreakdown`), explicit `₹0` custom pricing support, and 10 seeded CSC rate card services on first launch.
  - Full-screen / tablet split POS (`Create Bill` | `Live Preview`) with 10-digit mobile customer auto-lookup (`customerByPhone`), auto-saving new 10-digit customers, GST (`0/5/12/18/28%`), `Cash`/`UPI`/`Card`/`Udhar` modes, and 5-action `showBillInvoiceModal` (`Print / PDF`, `Download bill_CSC-XXXX.pdf`, `WhatsApp`, `Copy`, `New Bill`).
  - Dynamic invoice appearance (`ErpInvoiceSettings`: 4 templates `Professional`, `Modern`, `Elegant`, `Classic`, primary color swatches, border width/radius, header tint, font size) + Center Logo & UPI QR image persistence (`<= 2 MB` files under `erp/media/`) reflected in both in-app preview & PDF (`buildErpReceiptPdf`).
  - Reports date-range analytics (`ErpPeriodReport.dailyPoints`) with pure-Flutter `CustomPaint` Daily Income Bar Chart, Top Services revenue ranking, payment mode totals, and A4 Report PDF (`buildErpReportPdf`).
  - Google Sheets Live Sync (`ErpSheetsSyncService` + `kCscGoogleAppsScriptCode` for `Bills_History`, `Customers`, `Services`, `Full_Backup`), portable `smart_csc_backup_YYYY-MM-DD.json` export/import, and non-destructive Work Tokens / Cashbook / Khata ledger under `More`.
