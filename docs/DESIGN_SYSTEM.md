# Taung Thu Mate Swe — design system baseline

Generated with the installed `ui-ux-pro-max` Flutter guidance and adapted to
the existing farm identity. The pale-green brand palette remains the source of
truth; the new layer adds dark mode, a strict 8-point rhythm, glass surfaces
on every card, and navigation/back-button rules.

## Visual direction

- **Style:** Organic Biophilic + layered glass. Calm, professional, high
  contrast, no generic purple gradients.
- **Hierarchy:** full-bleed hero on Home → clear section headers → one primary
  action per card → supporting metadata in muted text.
- **Surfaces:** pale sage canvas, glass cards over soft mint/amber ambience,
  mint tinted sections, pale-green primary actions with dark-green ink. Amber
  only for price/attention; sky blue only for weather/disease information.

## 8-point grid

| Token | Value | Use |
| --- | ---: | --- |
| `space1` | 8 | icon/label gaps, chip padding |
| `space2` | 16 | page gutter, card padding, section gap |
| `space3` | 24 | major blocks |
| `space4` | 32 | screen bottom breathing room |
| `space5` | 40 | hero vertical rhythm |
| `space6` | 48 | minimum primary action height |

4px is allowed only for optical micro-adjustments. Cards use radius 16,
buttons/inputs 14, small pills 10–12, hero 20.

## Type scale

| Role | Size | Weight | Line height |
| --- | ---: | ---: | ---: |
| Display | 28 | 700 | 1.25 |
| Headline | 22 | 600 | 1.3 |
| Title | 18 | 600 | 1.35 |
| Subtitle | 16 | 600 | 1.4 |
| Body | 15 | 400 | 1.4–1.5 |
| Body small | 13 | 400 | 1.4–1.5 |
| Label | 13 | 600 | 1.3 |

Myanmar text keeps the bundled Noto Sans Myanmar family and the existing
generous line-height (1.5) from `AppTheme`.

## Color tokens

Semantic roles: `brandPrimary` is the pale fill for primary actions and
badges; `brandStrong` is the dark-green (light mode) / bright mint (dark mode)
foreground for text, icons, focus and indicators; `onBrand` is the ink drawn
on `brandPrimary` fills. `ColorScheme.primary` maps to `brandStrong` so white
`onPrimary` stays readable in light mode. SnackBar action text uses
`brandPrimary` against the dark SnackBar background in both themes.

Light tokens:

- `bgPage`: `#F2F8EE`, `bgSurface`: `#FFFFFF`, `leafSurfaceAlt`: `#F7FBF3`
- `leafMist50`: `#EAF6E7`, `brandTint`: `#DBF1DF`
- `brandPrimary`: pale green `#A9DEB7`
- `brandStrong`: deep brand green `#075B46`, `onBrand`: `#0B3B2C`
- `textMain`: `#143327`, `textMuted`: `#51685B`, `borderSubtle`: `#D6E7D4`
- Heroes are pale green: `heroStart` `#DDF3E2`, `heroEnd` `#B7E5C4`,
  `onHero` `#0B3B2C`

Dark tokens:

- `bgPage`: deep forest ink (`#07130F`), `bgSurface`: raised pine (`#0E1F19`)
- `leafSurfaceAlt`: `#0B1914`, `leafMist50`: `#122920`, `brandTint`: `#173A2E`
- `brandPrimary`: bright mint (`#7FE3B7`), `brandStrong`: `#9BF0C4`,
  `onBrand`: `#042117`
- `textMain`: `#EAF7EF`, `textMuted`: `#A9C4B6`, `borderSubtle`: `#244438`
- Heroes stay deep: `heroStart` `#103B2E`, `heroEnd` `#1B5C47`,
  `onHero` `#EAF7EF`
- Ambient glows: translucent mint and amber radial lights behind glass.

Glass surfaces use `FarmGlassSurface` with a default 18px `BackdropFilter`
blur, a subtle `glassSurface` tint, a diagonal `glassHighlight` wash, a 1px
specular top edge, and dual soft shadows. `FarmCard` renders its own glass
layer internally (`ClipRRect` + `BackdropFilter` blur 14 + transparent
`Card` + gradient `Ink`), so every card is glassmorphic without nesting a
`FarmGlassSurface` inside it. In dark mode the ambient background sits behind
the glass so surfaces pick up a soft green/gold glow without reducing text
contrast. Bottom sheets stay solid (`bgSurface`) for readability; all tappable
cards keep the same 44dp+ targets and readable semantic text tokens.

## Floating chrome and navigation

- **Top bar:** `home_top_bar` is a floating glass pill inside `SafeArea` with
  12px side margins and radius 22. It holds the farmer logo
  (`home_brand_logo` in `home_brand_medallion`, 38px, from
  `assets/farmer.png`), the brand title (`home_app_title`), a 44px language
  toggle (`locale_toggle_button`), and a 44px settings button
  (`settings_button`). The logo stays visible at all widths, including 360px;
  below 480px the title uses a compact 14.5px size and the toggle narrows to
  88px (100px on wider layouts); the pending-sync pill only appears at 600px
  and wider. It auto-hides after 28px of downward scroll (once past 12px),
  returns on upward scroll, at the top, or on tab change, and stays pinned on
  the Records tab. Hidden state uses `AnimatedSlide` + `IgnorePointer` +
  `ExcludeSemantics`.
