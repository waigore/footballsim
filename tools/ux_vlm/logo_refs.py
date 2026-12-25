#!/usr/bin/env python3
"""Reference logo manifest, seed DB lookup, and runtime HTTPS image fetcher.

Enforces Option B for `logo-vlm`: real reference logos are NEVER committed to
the repository; they are fetched at runtime from authoritative HTTPS URLs
listed in `logo_references.yaml` and verified as raster images (PNG/JPEG/WEBP).
Synthetic stub clubs (matching `^[A-Z]{3}-[A-Z]{3}R[0-9]{2}$`) have no
real-world emblem and are explicitly exempted.
"""

from __future__ import annotations

import hashlib
import re
import sqlite3
import ssl
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

import yaml

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_DB = ROOT / "data" / "pl_seed.sqlite"
DEFAULT_REFS = Path(__file__).resolve().parent / "logo_references.yaml"
DEFAULT_RUBRIC = Path(__file__).resolve().parent / "logo_rubric.yaml"

# Exact pattern of the 482 synthetic/placeholder stub clubs in data/pl_seed.sqlite
# (e.g. SUI-SUIR11 "Switzerland Sporting 1", UKR-UKRR41 "Ukraine Athletic 4").
SYNTHETIC_CLUB_RE = re.compile(r"^[A-Z]{3}-[A-Z]{3}R[0-9]{2}$")
VALID_KEY_RE = re.compile(r"^(club|comp):[A-Za-z0-9_-]+$")


def _ssl_context() -> ssl.SSLContext:
    try:
        import certifi

        return ssl.create_default_context(cafile=certifi.where())
    except Exception:  # noqa: BLE001
        return ssl.create_default_context()


def is_synthetic_club(club_id: str, stub: int = 1) -> bool:
    """True when club_id is a synthetic placeholder stub with no real-world logo."""
    return bool(stub) and bool(SYNTHETIC_CLUB_RE.match(club_id))


def load_seed_entities(
    db_path: Path = DEFAULT_DB,
) -> tuple[dict[str, dict[str, Any]], dict[str, dict[str, Any]]]:
    """Return (clubs_by_id, comps_by_id) from data/pl_seed.sqlite."""
    if not db_path.is_file():
        raise FileNotFoundError(f"Seed database not found: {db_path}")
    con = sqlite3.connect(str(db_path))
    try:
        clubs: dict[str, dict[str, Any]] = {}
        for cid, name, country, stub in con.execute(
            "SELECT id, name, country, stub FROM club"
        ):
            clubs[str(cid)] = {
                "id": str(cid),
                "kind": "club",
                "name": str(name),
                "country": str(country or ""),
                "stub": int(stub or 0),
                "synthetic": is_synthetic_club(str(cid), int(stub or 0)),
            }
        comps: dict[str, dict[str, Any]] = {}
        for comp_id, name, country in con.execute(
            "SELECT id, name, country FROM competition"
        ):
            comps[str(comp_id)] = {
                "id": str(comp_id),
                "kind": "comp",
                "name": str(name),
                "country": str(country or ""),
                "stub": 0,
                "synthetic": False,
            }
        return clubs, comps
    finally:
        con.close()


def load_references(refs_path: Path = DEFAULT_REFS) -> dict[str, str]:
    """Load and validate {`club:<id>`|`comp:<id>`: https_url}."""
    data = yaml.safe_load(refs_path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise ValueError(f"{refs_path}: expected a YAML mapping at root")
    raw = data.get("references")
    if raw is None:
        return {}
    if not isinstance(raw, dict):
        raise ValueError(f"{refs_path}: 'references' must be a mapping")
    out: dict[str, str] = {}
    for k, v in raw.items():
        key = str(k).strip()
        url = str(v or "").strip()
        if not VALID_KEY_RE.match(key):
            raise ValueError(
                f"{refs_path}: invalid reference key {key!r} "
                "(expected club:<id> or comp:<id>)"
            )
        if not url.startswith("https://"):
            raise ValueError(
                f"{refs_path}: reference URL for {key} must use https://, got {url!r}"
            )
        out[key] = url
    return out


def sniff_image_mime(data: bytes) -> str | None:
    """Identify PNG/JPEG/WEBP by magic bytes; return None for non-images/HTML."""
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if len(data) >= 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "image/webp"
    return None


def fetch_reference_image(
    key: str,
    url: str,
    *,
    cache_dir: Path | None = None,
    timeout: float = 20.0,
    attempts: int = 3,
) -> tuple[bytes, str]:
    """Download and validate a reference raster image over HTTPS."""
    cache_path: Path | None = None
    if cache_dir is not None:
        cache_dir.mkdir(parents=True, exist_ok=True)
        digest = hashlib.sha256(url.encode("utf-8")).hexdigest()[:16]
        safe_key = key.replace(":", "__")
        cache_path = cache_dir / f"{safe_key}_{digest}.img"
        if cache_path.is_file():
            cached = cache_path.read_bytes()
            mime = sniff_image_mime(cached)
            if mime is not None:
                return cached, mime

    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": "footballsim-logo-vlm/1.0 (+https://github.com/waigore/footballsim)",
            "Accept": "image/png,image/webp,image/jpeg,*/*;q=0.8",
        },
    )
    last_err: BaseException | None = None
    data: bytes | None = None
    for attempt in range(attempts):
        try:
            with urllib.request.urlopen(
                req, timeout=timeout, context=_ssl_context()
            ) as resp:
                data = resp.read()
            break
        except urllib.error.HTTPError as exc:
            last_err = exc
            if exc.code in (429, 500, 502, 503, 504) and attempt + 1 < attempts:
                time.sleep(1.5 * (attempt + 1))
                continue
            raise RuntimeError(
                f"{key}: failed to fetch reference image {url} (HTTP {exc.code})"
            ) from exc
        except (TimeoutError, urllib.error.URLError, OSError) as exc:
            last_err = exc
            if attempt + 1 < attempts:
                time.sleep(1.5 * (attempt + 1))
                continue
            raise RuntimeError(
                f"{key}: failed to fetch reference image {url}: {exc}"
            ) from exc

    if not data:
        raise RuntimeError(f"{key}: empty reference image from {url} ({last_err})")
    mime = sniff_image_mime(data)
    if mime is None:
        raise RuntimeError(
            f"{key}: reference URL {url} did not return a PNG/JPEG/WEBP raster image"
        )
    if cache_path is not None:
        cache_path.write_bytes(data)
    return data, mime
