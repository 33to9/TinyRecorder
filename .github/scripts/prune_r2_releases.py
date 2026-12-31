#!/usr/bin/env python3
"""Prune older versioned TinyRecorder release artifacts from Cloudflare R2.

Keeps the newest N semantic versions (default: 5) plus the current version being
published, and never touches unversioned root files (latest.json, appcast.xml,
install.sh, etc.). Older versions remain permanently available on GitHub Releases.
"""

from __future__ import annotations

import argparse
import http.client
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from typing import Iterable

VERSIONED_KEY_PATTERNS = (
    re.compile(r"^TinyRecorder_v(\d+\.\d+\.\d+)\.dmg\Z"),
    re.compile(r"^TinyRecorder_v(\d+\.\d+\.\d+)_macOS\.zip\Z"),
    re.compile(r"^releases/v(\d+\.\d+\.\d+)\.json\Z"),
)

VERSION_RE = re.compile(r"^v?(\d+\.\d+\.\d+)\Z")


def parse_version(ver: str) -> tuple[int, int, int]:
    m = VERSION_RE.match(ver.strip())
    if not m:
        raise ValueError(f"invalid semantic version: {ver!r}")
    parts = m.group(1).split(".")
    return (int(parts[0]), int(parts[1]), int(parts[2]))


def format_version(ver_tuple: tuple[int, int, int]) -> str:
    return f"{ver_tuple[0]}.{ver_tuple[1]}.{ver_tuple[2]}"


def extract_key_version(key: str) -> str | None:
    for pat in VERSIONED_KEY_PATTERNS:
        m = pat.match(key)
        if m:
            return m.group(1)
    return None


def select_keys_to_prune(
    keys: Iterable[str],
    keep: int = 5,
    current_version: str | None = None,
) -> tuple[list[str], list[str]]:
    """Return (kept_versions_desc, keys_to_delete_sorted).

    Retains the top `keep` semantic versions present in `keys`, and additionally
    protects `current_version` without letting an un-uploaded `current_version`
    evict an extra existing version.
    """
    if keep < 1:
        raise ValueError("keep must be >= 1")

    key_list = list(keys)
    existing_tuples: set[tuple[int, int, int]] = set()
    key_versions: list[tuple[str, tuple[int, int, int]]] = []

    for key in key_list:
        ver = extract_key_version(key)
        if ver is not None:
            vt = parse_version(ver)
            existing_tuples.add(vt)
            key_versions.append((key, vt))

    sorted_existing = sorted(existing_tuples, reverse=True)
    kept_tuples = set(sorted_existing[:keep])

    if current_version:
        kept_tuples.add(parse_version(current_version))

    kept_versions = [format_version(vt) for vt in sorted(kept_tuples, reverse=True)]
    to_delete = sorted(key for key, vt in key_versions if vt not in kept_tuples)
    return kept_versions, to_delete


