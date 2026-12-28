# Knowledge-base text remediation (Burmese RAG readability)

This document records the client-side safeguards added for unreadable Burmese
knowledge suggestions and the backend re-ingestion work still required to
repair the live source rows. The Flutter client is offline-first and does not
mutate production `knowledge_*` tables; live repair must run from the backend
repository/admin tooling with clean source documents.

## Problem observed

Some published `knowledge_chunks` contain broken Myanmar Unicode where
whitespace or duplicated dependent signs split syllables, for example:

- `စပ ါးခင်ါးမ ာါးတွင်` — spaces before dependent signs (`ါ`, `ာ`, …)
- doubled vowel signs/asat such as two `ိ`, two `ာ`, or two `်` in a row

Valid Unicode Burmese never places whitespace before a dependent sign
(`U+102B`–`U+103E`) and never stacks these vowel signs/asat in duplicate.
Because the chunks themselves are broken, the RAG guidance citations rendered
excerpts that looked garbled to farmers. Live search also returned zero rows
for some Burmese queries during this pass; the client therefore still depends
on clean cached documents and clean re-ingestion.

## Client safeguards implemented

### Search and guidance (`lib/core/services/disease/knowledge_search.dart`)

- `hasCorruptedKnowledgeText` flags text matching either:
  - whitespace followed by a Myanmar dependent sign (`\s[\u102B-\u103E]`), or
  - duplicated/stacked signs (`[\u102B\u102C]{2,}`, `[\u102D\u102E]{2,}`,
    `[\u103A]{2,}`, `[\u103A][\u102B\u102C]`).
- `isReadableKnowledgeText` is the inverse helper used by callers/tests.
- `searchCachedKnowledge` skips every corrupted chunk before scoring, so a
  corrupted chunk cannot win a document slot or hide a clean sibling chunk.
- `buildRagMedicationGuidance` skips corrupted hits by checking both `snippet`
  and `chunk.text`, so garbled excerpts never become medication guidance.
- `truncateKnowledgeGraphemes` uses `package:characters` so guidance detail is
  cut on user-perceived grapheme boundaries (Myanmar combining marks and
  stacked consonants stay attached).
- `_makeSnippet` also slices user-perceived characters, so long Myanmar
  snippets end on a complete cluster with `…` instead of a split mark.
- `cleanKnowledgeChunkText` removes extracted page markers
  (`-- 1 of 2 --`) and normalizes incidental whitespace.

### Cache and sync (`lib/core/services/disease/knowledge_repository.dart`)

- Cache key bumped from `knowledge_cache_v1` to `knowledge_cache_v2`
  (`KnowledgeRepository.cacheKey`); `legacyCacheKey` documents the old key.
  Old v1 entries are ignored but left untouched, forcing a clean rebuild on
  the next sync/search rather than continuing to serve corrupt text.
- Corrupted chunks are filtered on every ingress path:
  - `_fetchDocument` drops corrupt chunks while paging document chunks,
  - `_parseDocuments` drops corrupt chunks when reading the cache,
  - `search` filters corrupt hits from online results before returning or
    upserting them,
  - `_upsertHits` refuses to cache corrupted chunk text.
- `searchCachedKnowledge` still applies the same corrupt-chunk guard during
  `cachedSearch`, covering snapshots written by older app versions.

### Tests

- `test/core/knowledge_search_test.dart` covers grapheme-safe truncation and
  snippets, corrupt-text detection, page-marker cleanup, skipping corrupt
  chunks/hits, and guidance extraction.
- `test/core/knowledge_repository_test.dart` covers v1 cache isolation, cache
  parsing with corrupt chunks, sync fetch filtering, and online search
  filtering before caching.

## Backend re-ingestion specification

The client filters bad chunks, but the live knowledge text should be repaired
at the source so online search improves and citations carry clean Burmese.
Execute this in the backend/admin repo (not from this Flutter client).

### 1. Audit and quarantine affected rows

1. Scan every published document in `knowledge_documents` and its
   current-run chunks in `knowledge_chunks` with the same conservative
   patterns above (plus a visual review of flagged text).
2. Record affected `documentId`s, current `documentVersion`,
   `processingRunId`, and chunk ids. Do not edit chunk text in place with
   blind regex substitutions: repair the source text first.
3. Confirm the public search route's response rows are included in the audit
   (snippet and chunk text).

### 2. Repair source text

