# Privacy Policy (`docs/PRIVACY_POLICY.md`)

**Effective Date:** December 1, 2026  
**Application:** ProCscTools (`com.procsctools.toolsapp`)  
**Consent Screen:** Shown on first launch (`ConsentScreen`) and accessible anytime via `Settings -> Privacy Policy & Terms`.

---

## 1. Plain-Language Summary

**ProCscTools runs on your device.** Your PDFs, scanned documents, passport photos, customer records, work orders, receipts, and khata entries are stored locally on your own phone or computer. We do **not** run servers to collect your files, and we do **not** track your usage, show ads, or sell any data.

---

## 2. Data Processed Locally on Your Device

When you use ProCscTools:
- **PDF & Document Tools:** All merging, splitting, cropping, compressing, OCR text recognition (via on-device Google ML Kit / Tesseract), password locking, and redaction happen offline on your device.
- **Document Scanner & Passport Studio:** Camera frames and imported images are processed locally using on-device OpenCV and DocAligner models. Camera frames are never uploaded anywhere.
- **CSC Business Data (`v3.1+`):** Customer names, phone numbers, work orders, khata balances, and PDF receipts reside strictly in your local app storage.

---

## 3. Optional Google Drive Backup & Sync

- Network access is only used if **you** choose to turn on **Sync PDFs with Google Drive** in Settings.
- ProCscTools requests only the **`drive.file`** Google OAuth scope—meaning it can only read and write files/backups inside the dedicated `ProCscTools` folder it creates in your personal Google Drive, and cannot see the rest of your Google Drive.
- You can disconnect Google Drive anytime in Settings (`Change account` or turn toggle off), revoking local tokens cleanly.

---

## 4. Permissions We Request (and Why)

- **Camera:** Used only when you open the Document Scanner to capture pages or scan QR codes. You can deny camera access and still import photos from your gallery.
- **Notifications (when Reminders are enabled):** Used solely to alert you locally about customer pickup dates or certificate renewals.
- **Biometrics (when App Lock is enabled):** Verified directly by your device OS to unlock your app/khata; ProCscTools never receives your fingerprint or face data.

---

## 5. Third-Party Libraries

ProCscTools bundles open-source offline libraries (Apache PDFBox, OpenCV, Google ML Kit on-device Text Recognition, ZXing, PDFium via `pdfrx`) purely for local document processing—no third-party advertising or analytics SDKs are included.

---

## 6. Deleting Your Data

You have full control over your files and records:
- Delete individual files, folders, scans, or customer records directly inside the app.
- Use **Settings → Delete all saved files** (or uninstall the app) to erase local app data completely.
- Delete the `ProCscTools` folder from your Google Drive to remove synced cloud copies.

---

## 7. Contact & Feedback

For questions or privacy feedback, use **Settings → Send feedback** inside the app.
