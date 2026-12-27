# Backend audit — 2026-12-27

Read-only audit of the live Appwrite project (`agrilink` database) using the
local admin config. No secrets are recorded here.

## Live tables

32 tables are provisioned. The following are relevant to farmer-facing
features:

| Area | Tables | Live rows | Notes |
| --- | --- | ---: | --- |
| Catalogue | `shops`, `products`, `categories` | 8 / 120 / 37 | Public read on shops/products. |
| Buying | `shop_orders` | 36 | Used by the Flutter client today. |
| Trusted orders | `orders`, `order_items`, `inventory_transactions` | 0 / 0 / 142 | Managed by `agrilink-api` and the shop portal. |
| Knowledge | `knowledge_documents`, `knowledge_chunks`, `knowledge_versions`, `knowledge_sync_state` | 8 / 46 / 8 / 1 | Admin-only direct access; published docs are exposed through public Function routes. `disease_knowledge` is referenced in an older snapshot but is **not present live**. |
| Market | `produce_listings` | 1 | Cursor-paginated client feed. |
| Farmer data | `farmer_profiles`, `farmer_observations` | 1 / 6 | Local-first sync. |
| Department | `announcements`, `crop_reports`, `service_requests`, `agro_shops`, `shop_medications` | 1 / 0 / 0 / 0 / 0 | Mostly empty; announcements has 1 expired test row. |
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

There is **no public knowledge search/RAG endpoint yet** and no public
announcement/notification surfacing in the Flutter app.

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
5. Offline Gemma vision needs a matching `mmproj` projector. The current
   manifest only has the text GGUF. A compatible projector exists in the same
   Hugging Face repository/revision:
   `mmproj-google_gemma-3-4b-it-f16.gguf`
   (851,251,104 bytes, SHA-256
   `8c0fb064b019a6972856aaae2c7e4792858af3ca4561be2dbf649123ba6c40cb`).
