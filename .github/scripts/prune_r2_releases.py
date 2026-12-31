#!/usr/bin/env python3
"""Prune older versioned TinyRecorder release artifacts from Cloudflare R2.

Keeps the newest N semantic versions (default: 5) plus the current version being
published, and never touches unversioned root files (latest.json, appcast.xml,
install.sh, etc.). Older versions remain permanently available on GitHub Releases.
"""

from __future__ import annotations

import argparse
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
    re.compile(r"^TinyRecorder_v(\d+\.\d+\.\d+)\.dmg$"),
    re.compile(r"^TinyRecorder_v(\d+\.\d+\.\d+)_macOS\.zip$"),
    re.compile(r"^releases/v(\d+\.\d+\.\d+)\.json$"),
)

VERSION_RE = re.compile(r"^v?(\d+\.\d+\.\d+)$")


def parse_version(ver: str) -> tuple[int, int, int]:
    m = VERSION_RE.match(ver.strip())
    if not m:
        raise ValueError(f"invalid semantic version: {ver!r}")
    parts = m.group(1).split(".")
    return (int(parts[0]), int(parts[1]), int(parts[2]))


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
    """Return (kept_versions_desc, keys_to_delete_sorted)."""
    if keep < 1:
        raise ValueError("keep must be >= 1")

    key_list = list(keys)
    versions: set[str] = set()
    key_versions: list[tuple[str, str]] = []

    for key in key_list:
        ver = extract_key_version(key)
        if ver is not None:
            versions.add(ver)
            key_versions.append((key, ver))

    norm_current: str | None = None
    if current_version:
        m = VERSION_RE.match(current_version.strip())
        if not m:
            raise ValueError(f"invalid --current-version: {current_version!r}")
        norm_current = m.group(1)
        versions.add(norm_current)

    sorted_versions = sorted(versions, key=parse_version, reverse=True)
    kept_set = set(sorted_versions[:keep])
    if norm_current is not None:
        kept_set.add(norm_current)

    kept_versions = sorted(kept_set, key=parse_version, reverse=True)
    to_delete = sorted(key for key, ver in key_versions if ver not in kept_set)
    return kept_versions, to_delete


def cf_request(
    method: str,
    url: str,
    token: str,
    retries: int = 3,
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
                data = json.loads(raw) if raw.strip() else {"success": True}
                if not data.get("success", False):
                    raise RuntimeError(f"Cloudflare API returned success=false: {raw[:400]}")
                return data
        except urllib.error.HTTPError as e:
            body = e.read().decode("utf-8", errors="replace")[:400]
            last_err = RuntimeError(f"{method} {url} -> HTTP {e.code}: {body}")
            if 400 <= e.code < 500 and e.code != 429:
                raise last_err from e
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, RuntimeError) as e:
            last_err = e
        if attempt < retries:
            time.sleep(2 * attempt)
    assert last_err is not None
    raise last_err


def list_objects(account_id: str, bucket: str, token: str) -> list[dict]:
    base = (
        f"https://api.cloudflare.com/client/v4/accounts/{account_id}"
        f"/r2/buckets/{urllib.parse.quote(bucket, safe='')}/objects"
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
        batch = data.get("result") or []
        objects.extend(batch)
        info = data.get("result_info") or {}
        next_cursor = info.get("cursor")
        if info.get("is_truncated") and next_cursor and next_cursor not in seen_cursors:
            seen_cursors.add(next_cursor)
            cursor = next_cursor
        else:
            break
    return objects


def delete_object(account_id: str, bucket: str, key: str, token: str) -> None:
    encoded_bucket = urllib.parse.quote(bucket, safe="")
    encoded_key = urllib.parse.quote(key, safe="/")
    url = (
        f"https://api.cloudflare.com/client/v4/accounts/{account_id}"
        f"/r2/buckets/{encoded_bucket}/objects/{encoded_key}"
    )
    cf_request("DELETE", url, token)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bucket", default="tinyrecorder-releases", help="R2 bucket name")
    parser.add_argument("--keep", type=int, default=5, help="Number of newest versions to retain (default: 5)")
    parser.add_argument("--current-version", default=None, help="Version currently being released (always kept)")
    parser.add_argument("--dry-run", action="store_true", help="Print actions without deleting objects")
    args = parser.parse_args(argv)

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
    size_by_key = {o["key"]: int(o.get("size", 0)) for o in objects if "key" in o}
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

    freed_bytes = sum(size_by_key.get(k, 0) for k in to_delete)
    verb = "Would delete" if args.dry_run else "Deleting"
    print(f"{verb} {len(to_delete)} object(s) ({freed_bytes / (1024 * 1024):.2f} MB):")
    for key in to_delete:
        size_mb = size_by_key.get(key, 0) / (1024 * 1024)
        if args.dry_run:
            print(f"  [dry-run] {key} ({size_mb:.2f} MB)")
        else:
            delete_object(account_id, args.bucket, key, token)
            print(f"  deleted {key} ({size_mb:.2f} MB)")

    if not args.dry_run:
        print(f"Pruned {len(to_delete)} object(s), freed {freed_bytes / (1024 * 1024):.2f} MB.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
