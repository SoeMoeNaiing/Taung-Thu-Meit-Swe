# Backend audit — 2026-12-27

Read-only audit of the live Appwrite project (`agrilink` database) using the
local admin config. No secrets are recorded here.

## Live tables

33 tables are provisioned. The following are relevant to farmer-facing
features:

| Area | Tables | Live rows | Notes |
| --- | --- | ---: | --- |
| Catalogue | `shops`, `products`, `categories` | 8 / 120 / 37 | Public read on shops/products. |
| Buying | `shop_orders` | 36 | Used by the Flutter client today. |
| Trusted orders | `orders`, `order_items`, `inventory_transactions` | 0 / 0 / 142 | Managed by `agrilink-api` and the shop portal. |
| Knowledge | `knowledge_documents`, `knowledge_chunks`, `knowledge_versions`, `knowledge_sync_state` | 8 / 46 / 16 / 1 | Admin-only direct access; published docs are exposed through public Function routes. Current published version is 22 after the remediation pass (8 docs at document version 2, 46 chunks, 8 original + 8 remediation version rows). `disease_knowledge` is referenced in an older snapshot but is **not present live**. |
| Market | `produce_listings` | 1 | Cursor-paginated client feed. |
| Farmer data | `farmer_profiles`, `farmer_observations` | 1 / 6 | Local-first sync. |
| Department | `announcements`, `crop_reports`, `service_requests`, `agro_shops`, `shop_medications` | 1 / 0 / 0 / 0 / 0 | Mostly empty; announcements has 1 expired test row. |
| News | `news_updates` | 0 | Public read, admin-role writes; client reads directly with offline cache. |
| Controls | `rate_limits` | 378 | Server-side fixed windows used by `agrilink-api`. |

## Existing `agrilink-api` Function

The live Node 22 Function (`agrilink-api`, entrypoint `src/main.mjs`) already
implements:

- Fixed-window rate limiting through the `rate_limits` table, including
  `orders:global`, `reports:global`, `track:...`, login and recovery limits.
- A trusted `POST /public/orders` flow that validates shop/product state,
  decrements stock, writes `orders`, `order_items`, `inventory_transactions`
  and a shop notification inside an Appwrite transaction.
- `PATCH /orders/:id` status transitions with stock restoration and ledger
  entries on rejection/cancellation.
- Public knowledge sync routes:
  - `GET /public/knowledge/manifest`
  - `GET /public/knowledge/changes`
  - `GET /public/knowledge/documents/:id` (published documents + chunks)
- Embeddings for knowledge chunks using `intfloat/multilingual-e5-small`
  (384 dimensions). Published document chunks are available through the
  public document endpoint.
- Public announcements, shops, products, locations, tracking and reports.

There is now a public knowledge search/RAG route (`GET /public/knowledge/search`)
deployed in the live Function (see Phase 4 below). Announcements are surfaced in
the Flutter app through the anonymous-executable Function client with an offline
SharedPreferences cache.

### Live deployment verification (2026-12-27)

The live deployment (`6b209c435da3f3c05364`, Dec 15) differs from the older
local source snapshot from Dec 14. Anonymous execution works without an API key:
`POST {endpoint}/functions/agrilink-api/executions` with `X-Appwrite-Project`
and a JSON body `{body, async: false, path, method, headers}` (the Appwrite SDK
`functions.createExecution` equivalent). Verified against the live Function:

| Route | Result |
| --- | --- |
| `GET /health` | `200`; backend `database-embedding-array`, `intfloat/multilingual-e5-small`, 384 dimensions. |
| `GET /public/announcements` | `200 {"rows":[]}` — the single expired test row is filtered server-side. |
| `GET /public/shops` | `200 {"total":6,"rows":[...]}` — 6 verified shops of 8 live rows. |
| `GET /public/knowledge/changes?after=0` | `200`; change rows carry a **string** `version` (e.g. `"7"`), not `syncVersion`. |
| `GET /public/knowledge/documents/:id` | `200` returns the published document and its chunks even when chunk rows carry `status: "review"`. |
| `GET /public/knowledge/manifest` | `404` — live deployment queries the missing `disease_knowledge` table. |
| `GET /public/diseases` | Also references the missing `disease_knowledge` table. |
| `GET /public/farmer/*` | Exists (`profiles`, `restore`, `profile`, observations, orders, shops, medications). |

Before Phase 4 knowledge sync/RAG, the deployed Function's manifest route
needed a fix (or redeploy of updated source) so it stops reading
`disease_knowledge`. The client `KnowledgeManifest`/`KnowledgeChange` parsers
already accept string or numeric versions and `syncVersion`/`$sequence`
fallbacks. This was fixed in the Phase 4 deployment.

