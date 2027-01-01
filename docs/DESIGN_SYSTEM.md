# Taung Thu Mate Swe — design system baseline

Generated with the installed `ui-ux-pro-max` Flutter guidance and adapted to
the existing farm identity. The matte medium-green palette remains the source
of truth; the system keeps dark mode, a strict 8-point rhythm, modern glass
surfaces with a subtle low-alpha glow, a Home-only floating top bar, and
navigation/back-button rules.

## Visual direction

- **Style:** Organic Biophilic + modern glass. Matte, calm, professional,
  high contrast, with restrained brand-tinted glow layers and no loud neon or
  generic purple gradients.
- **Hierarchy:** full-bleed hero on Home → clear section headers → one primary
  action per card → supporting metadata in muted text.
- **Surfaces:** the bundled paddy-field photo (`assets/image.png`) fills the
  app canvas under a theme-aware readability scrim and two soft radial halos;
  frosted glass cards sit over it with a brighter diagonal sheen, strong
  highlight edge and brand-tinted glow. Tinted sections and medium-green
  primary actions keep white ink in light mode. Dark mode uses muted sage/green
  accents and smoky translucent glass with a quieter highlight so surfaces do
  not glare. Amber only for price/attention; sky blue only for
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

Semantic roles: `brandPrimary` is the matte medium-green fill for primary
actions and badges; `brandStrong` is the deep brand green (light mode) / muted
sage (dark mode) foreground for text, icons, focus and indicators; `onBrand`
is the ink drawn on `brandPrimary` fills (white in light mode, near-black
green in dark mode). `ColorScheme.primary` maps to `brandStrong` so `onPrimary`
stays readable. SnackBar action text uses `brandTint` in light mode and
`brandPrimary` in dark mode against the SnackBar background.

Light tokens:

- `bgPage`: `#F3F6F2`, `bgSurface`: `#FFFFFF`, `leafSurfaceAlt`: `#F8FAF7`
- `matteCardSurface`: `#FBFCFA` (clean solid surface for product and order cards)
- `leafMist50`: `#EAF1EB`, `leafMint200`: `#C9DECF`, `brandTint`: `#DCEBE0`
- `brandPrimary`: medium green `#2F7D5B`, `brandStrong`: `#1E5B42`
- `onBrand`: `#FFFFFF`, `leafMid`: `#2F7D5B`
- `textMain`: `#18261D`, `textMuted`: `#56665B`, `borderSubtle`: `#D3DFD5`,
  `shadowSoft`: `#140E261B`
- Accents: harvest `#9A5A08` on `#FBEFD9`; info `#176F96` on `#E1F1F7`
- Notification badge: `notificationRed` `#B3261E` with white numerals/copy
  (4.5:1+ contrast)
- Heroes are matte medium green: `heroStart` `#2F7D5B`, `heroEnd` `#33805D`,
  `onHero` `#FFFFFF`
- Glass: `glassSurface` `#B8FFFFFF` (72% opaque), `glassBorder` `#FFD6E6DA`,
  `glassHighlight` `#66FFFFFF`, `glassGlow` `#332F7D5B`
- Background scrim: `backgroundScrim` `#A6F3F6F2`
- Ambient halos: `ambientGlowPrimary` `#262F7D5B`,
  `ambientGlowSecondary` `#1A176F96`

Dark tokens:

- `bgPage`: calm forest ink (`#111713`), `bgSurface`: raised pine (`#171F1A`)
- `matteCardSurface`: `#1A241E` (clean solid surface for product and order cards)
- `leafSurfaceAlt`: `#141B16`, `leafMist50`: `#1C2720`,
  `leafMint200`: `#2A3A30`, `brandTint`: `#22362A`
- `brandPrimary`: muted sage `#5F9C7D`, `brandStrong`: `#73A188`,
  `onBrand`: `#08150E`, `leafMid`: `#4F7E64`
- `textMain`: `#DCE5DE`, `textMuted`: `#A2B0A6`, `borderSubtle`: `#2F3D34`,
  `shadowSoft`: `#80000000`
