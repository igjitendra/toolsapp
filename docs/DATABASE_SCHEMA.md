# SQLite Database Schema & Persistence Architecture (`docs/DATABASE_SCHEMA.md`)

**ProCscTools** uses a dual local persistence architecture:
1. **Live (`v3.0.0`) File & Draft Storage ([`StorageManager`](../pro_csc_tools/packages/pro_csc_core/lib/src/storage.dart)):** Local `ProCscTools/PDF Tools/` saved PDFs/images, `scans/` working drafts (`scan.json`), `pins.json`, `draft.json`, and `prefs.json`.
2. **Planned (`v3.1.0+`) Relational SQLite (`pro_csc.db`):** High-speed indexed persistence for CSC Customer CRM, Service Catalog, Work Orders, Token Queue, Khata/Udhar Ledger, Invoices/Receipts, Reminders, Templates, and Audit Logs.

> **Mandatory Precision Invariant:** All money columns (`*_paise`) MUST be `INTEGER` (`1 INR = 100 paise`). Never use `REAL` or floating-point numbers for prices, dues, taxes, or balances.

---

## 1. Entity-Relationship Diagram (Mermaid)

```mermaid
erDiagram
    customers ||--o{ work_orders : "requests"
    service_catalog ||--o{ work_orders : "classifies"
    work_orders ||--o{ work_order_files : "attaches"
    customers ||--o{ invoices : "billed_to"
    work_orders ||--o{ invoices : "generates"
    invoices ||--|{ invoice_items : "contains"
    customers ||--o{ khata_entries : "tracks_udhar"
    invoices ||--o{ khata_entries : "posts_due"
    work_orders ||--o{ reminders : "schedules"
    customers ||--o{ reminders : "follows_up"

    customers {
        TEXT id PK
        TEXT name
        TEXT phone
        TEXT village_ward
        TEXT masked_id_ref
        INTEGER balance_paise
        INTEGER is_archived
        INTEGER created_at
        INTEGER updated_at
        INTEGER deleted_at
    }
    service_catalog {
        TEXT id PK
        TEXT code
        TEXT name_en
        TEXT name_hi
        INTEGER default_fee_paise
        INTEGER govt_challan_paise
        INTEGER gst_bps
        INTEGER is_active
    }
    work_orders {
        TEXT id PK
        TEXT token_number
        TEXT token_date
        TEXT customer_id FK
        TEXT service_id FK
        TEXT title
        TEXT portal_ref_no
        TEXT status
        INTEGER fee_paise
        INTEGER govt_cost_paise
        INTEGER due_at
        INTEGER created_at
        INTEGER updated_at
        INTEGER deleted_at
    }
    work_order_files {
        TEXT id PK
        TEXT work_order_id FK
        TEXT file_rel_path
        TEXT doc_role
        INTEGER size_bytes
        INTEGER created_at
    }
    invoices {
        TEXT id PK
        TEXT receipt_no
        TEXT customer_id FK
        TEXT work_order_id FK
        INTEGER subtotal_paise
        INTEGER discount_paise
        INTEGER tax_paise
        INTEGER total_paise
        INTEGER paid_paise
        INTEGER due_paise
        TEXT payment_mode
        TEXT pdf_rel_path
        INTEGER issued_at
        INTEGER deleted_at
    }
    invoice_items {
        TEXT id PK
        TEXT invoice_id FK
        TEXT label
        INTEGER qty
        INTEGER unit_price_paise
        INTEGER gst_bps
        INTEGER line_total_paise
    }
    khata_entries {
        TEXT id PK
        TEXT customer_id FK
        TEXT invoice_id FK
        TEXT entry_type
        INTEGER amount_paise
        TEXT payment_mode
        TEXT note
        INTEGER entry_at
        INTEGER deleted_at
    }
    reminders {
        TEXT id PK
        TEXT customer_id FK
        TEXT work_order_id FK
        TEXT title
        INTEGER remind_at
        INTEGER is_done
        INTEGER created_at
    }
```

---

## 2. Mandatory Connection PRAGMAs

Executed automatically in `onConfigure` / `openDatabase` before every session:
```sql
PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;
PRAGMA synchronous = NORMAL;
PRAGMA temp_store = MEMORY;
PRAGMA busy_timeout = 5000;
```

---

## 3. Exact DDL Specification (`Schema v1`)

### 3.1 `customers`
Stores citizen/client profiles linked to work orders, khata ledger, and receipts.
```sql
CREATE TABLE customers (
    id             TEXT PRIMARY KEY,              -- UUID v4 / uid()
    name           TEXT NOT NULL,
    phone          TEXT NOT NULL DEFAULT '',
    village_ward   TEXT NOT NULL DEFAULT '',
    masked_id_ref  TEXT NOT NULL DEFAULT '',      -- Masked only (e.g. 'AADHAAR:XXXX-1234')
    notes          TEXT NOT NULL DEFAULT '',
    balance_paise  INTEGER NOT NULL DEFAULT 0,    -- Cached sum (+ = udhar due, - = advance)
    is_archived    INTEGER NOT NULL DEFAULT 0 CHECK (is_archived IN (0, 1)),
    created_at     INTEGER NOT NULL,              -- Epoch ms UTC
    updated_at     INTEGER NOT NULL,
    deleted_at     INTEGER                        -- Soft-delete tombstone for sync
);

CREATE INDEX idx_customers_name ON customers(name COLLATE NOCASE);
CREATE INDEX idx_customers_phone ON customers(phone);
CREATE INDEX idx_customers_active_bal ON customers(is_archived, balance_paise) WHERE deleted_at IS NULL;
```

