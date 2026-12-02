# UI & UX Guidelines (`docs/UI_UX_GUIDELINES.md`)

Standards ensuring **ProCscTools** stays effortless for counter operators working quickly on 360dp phones and desktop monitors.

---

## 1. Layout & Screen Composition

0. **Native App UI/UX Only (Zero Web Clones):** Even when building a tool whose functionality matches a `procsctools.in` web tool, NEVER copy web HTML/CSS layouts, web gradients, green/blue web toast banners, or website visual themes. Always build screens with ProCscTools' native layout grammar (`BackHeader`, `GlowSurface(colors: c.hero)` header, `GroupLabel`, `GroupCard`, `ListRow`, `SegmentedPill`, `FilterChipPill`, `AppBtn`, `SmoothReveal`) and Dark Red light/dark palette (`PaletteScope.of(context)`).
1. **Above-the-Fold Clarity:** Every top-level screen starts with clear breathing room, a single bold title (`largeTitle`), quick-search / Scan action (`HeaderScanButton`), and scannable `GroupLabel` + `GroupCard` / grid blocks.
2. **Card Density Discipline:** Tool grid cards show **icon tile (`ToolArtTile`), short 2–3 word title, and concise 1–2 line summary** (`maxLines: 2, overflow: TextOverflow.ellipsis`) — never cram extra badges, long paragraphs, or nested menus inside grid tiles.
3. **Scroll & Viewport Safety (`360×780` Standard):**
   - Horizontal filter chips and mode strips MUST sit inside `SingleChildScrollView(scrollDirection: Axis.horizontal)` or `Wrap`.
   - Button pairs must either sit in `Expanded` columns or `Wrap` so Hindi/Hinglish labels never trigger `RenderFlex overflow`.
4. **Minimum Touch Target:** Interactive buttons, icon buttons, corner drag handles, and list rows maintain `>= 44×44dp` (prefer `48×48dp` via `TapBounce` + padding).

---

## 2. Concise Operator Microcopy Rules

- **Action-First Labels:** Write `"Merge 3 PDFs"`, `"Save 4×6 Sheet"`, `"Add ₹250 Udhar"`, not verbose sentences like `"Click the button below to save your passport photo sheet to storage"`.
- **Friendly Domain Errors (`UserError`):** Explain *what happened* and *how to fix it* in 1 short sentence (e.g., `"This PDF is locked. Enter its password or run Remove Password first."`).
- **No Unnecessary Filler:** Omit redundant helper banners below self-explanatory inputs (`Phone`, `Page range`, `Amount ₹`). Reserve subtitles for subtle examples (`"1-3, 5, 8-"` or `"Offline · Searchable PDF"`).

---

## 3. Empty States, Loading & Feedback

- **Empty States (`EmptyState`):** Provide a calm icon (`MdiIcon`), short title (`"No saved files yet"`), 1-line next step, and 1–2 clear action buttons (`Scan`, `Pick PDF`).
- **Non-Blocking Progress:** Background native jobs (`PDFBox`, `OCR`, `DocVision.process`, Drive Sync) run asynchronously off the UI thread and display crisp inline spinners (`doing` text on `AppBtn`, `"Enhancing..."` badge in `ScanPagePreview`).
- **Confirmations for Destructive Actions:** Deleting files, deleting all saved data, or clearing drawings/khata entries requires explicit modal confirmation (`showConfirmDialog`). Financial deletions use soft-delete (`audit_logs`) with undo snackbar where feasible.
- **Haptic & Motion Feedback:** Use `TapBounce` scale feedback (`0.90–0.98`) on cards/shutters and crisp white shutter blink on camera capture.

---

## 4. Accessibility & Legibility

- Minimum contrast `>= 4.5:1` for body text and `>= 3:1` for large labels and active icons across both Light and Dark themes.
- Provide `semanticLabel` on icon-only controls (`MdiIcon(..., semanticLabel: ...)`) for screen readers.
- Support system text scaling gracefully up to `1.3x` without clipping titles or numbers (`maxLines` + `Flexible`).