- Accents: harvest `#C6924D` on `#33291A`; info `#7CAEBF` on `#1B2C33`
- Notification badge: `notificationRed` `#CC3333` with white numerals/copy
  (4.5:1+ contrast)
- Heroes stay deep and muted: `heroStart` `#274B39`, `heroEnd` `#1F3B2E`,
  `onHero` `#E7EFE9`
- Glass: `glassSurface` `#B81A221D` (72% opaque smoke), `glassBorder`
  `#FF41574A`, `glassHighlight` `#33FFFFFF`, `glassGlow` `#405F9C7D`
- Background scrim: `backgroundScrim` `#B3111713`
- Ambient halos: `ambientGlowPrimary` `#335F9C7D`,
  `ambientGlowSecondary` `#267CAEBF`

`FarmAmbientBackground` stays as the screen wrapper API and paints a
`ColoredBox(bgPage)` base, the full-bleed paddy photo
(`assets/image.png`, `BoxFit.cover`) under `farm_ambient_scrim`, and two
low-alpha radial halo layers (`farm_ambient_glow_primary` top-left,
`farm_ambient_glow_secondary` bottom-right) with no `BackdropFilter`. Glass
surfaces use `FarmGlassSurface` with a default 18px `BackdropFilter` blur, a
brighter diagonal `glassHighlight` wash, a 1px border, a brighter top
highlight line (dimmer in dark mode), and a soft shadow plus a low-alpha
`glassGlow` halo. `FarmCard` renders its own glass layer internally
(`ClipRRect` + `BackdropFilter` blur 14 + transparent `Card` + gradient `Ink` +
soft shadow + `glassGlow`), so every card is glassmorphic without nesting a
`FarmGlassSurface` inside it. Dense scrolling lists opt into the matte variant
with `blur: 0`: a flat, solid `BoxDecoration` that uses the supplied `color`
directly (no 64% alpha wash), with no gradient sheen, glow, shadow, or
`BackdropFilter`. Product and order cards pass the semantic
`matteCardSurface` token (light `#FBFCFA`, dark `#1A241E`) so dense lists stay
calm and cheap to scroll. The full-bleed hero also carries a very faint radial
highlight behind its content. Bottom sheets stay solid (`bgSurface`) for
readability; all tappable cards keep the same 44dp+ targets and readable
semantic text tokens.

## Floating chrome and navigation

- **Top bar:** `home_top_bar` appears only on Home (and on the onboarding
  location gate while it is locked); Shops, Market, and Records have no top
  bar. It is a floating glass pill (blur 14) inside `SafeArea` with 12px side
  margins and radius 22. It holds the farmer logo (`home_brand_logo` in
  `home_brand_medallion`, 38px, from `assets/farmer.png`), the brand title
  (`home_app_title`), a 44px language toggle (`locale_toggle_button`), and a
  44px settings button (`settings_button`). The logo stays visible at all
  widths, including 360px; below 480px the title uses a compact 14.5px size
  and the toggle narrows to 88px (100px on wider layouts); the pending-sync
  pill only appears at 600px and wider. It auto-hides after 28px of downward
  scroll (once past 12px), returns on upward scroll, at the top, or when
  returning to Home. Hidden state uses `AnimatedSlide` + `IgnorePointer` +
  `ExcludeSemantics`.
- **Home hero:** `home_disease_hero` is a compact, paddy-backed glass hero
  full-bleed from the very top edge (y = 0, behind the status bar and the
  floating top bar), with a rounded bottom edge and content cleared via
  `FarmFullBleedHero.topPadding = topBarInset + 16`. It blurs the paddy canvas
  underneath (`BackdropFilter` blur 10) and layers a darker translucent
  brand wash (~92%/90% light, ~94%/90% dark) plus a faint radial highlight so
  the photo shows through while white ink and the 50dp scan action stay
  readable. The hero has a compact 44px icon tile, 21px title, tighter
  padding, and a low-opacity `assets/farmer.png` watermark (12% light / 10%
  dark). Hiding the top bar reveals the hero/canvas, never a blank strip.
  Status icons switch to light while the hero sits behind the status bar and
  back to dark once it scrolls past; dark mode always uses light status
  icons.