### 3.2 `service_catalog`
Configurable CSC rate card with pre-seeded common Indian government/cyber services.
```sql
CREATE TABLE service_catalog (
    id                 TEXT PRIMARY KEY,
    code               TEXT NOT NULL UNIQUE,      -- e.g. 'PAN_NEW', 'CASTE_CERT', 'PVC_PRINT'
    category           TEXT NOT NULL,             -- 'govt_cert' | 'pan_id' | 'print_scan' | 'banking'
    name_en            TEXT NOT NULL,
    name_hi            TEXT NOT NULL,
    default_fee_paise  INTEGER NOT NULL DEFAULT 0 CHECK (default_fee_paise >= 0),
    govt_challan_paise INTEGER NOT NULL DEFAULT 0 CHECK (govt_challan_paise >= 0),
    gst_bps            INTEGER NOT NULL DEFAULT 0 CHECK (gst_bps >= 0 AND gst_bps <= 2800),
    is_active          INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
    sort_order         INTEGER NOT NULL DEFAULT 0
);
```

### 3.3 `work_orders`
Tracks counter tokens, portal acknowledgment IDs, job lifecycle, and due dates.
```sql
CREATE TABLE work_orders (
    id               TEXT PRIMARY KEY,
    token_number     TEXT NOT NULL,               -- e.g. 'T-001'
    token_date       TEXT NOT NULL,               -- 'YYYY-MM-DD' local shop date
    customer_id      TEXT NOT NULL REFERENCES customers(id) ON DELETE RESTRICT,
    service_id       TEXT REFERENCES service_catalog(id) ON DELETE SET NULL,
    title            TEXT NOT NULL,
    portal_name      TEXT NOT NULL DEFAULT '',    -- e.g. 'NSDL', 'e-District UP', 'PM-KISAN'
    portal_ref_no    TEXT NOT NULL DEFAULT '',    -- Ack / Application number
    status           TEXT NOT NULL DEFAULT 'queued'
                     CHECK (status IN ('queued','in_progress','submitted','portal_hold','ready_for_pickup','delivered','cancelled')),
    fee_paise        INTEGER NOT NULL DEFAULT 0 CHECK (fee_paise >= 0),
    govt_cost_paise  INTEGER NOT NULL DEFAULT 0 CHECK (govt_cost_paise >= 0),
    notes            TEXT NOT NULL DEFAULT '',
    due_at           INTEGER,
    completed_at     INTEGER,
    created_at       INTEGER NOT NULL,
    updated_at       INTEGER NOT NULL,
    deleted_at       INTEGER
);

CREATE INDEX idx_work_orders_date_status ON work_orders(token_date, status) WHERE deleted_at IS NULL;
CREATE INDEX idx_work_orders_customer ON work_orders(customer_id, created_at DESC);
CREATE INDEX idx_work_orders_portal_ref ON work_orders(portal_ref_no) WHERE portal_ref_no != '';
```

### 3.4 `work_order_files`
Links local PDFs/scans inside `ProCscTools/PDF Tools/` cleanly to Work Orders via relative paths (resilient across device restore / folder rename).
```sql
CREATE TABLE work_order_files (
    id             TEXT PRIMARY KEY,
    work_order_id  TEXT NOT NULL REFERENCES work_orders(id) ON DELETE CASCADE,
    file_rel_path  TEXT NOT NULL,                 -- Relative to StorageManager.rootFolder
    doc_role       TEXT NOT NULL DEFAULT 'supporting'
                   CHECK (doc_role IN ('supporting','submitted_form','acknowledgment','final_certificate','receipt')),
    size_bytes     INTEGER NOT NULL DEFAULT 0,
    created_at     INTEGER NOT NULL
);

CREATE INDEX idx_wo_files_order ON work_order_files(work_order_id);
```