- **Bottom navigation:** `farm_bottom_nav` is a glass dock (radius 24, height
  68, 44px targets) wrapping a transparent `NavigationBar`; `extendBody` is
  true. A small amber badge appears on Records when notes are pending.
- **Desktop rail:** at 760px and wider, `farm_rail_nav` wraps a transparent
  `NavigationRail` in the same glass panel below the top inset. Do not set
  `elevation: 0` on `NavigationRail`; leave elevation null.
- **Insets:** shell tabs receive `topInset = statusBarTop + 68` and
  `bottomInset = 96` on mobile (24 on rail) so content clears the floating
  chrome.
- **Labels:** Home / Shops / Market / Records in English; ပင်မ / ဆိုင်များ /
  ဈေးကွက် / မှတ်တမ်း in Myanmar.

## Navigation rules

- Every pushed route has a visible back control; Android back pops the current
  route.
- On the tab shell, back returns through the user's tab history before leaving
  the app; exiting from Home requires a second back within two seconds.
- Back never silently discards a multi-step flow or jumps directly to Home
  when a previous screen exists.
- Bottom navigation uses at least 44dp targets, safe-area padding, and the
  glass dock; the desktop rail mirrors the same four destinations.

## Shops tab

- **Header:** one glass `shops_header_card` holds the `Farm shop` title,
  `My orders` action, `Supplies` / `Shops` mode switch, search field, a
  `Filter & sort` row, and active filter chips.
- **Weather:** a slim glass `shops_weather_tip` strip (blur 14, no label)
  shows a short weather-based shopping hint and hides when weather is
  unavailable. `NearbyShopsStrip` lives on Home only.
- **Catalog and sheets:** product and shop cards use `FarmCard` (glass layer
  built in, no nested `FarmGlassSurface`), with simplified labels (`Stock`,
  `Sort by`, `Town`, `All towns`). Product detail, shop detail, and filter
  sheets are solid with drag handles and keys `shops_product_detail_sheet`,
  `shops_shop_detail_sheet`, and `shops_filters_sheet`.

## Market tab

- **Harvest banner:** `MarketBanner` is the single harvest call-to-action in
  the Market feed, rendered by `_MarketFeedView` as a `Stack` overlay outside
  the scrolling list so exactly one instance stays visible while scrolling.
- **Wide (≥720px):** sticky right-side glass panel, 296px wide, offset
  `right: 16` and `top: topInset + 16`. Feed list padding reserves
  `16 + 296 + 16 = 328px` on the right so cards never sit under the panel.
- **Phone (<720px):** compact floating glass pill (`maxWidth: 236`), offset
  `right: 16`, `bottom: bottomInset + 8` (plus any safe-area bottom when
  `bottomInset == 0`) so it sits above the bottom navigation dock. Feed list
  adds 84px bottom padding for the pill.
- Tapping either variant pushes `SellScreen`. `MarketScreen(onlyMine: true)`
  (Records → My posts) intentionally has no harvest banner.
- Banner copy: “Sell your harvest” / “သီးနှံရောင်းမည်”, with the 1 tin = 15
  viss hint on the wide panel.

## Crop scan progress and background sessions

- **Session:** `scanSessionControllerProvider` is an app-level, non-autoDispose
  `Notifier` (`scan_session_controller.dart`) so a crop scan started from
  Disease keeps running while the farmer navigates or backgrounds the app
  (while the process lives). Stages are
  `idle → analyzing → knowledge → suggestions → completed | failed` (healthy
  results skip knowledge/suggestions). The session copies the picked photo
  into `crop_scan_sessions/` and owns its cleanup, so previews and retries
  survive picker file eviction.
- **Progress UI:** `ScanProgressCard` (shared by Disease and Home) shows the
  current stage copy, a deterministic stage progress ring (0, 0.35, 0.65,
  0.85, 1, failed 0), and an elapsed `mm:ss` timer. The Disease card uses the
  `disease_scan_progress_*` keys and a leave-safe note; Home shows a compact
  active banner (`home_active_scan_banner`) with scoped `home_scan_progress_*`
  keys and a View button.
- **Completion notice:** `TaungThuMeitSweApp` listens for
  running → completed/failed and shows one `scan_completion_snackbar` with a
  View action (pushes `/disease`). Notices are deferred while the app is
  backgrounded and replayed on resume, and are skipped when the farmer is
  already on `/disease`. Route detection uses `router.state.matchedLocation`
  so imperative pushes are recognized.

## Knowledge text and RAG readability

- Burmese knowledge snippets and guidance are truncated on grapheme
  boundaries via `package:characters`; corrupted Myanmar chunks (spaces before
  dependent signs or duplicated vowel/asat runs) are filtered from offline
  search, guidance, sync fetch, cache parsing, and online search results.
- The client cache key is `knowledge_cache_v2`; `knowledge_cache_v1` is
  ignored and preserved. See `docs/KNOWLEDGE_REMEDIATION.md` for client
  safeguards, backend re-ingestion steps, and validation queries.

## Component rules

- Reuse `farm_ui_kit.dart` and theme tokens; screens do not invent one-off
  colors or radii.
- All tappables are at least 44dp high; primary buttons 48–54dp.
- Respect 360px width in English and Myanmar, including wide test fonts.
- Decorative icons are hidden from semantics; icon-only controls have labels.
- Preserve all existing `Key(...)` values, l10n strings, providers, routes and
  data contracts.
