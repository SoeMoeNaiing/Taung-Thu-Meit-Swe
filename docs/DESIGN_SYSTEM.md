# Taung Thu Mate Swe — design system baseline

Generated with the installed `ui-ux-pro-max` Flutter guidance and adapted to
the existing farm identity. The pale-green brand palette remains the source of
truth; the new layer adds dark mode, a strict 8-point rhythm, glass surfaces,
and navigation/back-button rules.

## Visual direction

- **Style:** Organic Biophilic + layered glass. Calm, professional, high
  contrast, no generic purple gradients.
- **Hierarchy:** full-bleed hero on Home → clear section headers → one primary
  action per card → supporting metadata in muted text.
- **Surfaces:** pale sage canvas, white cards, mint tinted sections, deep
  forest primary actions. Amber only for price/attention; sky blue only for
  weather/disease information.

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

Light tokens are unchanged. Dark mode adds:

- `bgPage`: deep forest ink (`#08130F`)
- `bgSurface`: raised pine (`#10201A`)
- `leafSurfaceAlt`: `#0D1A15`
- `leafMist50`: `#142A22`
- `brandTint`: `#173B2F`
- `brandPrimary`: bright mint (`#66D6A6`) for actions on dark surfaces
- `textMain`: `#EAF7EF`, `textMuted`: `#A9C4B6`
- `borderSubtle`: `#25443A`
- Ambient glows: translucent mint and amber radial lights behind glass.

Glass surfaces use `FarmGlassSurface` with a default 18px `BackdropFilter`
blur, a subtle `glassSurface` tint, a diagonal `glassHighlight` wash, a 1px
specular top edge, and dual soft shadows. In dark mode the ambient background
sits behind the glass so surfaces pick up a soft green/gold glow without
reducing text contrast. Use glass deliberately for floating chrome, hero
cards, the Shops header/weather strip, and Home quick-action tiles; keep dense
lists, product/shop cards, and bottom sheets solid for readability.

## Floating chrome and navigation

- **Top bar:** `home_top_bar` is a floating glass pill inside `SafeArea` with
  12px side margins and radius 20. It holds the brand title (`home_app_title`),
  a 44px language toggle (`locale_toggle_button`), and a 44px settings button
  (`settings_button`). Below 480px the farmer image is hidden and the language
  toggle narrows to 92px; the pending-sync pill only appears at 600px and wider.
  It auto-hides after 28px of downward scroll (once past 12px), returns on
  upward scroll, at the top, or on tab change, and stays pinned on the Records
  tab. Hidden state uses `AnimatedSlide` + `IgnorePointer` + `ExcludeSemantics`.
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
- **Catalog and sheets:** product and shop cards stay solid, with simplified
  labels (`Stock`, `Sort by`, `Town`, `All towns`). Product detail, shop
  detail, and filter sheets are solid with drag handles and keys
  `shops_product_detail_sheet`, `shops_shop_detail_sheet`, and
  `shops_filters_sheet`.

## Component rules

- Reuse `farm_ui_kit.dart` and theme tokens; screens do not invent one-off
  colors or radii.
- All tappables are at least 44dp high; primary buttons 48–54dp.
- Respect 360px width in English and Myanmar, including wide test fonts.
- Decorative icons are hidden from semantics; icon-only controls have labels.
- Preserve all existing `Key(...)` values, l10n strings, providers, routes and
  data contracts.