### 3.5 `invoices` & `invoice_items`
Shop billing, GST/non-GST receipts, and payment tracking (`cash`, `upi`, `bank`, `khata`).
```sql
CREATE TABLE invoices (
    id              TEXT PRIMARY KEY,
    receipt_no      TEXT NOT NULL UNIQUE,         -- e.g. 'CSC-202612-0042'
    customer_id     TEXT REFERENCES customers(id) ON DELETE RESTRICT,
    work_order_id   TEXT REFERENCES work_orders(id) ON DELETE SET NULL,
    subtotal_paise  INTEGER NOT NULL CHECK (subtotal_paise >= 0),
    discount_paise  INTEGER NOT NULL DEFAULT 0 CHECK (discount_paise >= 0),
    tax_paise       INTEGER NOT NULL DEFAULT 0 CHECK (tax_paise >= 0),
    total_paise     INTEGER NOT NULL CHECK (total_paise >= 0),
    paid_paise      INTEGER NOT NULL CHECK (paid_paise >= 0),
    due_paise       INTEGER NOT NULL CHECK (due_paise >= 0),
    payment_mode    TEXT NOT NULL DEFAULT 'cash'
                    CHECK (payment_mode IN ('cash','upi','bank','khata','split')),
    pdf_rel_path    TEXT,
    issued_at       INTEGER NOT NULL,
    updated_at      INTEGER NOT NULL,
    deleted_at      INTEGER
);

CREATE TABLE invoice_items (
    id               TEXT PRIMARY KEY,
    invoice_id       TEXT NOT NULL REFERENCES invoices(id) ON DELETE CASCADE,
    service_id       TEXT REFERENCES service_catalog(id) ON DELETE SET NULL,
    label            TEXT NOT NULL,
    qty              INTEGER NOT NULL DEFAULT 1 CHECK (qty > 0),
    unit_price_paise INTEGER NOT NULL CHECK (unit_price_paise >= 0),
    gst_bps          INTEGER NOT NULL DEFAULT 0,
    line_total_paise INTEGER NOT NULL CHECK (line_total_paise >= 0)
);

CREATE INDEX idx_invoices_issued ON invoices(issued_at DESC) WHERE deleted_at IS NULL;
CREATE INDEX idx_invoice_items_inv ON invoice_items(invoice_id);
```

### 3.6 `khata_entries`
Atomic customer debit/credit ledger; every write updates `customers.balance_paise` inside one SQLite `transaction`.
```sql
CREATE TABLE khata_entries (
    id            TEXT PRIMARY KEY,
    customer_id   TEXT NOT NULL REFERENCES customers(id) ON DELETE RESTRICT,
    invoice_id    TEXT REFERENCES invoices(id) ON DELETE SET NULL,
    entry_type    TEXT NOT NULL CHECK (entry_type IN ('debit_due','credit_paid','adjustment')),
    amount_paise  INTEGER NOT NULL CHECK (amount_paise > 0),
    payment_mode  TEXT NOT NULL DEFAULT 'cash' CHECK (payment_mode IN ('cash','upi','bank','none')),
    note          TEXT NOT NULL DEFAULT '',
    entry_at      INTEGER NOT NULL,
    updated_at    INTEGER NOT NULL,
    deleted_at    INTEGER
);

CREATE INDEX idx_khata_customer_date ON khata_entries(customer_id, entry_at DESC) WHERE deleted_at IS NULL;
```

### 3.7 `reminders`
Schedules pickup, portal check, or certificate expiry alerts (`flutter_local_notifications`).
```sql
CREATE TABLE reminders (
    id             TEXT PRIMARY KEY,
    customer_id    TEXT REFERENCES customers(id) ON DELETE CASCADE,
    work_order_id  TEXT REFERENCES work_orders(id) ON DELETE CASCADE,
    title          TEXT NOT NULL,
    notes          TEXT NOT NULL DEFAULT '',
    remind_at      INTEGER NOT NULL,
    is_done        INTEGER NOT NULL DEFAULT 0 CHECK (is_done IN (0, 1)),
    created_at     INTEGER NOT NULL,
    updated_at     INTEGER NOT NULL
);

CREATE INDEX idx_reminders_due ON reminders(is_done, remind_at ASC);
```

### 3.8 `document_templates` & `audit_logs`
Stores saved shop header/stamp/PVC templates and immutable audit history for sensitive actions (deletions, reopened closed work orders, backup restores).
```sql
CREATE TABLE document_templates (
    id            TEXT PRIMARY KEY,
    kind          TEXT NOT NULL CHECK (kind IN ('shop_profile','pvc_preset','affidavit','biodata','receipt_footer')),
    name          TEXT NOT NULL,
    payload_json  TEXT NOT NULL,
    updated_at    INTEGER NOT NULL
);

CREATE TABLE audit_logs (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    entity_type TEXT NOT NULL,
    entity_id   TEXT NOT NULL,
    action      TEXT NOT NULL,                    -- 'delete_soft' | 'reopen_order' | 'restore_backup' | 'balance_reconcile'
    detail_json TEXT NOT NULL DEFAULT '{}',
    created_at  INTEGER NOT NULL
);

CREATE INDEX idx_audit_entity ON audit_logs(entity_type, entity_id);
```

---

## 4. Migration Strategy (`PRAGMA user_version`)

- Database schema versioning uses SQLite's built-in `PRAGMA user_version` (`1` for initial CSC release).
- **Rules for ALL Schema Changes:**
  1. Never destructively drop/recreate tables with user data on upgrade.
  2. Write idempotent incremental `if (oldVersion < N)` migration steps wrapped in transactions.
  3. Always add a corresponding migration unit test in `TESTING_QA.md` (`v(N-1) -> vN` upgrade preserving sample customers, work orders, and khata balances).
  4. Re-run `balance_paise` integrity verification on major ledger migrations.