- **Home layout order:** floating top bar → compact paddy-backed scan hero →
  always-visible Announcements shortcut (`home_announcements_card`) → Today
  glass card (`home_today_card`) → quick actions row → voice card. The
  Announcements shortcut is a glass surface (blur 16) with a harvest icon
  badge and chevron that opens the shared News & announcements hub directly
  on the Announcements tab (`news_feed_screen`). It is always visible even
  with zero notices; a red pill (`home_announcements_badge`,
  `notificationRed` with white numerals) appears only when active, unread
  notices match the farm location, shows the count (capped at `99+` above
  99), and has localized semantics. Opening the Announcements tab marks the
  active notices shown there as read per user in `SharedPreferences`, so the
  badge clears immediately and stays clear across restarts. Quick actions now
  live in their own row outside the Today card while sharing the same outer
  16px page gutter.
- **Pushed screens:** routes that need back/title navigation keep a flat
  `AppBar` styled with `backgroundColor: bgPage`, zero elevation and no bottom
  border, and a theme-matched `systemOverlayStyle`. Tab content has no
  `AppBar`. The in-app map (`MarketMapScreen`) keeps its flat AppBar and
  solid location sheet; when opened from Shops it uses shop-specific title,
  caption, offline copy, and recenter tooltip while preserving the market
  listing map's strings and keys.
- **Bottom navigation:** `farm_bottom_nav` is a glass dock (blur 16, radius
  24, inner height 68, 44px targets) wrapping a transparent `NavigationBar`
  whose Material indicator and overlay stay transparent in both the widget
  (`overlayColor: transparent`) and `navigationBarTheme`; `extendBody` is
  true. Behind it, `farm_bottom_nav_indicator` is a sliding frosted-glass
  capsule (`FarmGlassSurface`, blur 8, radius 20 — a rounded rectangle, not a
  stadium — no drop shadow, brand-tinted with subtle glow) that fills the full
  destination slot width and the full 68dp slot height under the active tab.
  A transparent full-slot `InkWell` layer above the `NavigationBar`
  (`farm_bottom_nav_slot_0..3`) provides the full-slot press/hover/focus tint
  and tap target at each slot's edges, while the underlying `NavigationBar`
  keeps its tab semantics, labels, and Records pending badge. Tapping a
  destination or quick action animates the page and capsule in 280ms
  (`easeOutCubic`). The desktop `NavigationRail` is unchanged.
- **Finger-following dock slider:** pressing and dragging horizontally on the
  dock moves the capsule 1:1 with the finger from the current pager position
  (clamped to the four slots) instead of switching only after a threshold.
  While dragging, the capsule lifts slightly (`AnimatedScale` 1.045, 140ms) and
  warms its tint, the `PageView` scrubs continuously to the matching fractional
  page, and the selected destination tracks the nearest slot with a selection
  haptic on each boundary crossing. Releasing snaps to the nearest tab (a short
  fast flick advances one adjacent tab) with the same 280ms animation; a
  cancelled drag returns to its starting tab. Each drag gesture records at most
  one tab-history entry for its starting tab, even when it crosses several
  slots. A small amber badge appears on Records when notes are pending.
- **Tab pager:** `home_tab_pager` hosts Home, Shops, Market, and Records in a
  horizontal `PageView`; tapping, flinging, or dragging the dock changes tabs
  with the same tab history and back behavior. Pages use
  `AutomaticKeepAliveClientMixin` so visited scroll/filter state survives, with
  per-page `TickerMode` muted while offscreen so background spinners do not
  animate. Inner horizontal scrollables (nearby-shops strip, Records
  `TabBarView`, Shops filter chips) keep their own horizontal gestures. The
  Home top-bar scroll listener is scoped to the Home page inside the pager so
  its `depth == 0` vertical check keeps working. Onboarding location lock
  replaces the pager entirely, so no swipe or dock is available until location
  setup finishes.
