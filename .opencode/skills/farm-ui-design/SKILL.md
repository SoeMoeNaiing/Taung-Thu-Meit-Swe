---
name: farm-ui-design
description: "Flutter UI/UX design system for Taung Thu Meit Swe (Myanmar farm app). Use when building, styling, or reviewing any screen, widget, theme token, or layout in this repo. Enforces pale/light green agriculture tokens, a shared component kit, bilingual EN/MY layout safety, and UI-only changes that preserve all flows, keys, and providers."
---

# Farm UI Design — Taung Thu Meit Swe

Act as a senior UI/UX engineer for a Myanmar agriculture app. Improve visual hierarchy,
clarity, and touch ergonomics **without changing product flows, navigation, state,
providers, data contracts, or existing widget keys**.

## Relationship to the installed `openui` skill

Use `openui` only for its **component-library and theming discipline**:

- One component-library contract: define reusable widgets with fixed roles, props,
  states, and defaults; screens compose them instead of inventing one-off styles.
- Role-based tokens: surfaces, text, borders, primary/secondary accents, states.
  Map roles, not raw colors, inside screens.
- Expose only the small set of components a screen needs, with clear names.

Do **not** add OpenUI packages, OpenUI Lang, a renderer, or OpenUI Gateway to this
Flutter app. It has no Flutter runtime and this app does not need generative UI.

## Hard constraints (never break)

1. Preserve all existing `Key(...)` values and text/l10n strings; tests depend on them.
2. Preserve GoRouter routes, tab switching, Riverpod providers, order/phone/location
   logic, AI scanning, voice, market, observations, and records behavior.
3. Every interactive control: at least 44px high; primary buttons 48–54px; large
   rounded-rectangle shapes (radius ~14), never pill/stadium buttons.
4. Bilingual EN + MY UI must fit **360px width** without overflow, including under
   wide test fonts (Ahem). Prefer `Expanded`/`Flexible`, `maxLines`, ellipsis, and
   `Wrap` over rigid Rows with long labels.
5. Keep `lib` analyzer clean (only the 3 pre-existing info lints).

## Color policy — green base, keep semantic accents

Pale sage and mint surfaces should dominate everyday UI (~80–85% of visible color):
canvas, cards, banners, chips, tips, heroes, section headers, and primary actions.
Keep sky blue and amber only as small semantic accents for weather/disease and
harvest/price. Never put pale green text on white; use deep forest or ink for text.

| Token role | Hex | Typical use |
| --- | --- | --- |
| `bgPage` | `#F2F8EE` | Pale sage page canvas |
| `bgSurface` | `#FFFFFF` | Cards, sheets, fields |
| `leafSurfaceAlt` | `#F7FBF3` | Tinted sections, soft rows |
| `leafMist50` | `#EAF6E7` | Hero washes, chip fills, icon badges |
| `brandTint` | `#DBF1DF` | Primary mint tint, selected backgrounds |
| `leafMint200` | `#C4E7C8` | Soft borders on tinted surfaces, progress track |
| `borderSubtle` | `#D6E7D4` | Card/input borders |
| `brandPrimary` | `#075B46` | Deep forest: primary buttons, key headings, icons |
| `leafMid` | `#2F7D5B` | Secondary green accent, subtle links |
| `textMain` | `#143327` | Near-black green body ink |
| `textMuted` | `#51685B` | Muted green-grey secondary text |
| `accentHarvest` / tint | `#D97706` / `#FEF3C7` | Harvest/price/attention only |
| `accentInfo` / tint | `#0284C7` / `#E0F2FE` | Weather/disease/info only |

Text contrast: deep forest or ink on white/mint; white on deep forest. Avoid
low-contrast mint text on white.

## Spacing, shape, elevation

- Page gutters: 16px; cards: radius 16; buttons/inputs: radius 14; small pills: 10–12.
- Card padding: 14–16px; section gaps: 12–16px.
- Shadows: very soft and green-tinted (`colors.shadowSoft`), or rely on subtle borders.
- App bar / nav bar: white or pale green surface, deep forest selected icon/label.
- Use `Theme.of(context).textTheme` styles with explicit color overrides; keep
  Myanmar line-height from the theme.

## Shared widget kit

Use and extend `lib/core/widgets/farm_ui_kit.dart`:

- `FarmCard` — standard white card with soft green border/shadow, optional tap.
- `FarmHeroCard` — pale-mint highlighted card with icon badge, title, subtitle,
  and a prominent action slot.
- `FarmSectionHeader` — icon + title (+ optional trailing) with green icon badge.
- `FarmActionButton` — primary / outline / soft / text variants with 54/52/50/44
  min heights and radius 14/12.
- `FarmTipBanner` — tinted actionable tip row/banner with icon chip.
- `FarmChip` / `FarmPill` — soft green or semantic-accent chips/status pills.
- `FarmIconBadge` — rounded tinted icon container.
- `FarmEmptyState` — friendly green illustration/icon + title + hint + action.

Screens should compose these or the theme's button/input/card themes. Do not
reintroduce ad-hoc radii or tiny tap targets.

## Screen patterns

- **Home**: disease-scan hero first (mint wash, 58px forest button), Today card
  with pale-green header band, green-tinted weather tips, 3 mint quick-action tiles,
  soft voice card, nearby-shop strip.
- **Shops**: mint weather banner, large Products/Shops mode buttons (deep forest
  selected), pale search field, visible Filters/Clear, single-column product cards
  on phones with full-width 48px Buy now, simplified shop cards with phone copy and
  View products.
- **Disease**: pale-green framing for capture/result, green status/confidence pills,
  numbered care-step cards; never alter scanning/result logic.
- **Market / Sell**: pale-green category chips, clear price/unit hierarchy, green
  primary post/contact actions, amber only for price/attention.
- **Observations / Records / Orders / Voice**: consistent FarmCard surfaces,
  section headers, status pills, empty states, and bottom sheets.

## Verification checklist

1. `dart format lib test` and `flutter analyze --no-pub lib` (only 3 pre-existing info lints).
2. Run theme/UI tests, `home_shops_smoke_test.dart`, and relevant feature tests.
3. Check 360px EN and Burmese layouts for overflow and reachable controls.
4. Confirm every pre-existing `Key(...)` and l10n string is unchanged.
5. Review `git diff` for UI-only changes before committing.
