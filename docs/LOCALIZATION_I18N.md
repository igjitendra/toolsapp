# Localization & Internationalization (`docs/LOCALIZATION_I18N.md`)

**ProCscTools** serves Indian CSC operators and citizen customers across **English (`en`)**, **Hindi Devanagari (`hi`)**, and **Hinglish (`en_IN`)** — both inside the app UI and in customer-facing PDF receipts/forms.

---

## 1. Supported Locales & Behavior

| Locale Code | Display Name | Audience & Use Case | Default Script |
|---|---|---|---|
| `en` | English | Formal govt terminology, technical PDF tools, desktop workspaces | Latin |
| `hi` | हिन्दी | Pure Hindi operators, village/block-level citizen receipts & notices | Devanagari (`देवनागरी`) |
| `en_IN` | Hinglish (Recommended Default Option) | Operators comfortable with familiar Hinglish counter labels (`"Naya Kaam"`, `"Udhar / बाकी"`, `"Receipt Share Karein"`) | Latin + standard INR (`₹`) |

---

## 2. Core i18n Engineering Rules

1. **Zero Hardcoded Strings Policy (`v3.1+` Rollout):**
   - All new screens, dialogs, errors (`failUser`), tool titles/descriptions, and receipt templates MUST resolve strings via `AppStrings.of(context)` / `S.of(locale)` (pure-Dart core error messages receive resolved locale codes or typed `UserErrorKey` mappers).
2. **Pluralization & Dynamic Placeholders:**
   - Support ICU/structured placeholders cleanly: `{count} files`, `{amount}` (`₹1,250.00`), `{customerName}`. Never concatenate translated sentence fragments awkwardly across Hindi/English word order!
   - Example:
     - `en`: `"Due ₹{amount} from {name}"`
     - `hi`: `"{name} से ₹{amount} बाकी हैं"`
     - `en_IN`: `"{name} par ₹{amount} baaki hai"`
3. **Number, Currency & Date Formatting:**
   - Always format INR currency using Indian numbering (`1,00,000.00`) in paise conversion helpers (`formatInr(int paise)`).
   - Display local dates consistently as `DD/MM/YYYY` (standard across Indian CSC & DOP passport photo strips), storing timestamps internally as UTC epoch ms.
4. **Domain Terms Kept Consistent Across Languages:**
   - Do not over-translate technical acronyms familiar across India: keep **`PDF`, `OCR`, `QR`, `DPI`, `PAN`, `Aadhaar`, `UPI`, `GST`, `CSC`, `PVC`** intact in all 3 languages (e.g., `"PDF जोड़ें (Merge)"`).
