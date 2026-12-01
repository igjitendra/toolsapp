# Backup, Restore & Sync Architecture (`docs/BACKUP_RESTORE.md`)

**ProCscTools** protects operator files and business records against lost phones, accidental deletion, and multi-device counter handoffs using deterministic local snapshots + optional 2-way personal Google Drive sync.

---

## 1. Current Live Sync: 3-Way File Sync ([`DriveSyncManager`](../pro_csc_tools/packages/pro_csc_core/lib/src/drive_sync.dart))

- **Scope:** Syncs `ProCscTools/PDF Tools/` files and 1-level subfolders to the operator's personal Google Drive using `drive.file` least-privilege OAuth scope.
- **Sync Triggers:** Debounced `syncSoon()` on `StorageManager.notifyChanged()`, manual `Sync now` in Settings, and foreground resume when enabled.
- **3-Way Reconciliation:**
  - Compares `(local state, last synced manifest, remote Drive listing)` so remote deletions don't resurrect deleted files and offline edits aren't overwritten blindly.
  - Supports **Safe Rename & Move Relinking** (`relinkScanFolder`).

---

## 2. Planned CSC Business Backup Format (`.cscbak`, `v3.2.0`)

With `pro_csc.db` SQLite introduced in `v3.1.0`, local and cloud backups bundle both relational CSC records and document files cleanly:

### Bundle Structure (`.cscbak` = Encrypted ZIP or Plain ZIP when Local-Only)
```text
ProCscTools_Backup_20261201_1430.cscbak
├── manifest.json          # schema_version, app_version, device_id, created_at_utc, sha256 checksums, encrypted: bool
├── pro_csc.db             # Consistent SQLite snapshot created via `VACUUM INTO`
├── prefs/                 # pins.json, service_catalog overrides, shop_profile
└── files/                 # Optional: PDF Tools/ saved PDFs, receipts & scan archives
```

---

## 3. Conflict Resolution Strategy

When merging records across backup restore or optional counter LAN/Drive sync:
1. **Immutable Financial Append Rule (Never Drop Money History):**
   - `khata_entries`, `invoices`, and `audit_logs` are **append/soft-delete** records merged by UUID (`id`). Existing non-deleted ledger entries from either side are preserved (`UNION`), never silently overwritten, and `customers.balance_paise` is recomputed strictly from merged non-deleted `khata_entries`!
2. **Last-Write-Wins (LWW) for Mutable Entities:**
   - `customers` metadata, `work_orders`, and `reminders` compare `updated_at` (UTC epoch ms). Ties break deterministically on lexicographically greater device/record hash.
   - Tombstone `deleted_at` propagates deletions cleanly once newer than counterpart `updated_at`.
3. **File Collisions:** If two devices modify the same filename differently offline, preserve both by suffixing the older/remote copy (`invoice (conflict YYYY-MM-DD).pdf`) — **zero silent file loss**.

---

## 4. Zero-Data-Loss Atomic Restore Flow

```mermaid
flowchart TD
    A["Select .cscbak File / Drive Snapshot"] --> B{"Passphrase Set?"}
    B -->|Yes| C["PBKDF2 Key + AES-256-GCM Decrypt"]
    C -->|Auth Tag Fails| ERR["Abort Safely: Invalid Password / Corrupt File (0 Changes Applied)"]
    C -->|Valid| D
    B -->|No| D["Verify manifest.json + SHA-256 Checksums + SQLite PRAGMA quick_check"]
    D -->|Check Fails| ERR
    D -->|Valid| E["Save Pre-Restore Auto-Safety Snapshot (.pre_restore.cscbak)"]
    E --> F["Run Schema Migrations if backup schema < app user_version"]
    F --> G["Replace/Merge pro_csc.db + Sync Files Atomically -> Recompute Khata Balances"]
    G --> H["Log restore_backup in audit_logs -> Refresh AppState"]
```

- **Pre-Restore Safety Net:** Before touching live `pro_csc.db`, ProCscTools automatically writes a `.pre_restore.cscbak` safety copy in `cacheDir` so any mid-restore failure rolls back 100% cleanly.
- **Validation Gate:** Restore is aborted cleanly BEFORE overwriting active data if SHA-256 checksum verification, decryption GCM tag, or `PRAGMA integrity_check` fails.
