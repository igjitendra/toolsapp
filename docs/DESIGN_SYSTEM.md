# Design System — Dark Red Brand Identity (`docs/DESIGN_SYSTEM.md`)

**Source of Truth in Code:** [`pro_csc_tools/lib/app/theme.dart`](../pro_csc_tools/lib/app/theme.dart), [`kit.dart`](../pro_csc_tools/lib/app/kit.dart), and [`icons.dart`](../pro_csc_tools/lib/app/icons.dart).

> **Rule:** Never hard-code ad-hoc hex colors or orange shades (`#FF5C34`, `#FF6A45`, etc.) in screens, and **never copy external website/web-tool UI/UX or color palettes**. Every screen MUST use ProCscTools' native UI/UX components (`kit.dart`) and Dark Red theme tokens via `final c = PaletteScope.of(context);`, `BrandColors.*`, or `ScanUiColors.*`.

---

## 1. Brand Color Tokens (`BrandColors`)

| Token | Hex | Visual Role |
|---|---|---|
| `BrandColors.crimson` | `#B91C1C` | Primary Dark Red brand accent, CTA fills, active controls, tool & UI icons |
| `BrandColors.cherry` | `#2B0B10` | Deep wine-maroon primary light-mode ink & dark floating bottom nav panel |
| `BrandColors.cool` | `#FDE8EA` | Pale blush-rose contrast surface (Hero pill, Recent panel, Tool Hero tile bg) |

---

## 2. Semantic Surface & Text Tokens (`AppPalette`)

| Token | Light Mode (`lightPalette`) | Dark Mode (`darkPalette`) | Usage |
|---|---|---|---|
| `c.bg` | `#F8F3F3` | `#120C0D` | Root Scaffold background |
| `c.surface` | `#FFFFFF` | `#1C1314` | Primary cards (`GroupCard`), tool cards, secondary buttons |
| `c.sunken` | `#F3E7E7` | `#271A1C` | Icon tile backdrop (`ToolArtTile`), sunken controls |
| `c.page` | `#FFFFFF` | `#26191B` | PDF/sheet document preview canvas |
| `c.ink` | `#2B0B10` | `#F2ECEC` | Primary headings & list titles |
| `c.sub` | `#7A5B60` | `#AE999B` | Subtitles, metadata lines |
| `c.faint` | `#B59DA1` | `#756063` | Inactive chevrons, muted placeholders |
| `c.line` | `#EBDCDC` | `#312022` | Hairline dividers inside `GroupCard` |
| `c.lineStrong` | `#DBC6C8` | `#452C30` | Outlined card & secondary button borders |
| `c.accent` | `#B91C1C` | `#DC2626` | **Dark Red** accent, buttons, sliders, switches, tool & settings icons |
| `c.accentSoft` | `#FEE2E2` | `#331518` | Soft dark-red pill tint (`HeaderScanButton`, `FolderGlyph`, chips) |
| `c.accentInk` | `#7F1D1D` | `#FCA5A5` | High-contrast red ink on `c.accentSoft` / `c.surface` |
| `c.onInk` | `#FFFFFF` | `#120C0D` | Foreground text/icons placed inside `c.ink` buttons (`BtnKind.primary`) |
| `c.hero` | `[#2B0B10, #6E1117, #B91C1C]` | `[#1D0C0E, #6B1116, #B91C1C]` | Signature Dark Wine → Dark Crimson `GlowSurface` hero gradient |
| `c.panel` | `#2B0B10` | `#1C1314` | Floating bottom navigation pill & dark control sheets |

### Scanner & Camera Dark Studio Tokens (`ScanUiColors`)
Used inside `ScannerScreen`, `ReviewScreen`, `ScanCropEditor`, `ScanDrawEditor`, `ScanReorderSheet`:
- `bg`: `#0E090A` | `panel`: `#1C1314` | `raised`: `#2B1D1F` | `line`: `#312022`
- `accent`: `#DC2626` (Camera live quad overlay, shutter steady progress arc, editor Done action)
- `accentSoft`: `#38DC2626` | `onAccent`: `#FFFFFF` | `scrim`: `#99000000`

### Semantic Status & File Type Tokens (`DocGlyph` & CSC Badges)
- **PDF File (`DocGlyph`):** bg `#FEE2E2`, ink `#991B1B`
- **DOCX File:** bg `#D7EFFF`, ink `#1D4ED8` | **Image:** bg `#DCFCE7`, ink `#15803D` | **ZIP:** bg `#F3E8FF`, ink `#7E22CE`
- **CSC Payment/Status Semantics (`v3.1+`):** Collected/Ready (`#15803D` on `#DCFCE7`), Pending Due/Udhar (`#B91C1C` on `#FEE2E2`), Portal Hold (`#B45309` on `#FEF3C7`).

---

## 3. Typography Scale (`AppType` — `Poppins` Family)

| Style | Size | Weight | Line Height | Usage |
|---|---|---|---|---|
| `largeTitle` | `32` | `600` (`SemiBold`) | `42` | Page headers (`All Tools`, `Files`, `Settings`) |
| `title` | `25` | `600` | `33` | Section hero & dialog titles |
| `hero` | `25` | `600` | `33` | Home greeting hero card |
| `body` | `15` | `400` (`Regular`) | `22` | Explanations & empty state copy |
| `item` | `15` | `500` (`Medium`) | `19.8` | List row titles |
| `button` | `15` | `600` | `19.8` | Button labels (`AppBtn`) |
| `bold` | `14` | `600` | `18.5` | Tool card titles & emphasis values |
| `med` | `13.5` | `500` | `17.8` | Editor toolbar indicators |
| `label` | `13` | `600` | `17.2` | Pill chips & compact badges |
| `small` | `13` | `400` | `19` | Secondary descriptions & subtitles |
| `num` | `12.5` | `500` | `16.5` | Token numbers, sizes, hero counters |
| `caption` | `11.5` | `500` | `16` | Uppercase section headers (`GroupLabel`, spacing `+1.4`) |

- **Handwritten Signature Font:** `Caveat` (`assets/fonts/caveat.ttf`) for typed signature previews inside Fill & Sign.
- **Icon Font:** Material Design Icons (`assets/fonts/mdi.ttf`, font family `'Mdi'`), accessed exclusively through verified codepoints in [`icons.dart`](../pro_csc_tools/lib/app/icons.dart).

---

## 4. Radii, Elevation & Layout Rules

- **Radii (`AppRadii`):** `tile = 10`, `control = 12`, `group = 16`, `card = 22`, `hero = 30`.
- **Buttons (`AppBtn`):** Height `50dp`; `BtnKind.accent` and `BtnKind.danger` fill with `c.accent` + `Colors.white` icon/text; `BtnKind.primary` uses `c.ink` + `c.onInk`; `BtnKind.secondary` uses `c.surface` + `1dp c.lineStrong` border.
- **Icon Contrast Rule:** Tool tiles (`ToolArtTile`), folder badges (`FolderGlyph`), settings leading icons, and list action icons use `c.accent`. Icons placed *inside* `c.accent` pills or `c.hero` cards MUST use `Colors.white` (or `BrandColors.crimson` inside light `BrandColors.cool` pills).
- **Responsive Breakpoints:**
  - `width < 600` (Phone down to `360dp`): 2-column tool grids, bottom floating nav pill (`height: 66`).
  - `600 <= width < 820` (Large Phone / Small Tablet): 3-column tool grids, bottom floating nav pill.
  - `width >= 820` (Tablet / Desktop): Left persistent `NavigationRail` (`width: 88`, `surface: c.panel`), 3–4 column grids, centered max-width forms.
