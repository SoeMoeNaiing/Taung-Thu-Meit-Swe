# ADR-004: Local DB as source of truth
- Status: Accepted
- Context: Rural Myanmar has intermittent or absent connectivity.
- Decision: Write to `drift` (SQLite) first, read UI streams from local DB, and sync to Appwrite in the background.
