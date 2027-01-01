#!/usr/bin/env python3
"""Make catalog product photos and shop logos publicly readable.

The `products` and `shops` tables are public-read, but the
`agricultural-documents` Storage bucket has `fileSecurity: true` and the
imported catalog images only carry admin-label read grants. Release APKs
intentionally omit the Appwrite admin API key, so those files return 404 for
farmers and product photos stay as placeholders.

This additive, idempotent script adds `read("any")` only to files referenced
by catalog rows (`products.imageIds`, `shops.logoId`) and leaves private
verification files, PDFs and other uploads untouched.

Usage: tool/setup_catalog_media_access.py [--dry-run | --verify-only]
"""
from __future__ import annotations

import argparse
import json
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / "config/dart_defines.json"
PUBLIC_READ = 'read("any")'


def die(message: str) -> None:
    print(f"❌ {message}", file=sys.stderr)
    raise SystemExit(1)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args()

    if not CONFIG.exists():
        die(f"{CONFIG} missing")
    config = json.loads(CONFIG.read_text())
    endpoint = config.get("APPWRITE_ENDPOINT", "https://sgp.cloud.appwrite.io/v1").rstrip("/")
    project = config.get("APPWRITE_PROJECT_ID", "")
    api_key = config.get("APPWRITE_API_KEY", "")
    database = config.get("APPWRITE_DATABASE_ID", "agrilink")
    bucket = config.get("APPWRITE_SHOPS_BUCKET_ID", "agricultural-documents")
    if not project or not api_key:
        die("APPWRITE_PROJECT_ID / APPWRITE_API_KEY missing in config/dart_defines.json")

    headers = {
        "X-Appwrite-Project": project,
        "X-Appwrite-Key": api_key,
    }

    def api(method: str, path: str, queries: list[dict] | None = None,
            body: dict | None = None) -> dict:
        url = endpoint + path
        if queries:
            url += "?" + urllib.parse.urlencode(
                [("queries[]", json.dumps(query)) for query in queries]
            )
        data = None
        request_headers = dict(headers)
        if body is not None:
            data = json.dumps(body).encode()
            request_headers["Content-Type"] = "application/json"
        request = urllib.request.Request(url, data=data, headers=request_headers, method=method)
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                return json.load(response)
        except urllib.error.HTTPError as error:
            detail = error.read().decode(errors="replace")[:400]
            raise RuntimeError(f"{method} {path} failed ({error.code}): {detail}") from None

    def all_rows(table: str) -> list[dict]:
        rows: list[dict] = []
        cursor: str | None = None
        while True:
            queries = [{"method": "limit", "values": [100]}]
            if cursor:
                queries.append({"method": "cursorAfter", "values": [cursor]})
            page = api("GET", f"/tablesdb/{database}/tables/{table}/rows", queries=queries)
            batch = page.get("rows", [])
            rows.extend(batch)
            if len(batch) < 100:
                return rows
            cursor = batch[-1]["$id"]

    def collect_ids(value) -> set[str]:
        result: set[str] = set()
        if isinstance(value, str):
            trimmed = value.strip()
            if trimmed:
                result.add(trimmed)
        elif isinstance(value, list):
            for item in value:
                result.update(collect_ids(item))
        return result

    def catalog_file_ids() -> tuple[set[str], int, int]:
        product_ids: set[str] = set()
        for row in all_rows("products"):
            for key in ("imageIds", "imageId", "photoIds"):
                product_ids.update(collect_ids(row.get(key)))
        shop_ids: set[str] = set()
        for row in all_rows("shops"):
            for key in ("logoId", "logoIds", "imageIds"):
                shop_ids.update(collect_ids(row.get(key)))
        return product_ids | shop_ids, len(product_ids), len(shop_ids)

    file_ids, product_count, shop_count = catalog_file_ids()
    print(f"Catalog media references: {len(file_ids)} files "
          f"({product_count} product, {shop_count} shop)")

    updated = 0
    already_public = 0
    missing: list[str] = []
    not_public: list[str] = []
    for file_id in sorted(file_ids):
        try:
            metadata = api("GET", f"/storage/buckets/{bucket}/files/{file_id}")
        except RuntimeError as error:
            if "(404)" in str(error):
                missing.append(file_id)
                continue
            die(str(error))
        permissions = list(metadata.get("$permissions") or [])
        if PUBLIC_READ in permissions:
            already_public += 1
            continue
        if args.verify_only:
            not_public.append(file_id)
            continue
        new_permissions = permissions + [PUBLIC_READ]
        if args.dry_run:
            print(f"  [would grant] {file_id}")
            updated += 1
            continue
        response = api(
            "PUT",
            f"/storage/buckets/{bucket}/files/{file_id}",
            body={"permissions": new_permissions},
        )
        verified = list(response.get("$permissions") or [])
        if PUBLIC_READ not in verified:
            die(f"file {file_id} permission update did not persist")
        updated += 1

    if missing:
        print(f"⚠️  referenced files missing from bucket: {len(missing)}")
        for file_id in missing[:10]:
            print(f"    {file_id}")
    if args.verify_only:
        if not_public:
            print(f"❌ {len(not_public)} catalog files are not publicly readable")
            for file_id in not_public[:10]:
                print(f"    {file_id}")
            return 1
        print(f"✅ all {len(file_ids) - len(missing)} catalog files have {PUBLIC_READ}")
        return 0
    action = "would update" if args.dry_run else "updated"
    print(f"Done: {action}={updated}, already_public={already_public}, missing={len(missing)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