def cf_request(
    method: str,
    url: str,
    token: str,
    retries: int = 3,
    ignore_404: bool = False,
) -> dict:
    last_err: Exception | None = None
    for attempt in range(1, retries + 1):
        req = urllib.request.Request(
            url,
            method=method,
            headers={
                "Authorization": f"Bearer {token}",
                "User-Agent": "TinyRecorder-R2-Pruner/1.0",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                raw = resp.read().decode("utf-8", errors="replace")
                if not raw.strip():
                    if method == "DELETE":
                        return {"success": True}
                    raise RuntimeError(f"{method} {url} returned an empty response body")
                data = json.loads(raw)
                if not isinstance(data, dict):
                    raise RuntimeError(f"Cloudflare API returned non-object JSON: {type(data).__name__}")
                if data.get("success") is not True:
                    raise RuntimeError(f"Cloudflare API returned success!=true: {raw[:400]}")
                return data
        except urllib.error.HTTPError as e:
            try:
                body = e.read().decode("utf-8", errors="replace")[:400]
            except Exception:
                body = ""
            if ignore_404 and e.code == 404:
                return {"success": True, "already_deleted": True}
            last_err = RuntimeError(f"{method} {url} -> HTTP {e.code}: {body}")
            if 400 <= e.code < 500 and e.code != 429:
                raise last_err from e
        except (
            urllib.error.URLError,
            http.client.HTTPException,
            OSError,
            TimeoutError,
            json.JSONDecodeError,
            RuntimeError,
        ) as e:
            last_err = e
        if attempt < retries:
            time.sleep(2 * attempt)
    assert last_err is not None
    raise last_err


def list_objects(account_id: str, bucket: str, token: str) -> list[dict]:
    encoded_account = urllib.parse.quote(account_id, safe="")
    encoded_bucket = urllib.parse.quote(bucket, safe="")
    base = (
        f"https://api.cloudflare.com/client/v4/accounts/{encoded_account}"
        f"/r2/buckets/{encoded_bucket}/objects"
    )
    objects: list[dict] = []
    cursor: str | None = None
    seen_cursors: set[str] = set()

    while True:
        params = {"per_page": "1000"}
        if cursor:
            params["cursor"] = cursor
        url = f"{base}?{urllib.parse.urlencode(params)}"
        data = cf_request("GET", url, token)
        batch = data.get("result")
        if batch is None:
            batch = []
        if not isinstance(batch, list):
            raise RuntimeError(f"Cloudflare R2 list returned non-list result: {type(batch).__name__}")
        objects.extend(batch)
        info = data.get("result_info")
        if info is None:
            info = {}
        if not isinstance(info, dict):
            raise RuntimeError(f"Cloudflare R2 list returned non-dict result_info: {type(info).__name__}")
        if info.get("is_truncated"):
            next_cursor = info.get("cursor")
            if not isinstance(next_cursor, str) or not next_cursor or next_cursor in seen_cursors:
                raise RuntimeError("Cloudflare R2 pagination truncated without a valid next cursor; aborting prune")
            seen_cursors.add(next_cursor)
            cursor = next_cursor
        else:
            break
    return objects


def delete_object(account_id: str, bucket: str, key: str, token: str) -> dict:
    encoded_account = urllib.parse.quote(account_id, safe="")
    encoded_bucket = urllib.parse.quote(bucket, safe="")
    encoded_key = urllib.parse.quote(key, safe="/")
    url = (
        f"https://api.cloudflare.com/client/v4/accounts/{encoded_account}"
        f"/r2/buckets/{encoded_bucket}/objects/{encoded_key}"
    )
    return cf_request("DELETE", url, token, ignore_404=True)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bucket", default="tinyrecorder-releases", help="R2 bucket name")
    parser.add_argument("--keep", type=int, default=5, help="Number of newest versions to retain (default: 5)")
    parser.add_argument("--current-version", default=None, help="Version currently being released (always kept)")
    parser.add_argument("--dry-run", action="store_true", help="Print actions without deleting objects")
    args = parser.parse_args(argv)
    if args.keep < 1:
        parser.error("--keep must be >= 1")

    account_id = os.environ.get("CLOUDFLARE_ACCOUNT_ID", "").strip()
    token = (
        os.environ.get("CLOUDFLARE_R2_API_TOKEN", "").strip()
        or os.environ.get("CLOUDFLARE_API_TOKEN", "").strip()
    )
    if not account_id or not token:
        print(
            "Error: CLOUDFLARE_ACCOUNT_ID and CLOUDFLARE_R2_API_TOKEN (or CLOUDFLARE_API_TOKEN) must be set.",
            file=sys.stderr,
        )
        return 1

    objects = list_objects(account_id, args.bucket, token)
    size_by_key: dict[str, int] = {}
    for o in objects:
        if not isinstance(o, dict) or not isinstance(o.get("key"), str):
            raise RuntimeError(f"Unexpected object entry in R2 listing: {o!r}")
        size_by_key[o["key"]] = int(o.get("size") or 0)

    kept_versions, to_delete = select_keys_to_prune(
        size_by_key.keys(),
        keep=args.keep,
        current_version=args.current_version,
    )

    print(f"R2 bucket '{args.bucket}': {len(objects)} objects total")
    print(f"Keeping {len(kept_versions)} version(s): {', '.join('v' + v for v in kept_versions)}")

    if not to_delete:
        print("Nothing to prune.")
        return 0

    total_bytes = sum(size_by_key.get(k, 0) for k in to_delete)
    verb = "Would delete" if args.dry_run else "Deleting"
    print(f"{verb} {len(to_delete)} object(s) ({total_bytes / (1024 * 1024):.2f} MB):")
    deleted = 0
    failed = 0
    freed_bytes = 0
    for key in to_delete:
        size_bytes = size_by_key.get(key, 0)
        size_mb = size_bytes / (1024 * 1024)
        if args.dry_run:
            print(f"  [dry-run] {key} ({size_mb:.2f} MB)")
            continue
        try:
            res = delete_object(account_id, args.bucket, key, token)
            deleted += 1
            freed_bytes += size_bytes
            suffix = " (already absent)" if res.get("already_deleted") else ""
            print(f"  deleted {key} ({size_mb:.2f} MB){suffix}")
        except Exception as exc:
            failed += 1
            print(f"  ERROR deleting {key}: {exc}", file=sys.stderr)

    if not args.dry_run:
        print(f"Pruned {deleted} object(s), freed {freed_bytes / (1024 * 1024):.2f} MB (failed: {failed}).")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