- **Desktop rail:** at 760px and wider, `farm_rail_nav` (blur 14) wraps a
  transparent `NavigationRail` in the same glass panel below the per-tab top
  inset. Do not set `elevation: 0` on `NavigationRail`; leave elevation null.
- **Insets:** Home receives `topBarInset = statusBarTop + 68` as hero internal
  padding; Shops receives `topInset = statusBarTop + 8` so its floating capsule
  sits closer to the status bar, while Market and Records receive
  `topInset = statusBarTop + 12` (no top-bar reservation). All mobile tabs
  receive `bottomInset = 96` (24 on rail) so content clears the bottom chrome.
- **Home alignment:** top-bar controls share one vertical centerline; the
  Today card header and body use matching 16px inner side gutters; the three
  quick-action cards sit in their own `IntrinsicHeight` row outside the Today
  card, aligned to its outer 16px page gutter, with stretched equal heights,
  full-width centered content, and top-aligned icon slots so every card
  aligns top and bottom and all icons share one baseline in EN and MY.
  Quick-action labels clear inherited tracking so the bundled EN and MY labels
  stay on one line at 360dp and keep balanced vertical padding; wrapping still
  works at larger text scales via `maxLines: 2`.
- **Labels:** Home / Shops / Market / Records in English; ပင်မ / ဆိုင်များ /
  ဈေးကွက် / မှတ်တမ်း in Myanmar.

## Navigation rules

- Every pushed route has a visible back control; Android back pops the current
  route.
- On the tab shell, back returns through the user's tab history before leaving
  the app; tab swipes and dock drags add the same history entries as taps, and
  exiting from Home requires a second back within two seconds.
- Back never silently discards a multi-step flow or jumps directly to Home
  when a previous screen exists.
- Bottom navigation uses at least 44dp targets, safe-area padding, and the
  glass dock; the desktop rail mirrors the same four destinations.

## Shops tab

- **Pocket glass command bar:** `shops_app_bar` is the single pinned
  `SliverPersistentHeader` inside the Shops `CustomScrollView`, rendered as a
  compact `FarmGlassSurface` (one 44dp row, ~58dp total height, 12dp side
  insets, radius 24, blur 14, subtle glow) floating over the scrolling
  catalog. The row holds a compact text-only `Supplies` / `Shops` segmented
  toggle (`shops_mode_products` / `shops_mode_shops`), a search action
  (`shops_search_button`), the filter action (`shops_filters_button`, with a
  count badge `shops_filter_badge` when filters are active), and `My orders`
  (`open_orders_button`), all at least 44dp. Search swaps the toggle for an
  inline `shops_search_field` in the same row while keeping the filter action
  and a `shops_search_close_button`; closing clears the query and restores the
  toggle. Active filters add one compact row with a horizontally scrolling
  chip strip (`shops_active_filters_strip`) and pinned `Clear`
  (`clear_filters_button`), growing the bar to ~106dp only while active.
  Refreshing draws a 2dp progress line at the bar bottom without changing its
  height. The `Farm shop` title and item/shop count move to the scrolling
  catalog header (`shops_catalog_header`), so the title scrolls away while the
  command bar stays pinned. The header paints no background: the ambient
  canvas reaches the top edge behind the status bar, content scrolls beneath
  the floating capsule, and `RefreshIndicator.edgeOffset` places the refresh
  spinner below the bar. There is no separate collapsible header card.
- **No Shops weather tip:** the Shops tab has no weather banner or shopping
  tip. Weather advice remains on Home only. `NearbyShopsStrip` also lives on
  Home only.
