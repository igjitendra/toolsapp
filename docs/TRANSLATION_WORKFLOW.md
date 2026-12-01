# Translation & QA Workflow (`docs/TRANSLATION_WORKFLOW.md`)

Process for maintaining consistent, overflow-free **English (`en`)**, **Hindi (`hi`)**, and **Hinglish (`en_IN`)** translations as **ProCscTools** grows to 108+ tools.

---

## 1. Key Naming Convention

Use hierarchical `snake_case` keys grouped by module:
- `nav_home`, `nav_all_tools`, `nav_files`, `nav_settings`
- `tool_<toolId>_title`, `tool_<toolId>_desc`, `tool_<toolId>_cta`
- `csc_token_label`, `csc_khata_due_label`, `csc_receipt_paid`
- `err_empty_files`, `err_locked_pdf`, `err_invalid_pin`

---

## 2. Tone & Length Guidelines for CSC Operators

| Context | English (`en`) | Hindi (`hi`) | Hinglish (`en_IN`) |
|---|---|---|---|
| **Tool Button CTA** | `Merge 3 PDFs` | `3 PDF जोड़ें` | `3 PDF Jodein` |
| **Customer Udhar Due** | `₹250 Due` | `₹250 बाकी` | `₹250 Baaki` |
| **Paid Receipt Stamp** | `PAID IN FULL` | `पूरा भुगतान प्राप्त` | `Pura Jama / PAID` |
| **Scanner Steady Prompt** | `Hold steady...` | `कैमरा स्थिर रखें...` | `Seedha pakdein...` |

- **Length Budget Rule:** Hindi Devanagari translations should stay within **`1.25×`** the character width of English labels for tabs, chips, and buttons so `360×780` layouts never wrap awkwardly.

---

## 3. Translation PR & QA Checklist

Before marking any localized feature done:
1. Run key-parity check ensuring **100%** of keys present in `en` exist in `hi` and `en_IN` (zero missing key fallbacks in release).
2. Switch app locale at runtime in Settings → verify `HomeScreen`, `AllToolsScreen`, `ToolScreen`, `WorkOrderDeskScreen`, and `KhataLedgerScreen` render without `RenderFlex` overflow at `360×780` and `textScaler = 1.2`.
3. Export a sample Hindi invoice/receipt PDF and open in `ViewerScreen` to confirm matras & `₹` symbol render accurately without missing glyph boxes.