## Phase 3 — buying/selling hardening (implemented)

- **Buying rate limits:** `ShopOrderRateGuard` enforces 5 orders/minute and
  30 orders/hour per farmer in `SharedPreferences` (`shop_orders_rate_v1`),
  with an injectable clock and fail-open storage. `placeOrderReceipt` reserves
  quota before any network/offline queue work. Appwrite `429` responses surface
  as `OrderException('rate_limited')` instead of being queued, and the offline
  queue is capped at 10 orders (`queue_full`).
- **Atomic order + ledger:** `_commitOrder` writes the `inventory_transactions`
  reservation (`quantity: -qty`, `reason: 'Order reservation'`, `orderId` = the
  deterministic `shop_orders` row id, `actorId` = user id truncated to 36) in
  the same Appwrite transaction as the stock decrement and `shop_orders` insert.
  Because the live ledger table is admin-only (`rowSecurity` with
  superadmin/departmentadmin labels), anonymous `401/403` ledger failures fall
  back gracefully so the order still commits; other ledger errors roll the
  transaction back.
- **Order history pagination:** `listForUserPage` fetches `limit + 1` rows with
  `owner_user_id` + `order_desc(created_at)` + optional `cursorAfter`, anchors
  `nextCursor` to the last server row id, merges cached pages, keeps queued
  rows on the first page only, and falls back to merged cached/queued offline
  pagination. `OrdersScreen` uses page size 20 with scroll-triggered infinite
  loading, deduplication, pull-to-refresh and a retry footer.
- **Selling rate limits:** `MarketListingRateGuard` enforces 5 listing
  changes/minute and 20/hour per seller (`market_listings_rate_v1`), caps the
  offline pending queue at 10 changes, and maps Appwrite `429` responses to
  `MarketListingException('rate_limited')` instead of queueing them.
- **Indexes:** `tool/setup_backend_indexes.sh` idempotently provisions and
  verifies query indexes. It was run against the live `agrilink` database on
  2026-12-27 and created the missing composite indexes
  `shop_orders.by_owner_shop_created` (`owner_user_id`, `shop_id`,
  `created_at`), `products.by_shop_status` (`shopId`, `status`) and
  `shops.by_status_township` (`status`, `township`); all 19 checked indexes are
  available.

## Phase 4 — grounded medication RAG (implemented)

### Backend (live deployment `6b31138bec4565475b64`)

- `GET /public/knowledge/manifest` no longer queries the missing
  `disease_knowledge` table; at Phase 4 deployment it reported `version: "14"`
  from `knowledge_sync_state.published` (8 published documents, 46 chunks).
  After the 2026-12-28 Burmese text remediation it reports `version: "22"`.
- `GET /public/diseases` now derives entries from published knowledge documents.
- `GET /public/knowledge/search?q=&crop=&category=&limit=` runs server-side
  lexical retrieval over published `knowledge_documents`/`knowledge_chunks`
  (no server embedding runtime required). It NFKC-normalizes text while
  preserving Myanmar marks, scores character n-gram containment, maps English
  disease labels to Burmese terms and crop aliases, boosts title/exact-phrase
  matches, applies a relative cutoff and an absolute threshold of `0.4`, and
  returns the best chunk per published document with citation fields and a
  snippet. Appwrite Function `req.query` values arrive percent-encoded, so the
  route `decodeURIComponent`s `q`, `crop` and `category`.
- Live checks passed for Burmese queries, English detector labels, crop-only
  browse, rare terms and unknown noise queries.
- **Client:** `KnowledgeRepository` caches published documents/chunks under
  `knowledge_cache_v2` (after the corrupt-text remediation; see
  `KNOWLEDGE_REMEDIATION.md`) using manifest → changes → documents sync,
  searches the public route online-first (upserting returned hits into the
  cache), and falls
  back to local lexical retrieval (`knowledge_search.dart`) when offline.
  `buildRagMedicationGuidance` only extracts treatment/medication excerpts from
  retrieved chunks and never invents drug names; `DiseaseScreen` displays a
  public `KnowledgeEvidenceCard` with citations, ingredient/treatment guidance
  tiles and an offline badge. Product ranking in `DiseaseDataService` accepts
  the knowledge hits to steer category hints and boost matching known
  ingredients while preserving legacy `KnowledgeDoc.productRecommendations`.
