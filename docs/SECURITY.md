# Security Architecture (`docs/SECURITY.md`)

**ProCscTools** protects sensitive citizen documents (Aadhaar/PAN PDFs, certificates, scans) and shop financial records (khata, cashbook, customer contacts) stored locally on operator devices.

---

## 1. Document Encryption & Redaction (`v3.0.0` Live)

- **AES-256 PDF Password Protection (`setPassword` / `unlockPdf` / `removePassword`):**
  - On Android, `NativePdfEngine.setPassword` uses Apache PDFBox `StandardProtectionPolicy` with **256-bit key length (`encryptionKeyLength = 256`)** and full owner/user restrictions.
  - On Desktop, `PlatformPdfSecurity` invokes `qpdf --encrypt ... 256` cleanly without logging passwords.
  - Password validation blocks empty inputs cleanly with `UserError` (`failUser`).
- **True PDF Redaction (`redact` & planned `maskAadhaarPdf`):**
  - Renders opaque black rectangles (`#000000`) AND/OR burns flattened page images so underlying text streams cannot be highlighted/extracted post-redaction.

---

## 2. App Lock & Authentication (`v3.2.0`)

Because a single counter phone/tablet is often shared or briefly handed to customers while viewing photo previews:
- **Optional App PIN (`4` or `6` digits) + OS Biometric (`local_auth`):**
  - Operators can lock either **Entire App Launch** or specifically **CSC Desk / Khata / Backup Settings**.
  - **PIN Storage Rule:** Never store plaintext PINs. Derive a 32-byte key using **PBKDF2-HMAC-SHA256** (`100,000` iterations + random `16-byte` per-install salt stored in platform Keystore / secure preferences), keeping only `salt + derivedHash`.
  - **Brute-Force Throttle:** 5 consecutive wrong PIN attempts enforce a `30-second` cooldown timer.
  - **Recents Privacy (`FLAG_SECURE` option):** Allow toggling Android `FLAG_SECURE` to hide app thumbnails in the system task switcher when customer documents/khata are open.

---

## 3. Encrypted Backup Vault (`.cscbak`) (`v3.2.0`)

- Local manual backups and cloud snapshots package `pro_csc.db` (created safely via SQLite online backup/VACUUM INTO) + `PDF Tools/` + `scans/` metadata into a `.cscbak` archive.
- **Encryption Spec:**
  - When user supplies a vault passphrase (mandatory for encrypted exports), encrypt payload using **AES-256-GCM** with random 96-bit IV + PBKDF2-SHA256 key derivation (`100,000` iterations) + HMAC/GCM authentication tag verification BEFORE importing/replacing local data.
- **Google Drive Sync Transport:**
  - Uses HTTPS TLS (`googleapis.com`) authenticated via OAuth `drive.file` scope (app only accesses its own created folder, never unrelated user Drive files).

---

## 4. Secure Coding Rules

1. Never log passwords, OAuth tokens, PINs, masked Aadhaar strings, or customer phone numbers to `print`/`debugPrint` or Android `Log`.
2. Clean temporary MethodChannel files inside `finally` blocks immediately (`inF.deleteSync()`, `outF.deleteSync()`).
3. Enforce ProGuard/R8 minification (`isMinifyEnabled = true`) on release Android builds.