- **Catalog and sheets:** product and shop cards use matte
  `FarmCard(blur: 0, glow: false)` (no nested `FarmGlassSurface`, no per-card
  blur or ambient glow) for smoother scrolling, with simplified labels
  (`Stock`, `Sort by`, `Town`, `All towns`). Catalog images pass physical-pixel
  decode bounds (`cacheWidth`/`cacheHeight` sized from the slot and device pixel
  ratio) so thumbnails do not decode full-resolution bitmaps. The Shops scroll
  view uses `ScrollCacheExtent.pixels(600)`, and lazily-built catalog cards disable automatic
  keep-alives. Ambient halo layers are wrapped in `RepaintBoundary` so
  scrolling content does not repaint them. Catalog indexes and filtered lists
  are cached per catalog identity and filter key so unrelated rebuilds do not
  recompute filters. Product detail, shop detail, and filter sheets are solid
  with drag handles and keys `shops_product_detail_sheet`,
  `shops_shop_detail_sheet`, and `shops_filters_sheet`.
- **Product cards:** product list and grid cards use the clean solid
  `matteCardSurface` token (`#FBFCFA` light / `#1A241E` dark) with a hairline
  `borderSubtle` border (`FarmCard` with `blur: 0, glow: false`): no glow,
  blur, gradient sheen, or shadow. Glass accents stay on headers/summary
  surfaces only. Both cards keep existing keys (`product_card_<id>`,
  `buy_product_<id>`) and fit 360px in English and Myanmar without overflow.
  - **Phone list:** compact single-row cards, typically ~92–100dp tall with a
    ~138dp ceiling for long Myanmar names; 68dp rounded thumbnail (with hairline
    border and soft image well), 10dp padding, radius 16. Typography: product
    name 15.5 w700 `textMain`, price 18 w700 `accentHarvest`, shop 12.5 w500,
    stock in a small rounded `leafMist50` pill at 11.5 w600, out-of-stock
    overlay label 12 w700.
  - **Wide grid:** `SliverGrid` with `mainAxisExtent: 244`, a 104dp image well,
    and 2 / 3 / 4 columns at 720 / 860 / 1100px. Typography: name 14.5 w700
    `textMain`, price 17 w700 `accentHarvest`, shop 12 w500, stock 11 w600,
    out-of-stock label 12 w700. Price and stock are anchored bottom-left with
    the buy button bottom-right.
  - **Buy action:** one 48×48 rounded-rectangle icon-only bag button per card
    (`FarmIconActionButton` pattern, 14dp radius) with a tooltip and semantics
    label (`Buy now` / `ယခုဝယ်မည်` when available; out-of-stock status label
    when disabled). The button disables when the item is unavailable or out of
    stock; the out-of-stock label overlays the image area.
- **Map route:** shops with valid coordinates expose `shop_map_<id>` on the
  card and `shop_map_detail_<id>` in the solid shop detail sheet; shops without
  coordinates hide both. The route opens `MarketMapScreen` with the shop point
  plus the saved farm origin, drawing the origin marker
  (`market_map_origin_marker`), route polyline (`market_map_route_polyline`),
  and approximate distance (`market_map_distance`, “Approx. … from your
  farm”). The market listing map keeps its no-origin copy and behavior
  unchanged.

## Market tab

- **Harvest banner:** `MarketBanner` (`market_harvest_pill`) is the single
  harvest call-to-action in the Market feed, rendered by `_MarketFeedView` as
  a `Stack` overlay outside the scrolling list so exactly one instance stays
  visible while scrolling. It is always a tiny stadium pill (34dp visual
  height, radius 17, `maxWidth: 168`, 20px icon badge, 12px single-line label,
  14px trailing arrow) wrapped in a transparent 44dp touch target on both
  phone and wide layouts — never a tall panel.
- **Wide (≥720px):** the same pill is pinned top-right, offset `right: 16`
  and `top: topInset + 16`. Feed list padding reserves
  `16 + 168 + 16 = 200px` on the right so cards never sit under the pill.
- **Phone (<720px):** the same pill floats bottom-right, offset `right: 16`,
  `bottom: bottomInset + 8` (plus any safe-area bottom when
  `bottomInset == 0`) so it sits above the bottom navigation dock. Feed list
  adds 84px bottom padding for the pill.
- Tapping the pill pushes `SellScreen`. `MarketScreen(onlyMine: true)`
  (Records → My posts) intentionally has no harvest banner.