1. Recover the original clean Unicode source for each affected document
   (authoring file or a fresh, Myanmar-aware extraction/OCR from the source
   PDF). Preserve intended word spaces and dependent-sign order.
2. Validate cleaned text before ingestion:
   - no whitespace immediately before `\u102B`–`\u103E`;
   - no doubled vowel signs/asat listed above;
   - Myanmar text segments remain grapheme-safe and non-empty;
   - no `-- N of M --` page markers leak into chunks.
3. If the source document cannot be recovered, unpublish/archive it rather
   than serving corrupted guidance.

### 3. Re-chunk, re-embed and republish

1. Rebuild chunks for each repaired document with the standard chunking
   pipeline; increment `documentVersion` and assign a new `processingRunId` to
   the document and all of its new chunks.
2. Recompute embeddings with `intfloat/multilingual-e5-small` (384
   dimensions) for the new chunks.
3. Publish through the existing knowledge workflow so the change feed records
   the update in `knowledge_versions` and bumps
   `knowledge_sync_state.published`. Stale chunks from the previous run must
   be archived/deleted or must not match the document's current
   `processingRunId`.
4. Update the server-side search snippet builder to truncate on grapheme
   boundaries (for example `Intl.Segmenter` with granularity `grapheme` in
   Node, or equivalent) so API snippets never split Myanmar clusters.

### 4. Verify and roll out

1. Check the public API after publishing:
   - `GET /public/knowledge/manifest` reports the new version.
   - `GET /public/knowledge/changes?after=<old>&until=<new>` lists the
     republished documents.
   - `GET /public/knowledge/documents/:id` returns only clean current-run
     chunks.
   - `GET /public/knowledge/search?q=<encoded Burmese query>` returns non-empty
     rows for known queries (for example `မှိုသတ်ဆေး` and
     `စပါးဂုတ်ကျိုးရောဂါ`) and every returned snippet/chunk passes the
     corruption detector.
2. Run the client tests:
   `flutter test --no-pub test/core/knowledge_search_test.dart test/core/knowledge_repository_test.dart`.
3. Deploy/observe: clients on the new build ignore `knowledge_cache_v1` and
   rebuild `knowledge_cache_v2` from the next sync or online search. If a
   corrupt chunk is ever published again, the client still filters it and
   falls back to readable cached documents.

## Current status

- Client safeguards, cache isolation and tests are complete in this repo.
- Live knowledge data was repaired and republished on 2026-12-28 after backing
  up the original `knowledge_*` rows.
  - All 8 published documents were rebuilt from clean sources (the 7 matched
    original WordPress articles plus the peanut-rust article reconstructed from
    its two-page PDF and checked against the source glyph stream).
  - Each document was republished at `version: 2` with a new
    `processingRunId`, refreshed `content`/`contentHash`/`searchText`,
    updated `chunkCount`, and 46 clean chunks total (0 corruption-detector
    matches) re-embedded with the live manifest pipeline
    (`Xenova/multilingual-e5-small` int8 ONNX, 384 dimensions, mean pooling,
    L2 normalization, `passage: ` prefix, max 512 tokens; longest chunk 245
    tokens).
  - Publish order was: create all new chunks, patch documents, insert
    `knowledge_versions` rows `syncVersion` 15–22, bump
    `knowledge_sync_state.published.version` to 22, then delete the 46 stale
    chunks. Curated metadata (titles/categories/crop types/authors) was
    preserved; the ZWNJ in the sesame pod-borer title was left unchanged.
  - Public route verification passed after publication:
    - `GET /public/knowledge/manifest` reports `version: "22"` with the
      embedding pipeline metadata intact.
    - `GET /public/knowledge/changes?after=14&until=22` lists all 8 republished
      documents (`syncVersion` 15–22).
    - Every `GET /public/knowledge/documents/:id` returns document version 2
      and only clean new-run chunks matching the planned chunk texts.
    - `GET /public/knowledge/search` returns non-empty clean results for
      `မှိုသတ်ဆေး`, `စပါးဂုတ်ကျိုးရောဂါ`, `ဖားဥမှို`, `မြေပဲသံချေး`, `လှေးပိုး`,
      `နှမ်းရိုးမဲ` and `စူပါအယ်လ်နီညို`; every returned snippet and chunk
      passes the corruption detector.
  - Clients on the new build ignore `knowledge_cache_v1` and rebuild
    `knowledge_cache_v2` from the next sync or online search.