- Note: live `inventory_transactions` remains `rowSecurity: true` admin-only;
  the Flutter order transaction falls back gracefully on ledger permission
  errors.

## Phase 5 — offline Gemma vision (implemented)

- **Model bundle:** `assets/voice/models.json` pins both the text model
  `google_gemma-3-4b-it-Q4_K_M.gguf` (`role: "model"`, 2,489,758,112 bytes)
  and the multimodal projector `mmproj-google_gemma-3-4b-it-f16.gguf`
  (`role: "projector"`, 851,251,104 bytes, SHA-256
  `8c0fb064b019a6972856aaae2c7e4792858af3ca4561be2dbf649123ba6c40cb`),
  3,341,009,216 bytes total.
- **Download manager:** `OfflineModelManager` resolves and verifies every
  artifact in a bundle, exposes `ModelPaths` (model + projector),
  `getModelPaths`, per-artifact `modelAvailability` without an implicit
  download, and whole-bundle progress/status. `getModelPath` keeps the main
  model file contract for text-only callers.
- **Shared engine:** `GemmaEngineService` owns one lazily loaded CPU
  llama.cpp engine (context 3,072) with the projector attached, shared by
  voice replies (`OfflineLlmService` delegates to it) and offline image
  analysis. Loading is deduplicated and failed loads are not cached.
- **Offline vision:** `OfflineGemmaVisionService` checks availability before
  loading, never downloads from the scan screen, distinguishes
  `modelUnavailable`, `projectorMissing`, `visionUnsupported`,
  `imageInvalid`, `emptyResponse`, `invalidJson` and `generationFailed`, and
  sends `kPlantDoctorPrompt` + local image path via multimodal chat content
  (`maxTokens: 1200`, temperature `0.1`, thinking disabled).
- **Default detector:** `GemmaVisionDiseaseDetector` is the default
  `diseaseDetectorProvider` (through `gemmaVisionServiceProvider`). It
  validates images (≤ 15 MB), uses the shared plant-doctor prompt and robust
  `extractPlantDoctorJson` extractor, requires expected plant-doctor fields,
  and records stable `DetectionOutcome.errorCode` values so
  `DiseaseScreen` can show localized errors; timeout 10 min for local CPU
  generation).
- **Compatibility:** the OpenRouter detector remains optional compatibility
  code using the same prompt/extractor; it is no longer wired as the default
  and no API key is required. `AiLogsRepository` logs the detector model or
  falls back to `gemma-3-4b-it-q4`; `tool/build_team_apk.py` no longer
  requires or checks `OPENROUTER_API_KEY`.
- **Local smoke verification:** with the cached text model and the verified
  projector (851,251,104 bytes, SHA-256
  `8c0fb064b019a6972856aaae2c7e4792858af3ca4561be2dbf649123ba6c40cb`),
  `tool/vision_smoke.dart` confirmed native vision support and parsed a
  plant-doctor JSON response from a local rice-field photo (864 prompt tokens,
  291 completion tokens, ~174 s CPU). Output still showed Burmese
  foreign-language fragments, so this validates the offline pipeline rather
  than field diagnosis accuracy. Reproduce with
  `VISION_SMOKE_IMAGE=/path/to/leaf.jpg flutter test tool/vision_smoke.dart --reporter expanded`.

## Phase 6 — knowledge text remediation (live, 2026-12-28)

- Rebuilt all 8 published knowledge documents from clean Burmese sources and
  republished them at document `version: 2` with new `processingRunId`s,
  refreshed content/search text, and 46 clean chunks re-embedded with the
  manifest's multilingual-e5-small pipeline.
- Publish sequence: new chunks created first → documents patched → 8 new
  `knowledge_versions` rows inserted (`syncVersion` 15–22) →
  `knowledge_sync_state.published.version` set to 22 → 46 stale chunks
  deleted. Pre-repair rows were backed up first.
- Verified live public routes after publication: manifest reports version 22;
  `changes?after=14&until=22` returns the 8 republished documents; every
  `documents/:id` route returns only clean v2 chunks matching `chunkCount`;
  search returns clean non-empty results for known Burmese queries including
  `မှိုသတ်ဆေး` and `စပါးဂုတ်ကျိုးရောဂါ`. Full details are in
  `docs/KNOWLEDGE_REMEDIATION.md`.

## News & announcements feed backend (2026-12-31)

- Created `agrilink.news_updates` in the live `agrilink` database with
  `tool/setup_news_tables.sh` (idempotent; rerun verified all columns/indexes
  skipped and still available). No seed rows were inserted.