- Banner copy: “Sell your harvest” / “သီးနှံရောင်းမည်” (or “Farmers’ market” /
  “တောင်သူဈေးကွက်” for the browse variant).

## Orders

- **Summary header and sticky tabs:** Orders starts with a compact
  `FarmGlassSurface` summary header (the only glass surface on the screen),
  showing the loaded order count and the total excluding cancelled orders. The
  pinned filter tabs sit directly below it (`All` / `Pending` / `Completed` /
  `Cancelled`, localized EN/MY, keys `orders_filter_all`, `orders_filter_pending`,
  `orders_filter_completed`, `orders_filter_cancelled`; 44dp minimum target
  height, selected tab uses `brandStrong`/`onBrand`, wrapped rows prevent
  overflow at 360px). Filtering is client-side over loaded pages: Pending matches
  cancellable pending/empty statuses, Completed matches `confirmed` /
  `completed` / `delivered` / `fulfilled`, Cancelled matches `cancelled` /
  `canceled` / `rejected`, and other/unknown statuses appear only under All.
  Switching tabs scrolls the list to the top and automatically loads more pages
  while the filtered view is short; pull-to-refresh, `orders_list`, and
  `orders_load_more_retry` pagination are preserved. An empty filtered view
  shows `orders_filter_empty` with localized copy.
- **Cards:** each order row (`order_card_<id>`) is a compact, flat matte card
  using `matteCardSurface` with a hairline `borderSubtle` border (`FarmCard`
  with `blur: 0, glow: false`) and no glow, blur, gradient sheen, or shadow.
  Layout: 10dp padding, 16dp radius, 52dp rounded thumbnail, max two-line
  product name 15 w700 `textMain` with right-aligned total 16.5 w700
  `accentHarvest`, shop row 12.5 w500, compact status/sync pills 11 w600
  (padding 7×2.5), and wrapping icon metadata items (quantity, date, phone) at
  12.
- **Header totals:** the summary count covers loaded orders while the summary
  total excludes cancelled orders (`cancelled` / `canceled` / `rejected`,
  case- and whitespace-insensitive); cancelled cards still show their own order
  total and Cancelled status pill. Cancelling a pending order updates the card
  in place and moves it between the Pending and Cancelled tabs.
- **Readable order IDs:** the stored `order_id` format and generation stay
  unchanged. Orders and the buy-success sheet use the shared
  `FarmOrderIdBlock`: a compact `leafSurfaceAlt` block with hairline border
  (radius 12, padding 9/4/2/4), label 10 w600 `textMuted`, and the full value
  at 12.5 w600 `textMain` with tabular figures, wrapping onto multiple lines
  instead of ellipsizing, plus a 44×44 transparent copy button
  (`copy_order_id_<rowId>`; `copy_order_id_success` in the sheet) that copies
  the full ID and confirms with an “Order ID copied” snackbar.
- **Cancellation eligibility:** only pending online orders (empty or `pending`
  status) and queued offline orders can be cancelled; `confirmed`, `completed`,
  `delivered`, `fulfilled`, and `cancelled`/`canceled`/`rejected` orders are
  not cancellable.
- **Cancel UI:** eligible cards show a right-aligned, compact 44dp stadium
  outlined-danger pill (`cancel_order_<rowId>`, 12.5 w600 label, 15dp close
  icon, subtle danger tint). Tapping it opens the compact
  `cancel_order_dialog` (“Cancel this order?”) with 44dp `Keep order`
  (`keep_order_button`) and `Cancel order` (`confirm_cancel_order_button`)
  actions (radius 12). While the request is in flight both actions disable and
  the confirm action shows a spinner; failures keep the dialog open with an
  inline localized message (`cancel_order_error`: offline, not cancellable, not
  owner, not found, or generic) and leave the order pending. On success the
  card updates to the Cancelled status pill, hides the cancel button, drops out
  of the header total, refreshes catalog stock, and shows an “Order cancelled”
  snackbar.
