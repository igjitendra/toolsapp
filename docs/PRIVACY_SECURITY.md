# Privacy & Permissions Engineering (`docs/PRIVACY_SECURITY.md`)

**ProCscTools** guarantees zero tracking, zero ads, and minimal OS permissions strictly tied to explicit user actions.

---

## 1. Permission Justification Matrix

| Platform / Scope | Permission | Triggered When | Required? | Rationale |
|---|---|---|---|---|
| **Android** | `android.permission.CAMERA` | User opens **Scan Document** | Only for live camera scan (gallery photo import works without camera permission) | Live edge detection (`DocVision`) & document capture; graceful Retry UI shown if denied. |
| **Android / Desktop** | System File Picker (SAF / `file_picker`) | User picks PDFs, images, or export folder | Interactive only | Never requests broad `MANAGE_EXTERNAL_STORAGE`; preserves scoped storage compliance. |
| **Android / iOS / macOS / Linux** | `android.permission.INTERNET` | Only when user explicitly taps **Google Drive Sync** or opens Feedback/External Links | Optional | Offline PDF/Scan/Passport/CSC Desk tools make **0 network calls** when Drive Sync is off. |
| **Google Drive** | OAuth scope `https://www.googleapis.com/auth/drive.file` | Only if user connects Google Drive in Settings | Optional | Least-privilege scope: reads/writes only files/folders created by ProCscTools itself. |
| **Android 13+ (`v3.1.0`)** | `android.permission.POST_NOTIFICATIONS` | Only if user creates a **Pickup / Renewal Reminder** | Optional | Fires local scheduled notification (`flutter_local_notifications`) for counter follow-ups. |
| **Android / iOS (`v3.2.0`)** | `USE_BIOMETRIC` | Only if user enables **Biometric App Lock** | Optional | Hardware fingerprint/face unlock for shop PIN bypass. |

---

## 2. PII & Citizen Document Protection Rules

1. **No Raw Aadhaar Storage in Database:** `customers.masked_id_ref` stores ONLY last-4 / masked identifiers (e.g., `XXXX-XXXX-4821`). Never auto-parse or retain full 12-digit Aadhaar numbers or bank PINs in SQLite text fields.
2. **Cache Auto-Hygiene:** `StorageManager.cleanScanFiles(...)` removes superseded temporary rendered JPGs cleanly; MethodChannel temp files (`procsc_native/`, `procsc_draw/`, `procsc_thumbs/`) are purged on completion.
3. **One-Tap Data Wipe (`Settings -> Delete all saved files` / `Reset Workspace`):** Permanently removes local PDFs, scans, and SQLite entries when an operator retires or clears a shared device.
4. **Telemetry Policy:** Zero Firebase, Crashlytics, AdMob, Mixpanel, Sentry, or device fingerprinting SDKs may ever be added to `pubspec.yaml` or Gradle dependencies.