- Schema: `title` (string 255, required), `body` (mediumtext, required),
  `category` (string 120), `townships` (string 120 array), `sourceName`
  (string 255), `sourceUrl` (string 2048), `publishAt` (datetime),
  `expiresAt` (datetime), `authorId` (string 36). Index
  `by_publish_at` on `publishAt` (key, available).
- Access: `rowSecurity: false` with `read("any")` for public client reads;
  create/update/delete are restricted to `superadmin` and `departmentadmin`
  labels. Verified an anonymous REST read (no API key) returns HTTP 200 and
  `rows: []`.
- Existing `agrilink.announcements` was verified only (9 columns, 2 indexes,
  admin-only permissions) and left unchanged; official notices continue to
  load through `GET /public/announcements` and the existing offline cache.
- Client: `NewsUpdatesRepository` reads `news_updates` through Appwrite
  `TablesDB` ordered by `publishAt` descending with cursor pagination, filters
  the shared `[publishAt, expiresAt)` active window, and caches the last
  successful payload under `public_news_cache_v1`.
- **Live verification (2027-01-01):** `news_updates` still has 0 rows, while
  `announcements` has 10 active published notices and `GET
  /public/announcements` returns them with HTTP 200. The empty dedicated News
  tab was removed rather than filled with fake content; real future
  `news_updates` rows can still surface in Latest News within the 7-day
  freshness window.

## Full disease scan details sync (2027-01-01)

- **Schema:** added nullable longtext column `recordDetails` to live
  `agrilink.disease_detections` with the additive, idempotent script
  `tool/setup_disease_scan_details.sh`. The table kept its existing 13 columns,
  permissions, indexes and all 84 rows (row total verified before and after);
  no destructive changes or row rewrites were performed.
- **Client write/read:** `ScanSyncService` uploads the locally saved
  `ScanRecordDetails` snapshot (knowledge hits, medication guidance and
  suggested product/shop snapshots) as JSON in `recordDetails`.
  `DiseaseDetectionsRepository.create` writes it on create and, on a 409 for
  the deterministic scan row id, updates the existing row in place so retries
  and legacy rows pick up the full snapshot. `listForUser` now returns
  `ScanRecord`s and parses `recordDetails` string/map payloads; missing or
  malformed values fall back to a null details payload (detection-only UI)
  without dropping the scan.
- **Resync:** `ScanHistory.updateDetails` rewrites the local snapshot and
  marks the scan pending while keeping its remote id. `refreshSuggestions`
  requests a scans sync after updating local details, so the existing cloud
  row is updated through the 409 path; offline devices retry later.

## Catalog media access (2027-01-01)

- **Problem:** release APKs strip `APPWRITE_API_KEY`, but the
  `agricultural-documents` bucket has `fileSecurity: true` and all imported
  catalog images only granted read access to admin labels. Product photos and
  shop logos returned `404` without the admin key, so the Shops tab showed
  placeholders even though product rows loaded from the public tables.
- **Fix:** `tool/setup_catalog_media_access.py` (idempotent, supports
  `--dry-run` and `--verify-only`) additively appends `read("any")` to the
  permissions of files referenced by catalog rows only: 131 product images
  (`products.imageIds`) and 5 shop logos (`shops.logoId`), 136 files total.
  Existing admin label grants are preserved.
- **Verification:** anonymous and empty-key `/view` requests return
  `200 image/jpeg` for product and shop media, while a protected PDF still
  returns `404`. The bucket remains `fileSecurity: true` with no `read("any")`
  bucket grant, so verification files, PDFs and other uploads stay private.
  Re-run the script after importing new catalog products or shops.

## What this means for the plan

1. Keep `knowledge_*` and `rate_limits` admin-only; do not open table
   permissions to farmers.
2. Reuse the public knowledge manifest/changes/documents routes for a local,
   cached retrieval layer; optionally add a server-side hybrid search route
   later.
3. Keep client order placement atomic and extend it with the inventory ledger,
   pagination, and local abuse guards; the trusted Function order flow remains
   the server-side reference.
4. Surface live features that are populated and useful: announcements,
   knowledge citations/medication suggestions, order history, and seller
   inventory status.
5. **Completed in Phase 5:** offline Gemma vision now ships the matching
   `mmproj-google_gemma-3-4b-it-f16.gguf` projector in the manifest
   (851,251,104 bytes, SHA-256
   `8c0fb064b019a6972856aaae2c7e4792858af3ca4561be2dbf649123ba6c40cb`) and
   runs through the shared offline Gemma 3 4B engine with no OpenRouter key
   requirement.