- **Cancellation data contract:** queued offline orders are removed from the
  local sync queue and cached as cancelled (`queued: false`) with no network
  call, and notify local change listeners so they are no longer pending sync.
  Online pending orders cancel in one Appwrite transaction: load the order row,
  verify owner (`not_owner`) and pending status (`not_cancellable`), load the
  product row and add back `quantity` to stock when present, update the order
  status to `cancelled`, and write a best-effort `+quantity` inventory ledger
  reversal with deterministic id
  `deterministicRowId('inventory_tx', '<rowId>|cancel')`, reason
  `Order cancellation`, actor `userId`, and order id `<rowId>`. Ledger 401/403
  permission errors are ignored so the stock/status commit still succeeds; any
  other ledger failure rolls the whole transaction back. Network/transaction
  failures map to `offline` and roll back; a 404 maps to `not_found`; offline
  cancellation of a server-only order fails cleanly as `offline`. After commit
  the local order cache is updated and local changes are notified.

## News & announcements hub

- **Shared screen:** `NewsFeedScreen` (`news_feed_screen`, opened through
  `openNewsFeed(context, tab: ...)`) hosts two tabs in one glass tab bar
  (`news_feed_tab_bar`, `FarmGlassSurface` blur 12, 44dp tabs
  `news_feed_tab_latest` / `news_feed_tab_announcements`):
  - **Latest News** (`news_feed_latest_list`): active news updates from
    `agrilink.news_updates` merged with active official announcements from
    `agrilink.announcements`, newest-first by publish date. Entries must be
    published within the last 7 days; missing, future, expired, and older
    entries are excluded, and the list is capped at 10. On identical
    timestamps announcements sort before news, then by id.
  - **Announcements** (`news_feed_announcements_list`): active official
    notices only, sourced from the public announcements flow, shown until
    their `expiresAt`. Viewing this tab marks the active notices read for the
    Home badge.
  - The dedicated News tab was removed because the live `news_updates` table
    has no real rows. The public data source remains in place for real updates
    added later, so they can still appear in Latest News when recent.
- **Cards and states:** list cards are matte `FarmCard(blur: 0, glow: false)`
  with `announcement_card_<id>` / `news_card_<id>` keys, scroll cache 600 and
  `addAutomaticKeepAlives: false`. Each tab owns its loading, empty, and
  error/retry state and supports pull-to-refresh (`RefreshIndicator` over an
  always-scrollable list). Data comes from cached providers, so the tab
  still renders the last successful payload offline.
- **Compatibility:** `AnnouncementsScreen` remains the `/announcements` route
  entry point with `Key('announcements_screen')` and opens the shared hub on
  the Announcements tab. The Home shortcut and Records actions open the hub
  directly on their target tab.

## Records tab

- **Timeline preserved:** Records keeps its scan/note history, filters,
  search, add-note action, and summary surface. A compact matte
  `records_news_teaser` (`FarmCard(blur: 0, glow: false)`) sits above the
  search row without replacing the timeline. It exposes two 48dp actions
  (`records_latest_news_button`, `records_announcements_button`) that push
  the shared hub on the matching tab. The loading row wraps its label in
  `Expanded`, and the teaser uses `FittedBox` labels, so both fit 360px in
  English and Myanmar.
- **Full scan detail:** tapping a scan opens its detail page with the
  detection card. Diseased scans saved with `recordDetails` also show the
  stored `KnowledgeEvidenceCard` (citations, offline badge, medication
  guidance) and a read-only `SuggestionsSection` with the saved product/shop
  snapshots and no Buy action. Legacy local scans and cloud-only rows without
  details fall back to detection-only. The offline badge wraps below the
  section title so the detail page fits 360px in English and Myanmar.

## Dense list scrolling

- **Matte cards:** repeated cards in dense feeds use
  `FarmCard(blur: 0, glow: false)` instead of per-card glass blur: Shops
  catalog, Market feed and My listings, Orders, the News & announcements hub,
  and Records scan/note cards. Single summary headers, empty/error states,
  detail pages, sheets and Home's one-off surfaces keep the glass treatment.
- **Cache window and keep-alives:** dense lists (Shops, Market, Orders,
  News & announcements hub tabs, Records) use `ScrollCacheExtent.pixels(600)`
  and disable automatic keep-alives (`addAutomaticKeepAlives: false`) so
  offscreen rows are disposed while a small prefetch window stays ready.
- **Slot-sized images:** thumbnail and card media decode at the physical pixel
  size of its slot (`logical size × devicePixelRatio`, or the measured width
  for full-width photos) via `cacheWidth`/`cacheHeight` on
  `AppwriteFileImage` and `Image.file`. This covers catalog and detail-sheet
  images, Market listing photos, Order thumbnails, scan history thumbnails,
  product-buy sheets, and suggested-product cards.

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
- **Full result persistence:** healthy scans save to local history
  immediately. Diseased scans save after knowledge/guidance and product
  suggestions settle so the local scan file carries the full
  `recordDetails` snapshot (knowledge hits, guidance, suggested product/shop
  snapshots) plus the raw AI response. Knowledge or product lookup failures
  still complete and save what was retrieved; failed suggestions are stored
  as `null` while a successful empty lookup is `[]`. Synced cloud rows store
  the same JSON snapshot in the nullable `disease_detections.recordDetails`
  column, and cloud history parses it back while legacy rows without the
  column value fall back to detection-only. Retrying suggestions rewrites the
  saved snapshot, marks the scan pending with its remote id retained, and
  requests a scan resync so the cloud row updates in place (409 retry path).
  Older local and cloud scans without `recordDetails` remain readable with
  the detection-only fallback.

## Offline AI downloads

- **Entry points:** Settings → Offline AI card (`settings_offline_ai_card`) is
  the full management surface with status, progress, error, and
  Download/Pause/Continue/Retry actions (`settings_offline_ai_*`). The Home
  voice card embeds one compact static `OfflineDownloadSection`
  (`offline_download_section`) above the talker button; it never floats over
  other tabs. The crop scan and mic tap still open the solid
  `offline_download_prompt` bottom sheet with Download, Continue, or Retry
  when models are missing.
- **Static Home section:** when status has loaded and models are not ready the
  section shows an inline entry with the one-time size and a
  `offline_download_download_button`. While downloading, paused, failed, or
  resumable it shows `offline_download_status`,
  `offline_download_progress`, and the matching
  `offline_download_pause_button` / `offline_download_retry_button` /
  `offline_download_continue_button`. Once every model is ready it returns
  `SizedBox.shrink` so completed downloads leave no visible or keyed trace on
  Home. It is not present on Shops, Market, or Records.
- **Resume and retry:** `.part` files keep partial bytes across pauses and
  failures; downloads resume with HTTP `Range` from the saved offset.
  Transient failures (network errors, short bodies, 408/429/5xx) retry
  automatically with backoff, pause interrupts the retry wait, and 404 or
  checksum mismatches fail immediately with Retry surfaced. Download errors are
  tracked separately from voice errors and clear once all models are ready.
- **Scan gate feedback:** starting a crop scan checks offline readiness via
  `checkOfflineModelsReadyOrPrompt` (`OfflineModelReadiness`: ready,
  downloading, notReady). Missing models open the download prompt; if the
  farmer cancels, or if a download is already running, Disease shows an inline
  `disease_model_gate_error` card plus a `disease_model_gate_retry` button
  instead of silently doing nothing. While downloading, the error includes
  live progress percent from the shared controller. The error clears
  automatically when models become ready, when a new photo is picked, or when
  a scan starts.
- **Labels:** all status/error copy is bilingual English/Myanmar and must fit
  360px. Missing-model crop scan copy points to the download prompt and
  Settings → Offline AI.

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
  colors, radii, or glow values, and dark mode keeps sheen/glow quiet.
- All tappables are at least 44dp high; primary buttons 48–54dp.
- Respect 360px width in English and Myanmar, including wide test fonts.
- Decorative icons are hidden from semantics; icon-only controls have labels.
- Preserve all existing `Key(...)` values, l10n strings, providers, routes and
  data contracts.
