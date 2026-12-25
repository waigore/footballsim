#!/usr/bin/env python3
"""Side-by-side VLM similarity grader for code-drawn club & competition logos.

Compares each code-drawn VectorLogo PNG rendered by Godot (`shots/logo_vlm/`)
against its real-world reference logo fetched at runtime from
`tools/ux_vlm/logo_references.yaml` (Option B: zero logo assets in git).

Pass requirement: structured 100-point similarity score >= 80 (default) and
`broken_render == false`.
"""

from __future__ import annotations

import argparse
import json
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from typing import Any

import yaml

_HERE = Path(__file__).resolve().parent
if str(_HERE) not in sys.path:
    sys.path.insert(0, str(_HERE))

from check_screens import _chat, _data_url, re_strip_fence  # noqa: E402
from logo_refs import (  # noqa: E402
    DEFAULT_DB,
    DEFAULT_REFS,
    DEFAULT_RUBRIC,
    fetch_reference_image,
    load_references,
    load_seed_entities,
    sniff_image_mime,
)

MAX_PR_LOGOS = 100
GRADE_RETRIES = 2
LOGO_MAX_TOKENS = 512


def load_logo_rubric(path: Path = DEFAULT_RUBRIC) -> tuple[int, list[dict[str, Any]]]:
    """Load and validate logo_rubric.yaml → (min_similarity, criteria)."""
    doc = yaml.safe_load(path.read_text(encoding="utf-8"))
    if not isinstance(doc, dict):
        raise ValueError(f"{path}: expected a YAML mapping")
    min_sim = int(doc.get("min_similarity", 80))
    if not 1 <= min_sim <= 100:
        raise ValueError(f"{path}: min_similarity must be 1..100, got {min_sim}")
    criteria = list(doc.get("criteria") or [])
    if not criteria:
        raise ValueError(f"{path}: no criteria defined")
    total_max = 0
    seen: set[str] = set()
    for row in criteria:
        cid = str(row.get("id") or "").strip()
        if not cid or cid in seen:
            raise ValueError(f"{path}: invalid or duplicate criterion id {cid!r}")
        seen.add(cid)
        max_score = int(row.get("max_score", 0))
        if max_score <= 0:
            raise ValueError(f"{path}: criterion {cid!r} must have positive max_score")
        total_max += max_score
    if total_max != 100:
        raise ValueError(
            f"{path}: criterion max_score values must sum to 100, got {total_max}"
        )
    return min_sim, criteria


def build_logo_prompt(
    entity: dict[str, Any],
    criteria: list[dict[str, Any]],
    min_similarity: int,
) -> str:
    """Build side-by-side logo similarity grading prompt."""
    kind_label = "football club crest" if entity["kind"] == "club" else "football competition emblem"
    country = f" ({entity['country']})" if entity.get("country") else ""
    crit_lines = "\n".join(
        f"- {c['id']} (0-{int(c['max_score'])}): {c['prompt']}"
        for c in criteria
    )
    score_shape = ", ".join(f'"{c["id"]}":0' for c in criteria)
    return "\n\n".join(
        [
            "You are a strict visual QA grader comparing two football logos.",
            (
                f"Target entity: {entity['name']}{country} ({kind_label}, id={entity['id']}).\n"
                "Image 1 is the REAL reference logo.\n"
                "Image 2 is the CODE-DRAWN geometric vector candidate rendered by the game."
            ),
            (
                "Judge how faithfully Image 2 reproduces Image 1 across each weighted "
                "criterion below. Image 2 is built from geometric vector primitives "
                "(polygons/lines/labels), so clean vector stylisation is expected, "
                "but wrong colours, wrong shape, missing/wrong central emblem, generic "
                "placeholder shields, or garbled/misplaced text must be penalised."
            ),
            (
                "Reply with ONE JSON object only, no markdown, exact shape:\n"
                f'{{"scores":{{{score_shape}}},"broken_render":false,"reason":"<under 25 words>"}}'
            ),
            (
                f"Set broken_render to true ONLY if Image 2 is blank, severely clipped, "
                f"corrupted, or completely unrelated to Image 1. A passing logo must "
                f"score at least {min_similarity}/100."
            ),
            f"Criteria (sum of max scores = 100):\n{crit_lines}",
        ]
    )


def parse_logo_verdict(
    text: str,
    criteria: list[dict[str, Any]],
    min_similarity: int,
) -> dict[str, Any] | None:
    """Parse VLM JSON reply and compute authoritative total + pass in Python."""
    cleaned = text.strip()
    if cleaned.startswith("```"):
        cleaned = re_strip_fence(cleaned)
    start = cleaned.find("{")
    end = cleaned.rfind("}")
    if start < 0 or end <= start:
        return None
    try:
        obj = json.loads(cleaned[start : end + 1])
    except json.JSONDecodeError:
        return None
    if not isinstance(obj, dict):
        return None
    raw_scores = obj.get("scores")
    if not isinstance(raw_scores, dict):
        return None

    scores: dict[str, int] = {}
    total = 0
    for crit in criteria:
        cid = str(crit["id"])
        max_score = int(crit["max_score"])
        if cid not in raw_scores:
            return None
        try:
            val = int(round(float(raw_scores[cid])))
        except (TypeError, ValueError):
            return None
        clamped = max(0, min(max_score, val))
        scores[cid] = clamped
        total += clamped

    broken = bool(obj.get("broken_render", False))
    reason = str(obj.get("reason") or "").strip() or "n/a"
    passed = (total >= min_similarity) and (not broken)
    return {
        "scores": scores,
        "similarity_pct": total,
        "min_similarity": min_similarity,
        "broken_render": broken,
        "pass": passed,
        "reason": reason,
    }


def grade_logo(
    entity: dict[str, Any],
    candidate_path: Path,
    ref_url: str,
    criteria: list[dict[str, Any]],
    min_similarity: int,
    *,
    cache_dir: Path | None = None,
    dry_run: bool = False,
) -> dict[str, Any]:
    """Grade one rendered code-drawn logo PNG against its real reference URL."""
    key = f"{entity['kind']}:{entity['id']}"
    if not candidate_path.is_file():
        raise FileNotFoundError(f"{key}: missing rendered logo PNG at {candidate_path}")

    cand_bytes = candidate_path.read_bytes()
    cand_mime = sniff_image_mime(cand_bytes)
    if cand_mime is None:
        raise RuntimeError(f"{key}: candidate file is not a valid raster image: {candidate_path}")

    if dry_run:
        return {
            "scores": {str(c["id"]): int(c["max_score"]) for c in criteria},
            "similarity_pct": 100,
            "min_similarity": min_similarity,
            "broken_render": False,
            "pass": True,
            "reason": "dry-run",
            "reference_url": ref_url,
        }

    ref_bytes, ref_mime = fetch_reference_image(key, ref_url, cache_dir=cache_dir)
    ref_data_url = _data_url(ref_bytes, ref_mime)
    cand_data_url = _data_url(cand_bytes, cand_mime)
    prompt = build_logo_prompt(entity, criteria, min_similarity)

    base_messages: list[dict[str, Any]] = [
        {
            "role": "user",
            "content": [
                {"type": "text", "text": prompt},
                {"type": "image_url", "image_url": {"url": ref_data_url}},
                {"type": "image_url", "image_url": {"url": cand_data_url}},
            ],
        }
    ]
    messages = base_messages
    last_content = ""
    for attempt in range(GRADE_RETRIES):
        content = _chat(messages, max_tokens=LOGO_MAX_TOKENS)
        last_content = content
        verdict = parse_logo_verdict(content, criteria, min_similarity)
        if verdict is not None:
            verdict["reference_url"] = ref_url
            return verdict
        if attempt + 1 < GRADE_RETRIES:
            messages = base_messages + [
                {"role": "assistant", "content": last_content},
                {
                    "role": "user",
                    "content": (
                        "That reply was not valid JSON matching the required shape. "
                        "Reply with ONE valid JSON object only containing 'scores' "
                        "(all 5 numeric criteria), 'broken_render' (bool), and 'reason'."
                    ),
                },
            ]

    return {
        "scores": {},
        "similarity_pct": 0,
        "min_similarity": min_similarity,
        "broken_render": True,
        "pass": False,
        "reason": f"unparseable VLM verdict: {last_content[:200]}",
        "reference_url": ref_url,
    }


def _grade_one(
    key: str,
    entity: dict[str, Any],
    shots_dir: Path,
    refs: dict[str, str],
    criteria: list[dict[str, Any]],
    min_similarity: int,
    *,
    cache_dir: Path | None,
    dry_run: bool,
) -> dict[str, Any]:
    ref_url = refs.get(key)
    if not ref_url:
        return {
            "key": key,
            "name": entity["name"],
            "pass": False,
            "similarity_pct": 0,
            "error": (
                f"missing reference URL for {key} ({entity['name']}) in "
                "tools/ux_vlm/logo_references.yaml (Option B requires a real reference image)"
            ),
        }
    cand_path = shots_dir / f"{entity['kind']}__{entity['id']}.png"
    try:
        verdict = grade_logo(
            entity,
            cand_path,
            ref_url,
            criteria,
            min_similarity,
            cache_dir=cache_dir,
            dry_run=dry_run,
        )
        return {
            "key": key,
            "name": entity["name"],
            "candidate_path": str(cand_path),
            "error": None,
            **verdict,
        }
    except Exception as exc:  # noqa: BLE001
        return {
            "key": key,
            "name": entity["name"],
            "candidate_path": str(cand_path),
            "pass": False,
            "similarity_pct": 0,
            "error": str(exc),
        }


def run_logos(
    keys: list[str],
    *,
    shots_dir: Path,
    refs_path: Path = DEFAULT_REFS,
    rubric_path: Path = DEFAULT_RUBRIC,
    db_path: Path = DEFAULT_DB,
    min_similarity_override: int | None = None,
    cache_dir: Path | None = None,
    dry_run: bool = False,
    fail_file: Path | None = None,
    workers: int = 5,
) -> int:
    """Grade all requested `club:<id>` / `comp:<id>` keys. Return 0 on pass, 1 on fail."""
    min_sim, criteria = load_logo_rubric(rubric_path)
    if min_similarity_override is not None:
        min_sim = min_similarity_override
    refs = load_references(refs_path)
    clubs, comps = load_seed_entities(db_path)

    grade_targets: list[tuple[str, dict[str, Any]]] = []
    skipped_synthetic: list[str] = []
    unknown: list[str] = []
    for key in keys:
        if ":" not in key:
            unknown.append(key)
            continue
        kind, eid = key.split(":", 1)
        entity = clubs.get(eid) if kind == "club" else comps.get(eid) if kind == "comp" else None
        if entity is None:
            unknown.append(key)
            continue
        if entity.get("synthetic"):
            skipped_synthetic.append(f"{key} ({entity['name']})")
            continue
        grade_targets.append((key, entity))

    if unknown:
        print(
            f"ERROR: unknown logo ID(s) not in {db_path}: {', '.join(unknown)}",
            file=sys.stderr,
        )
        return 1

    if skipped_synthetic:
        print(
            f"Exempted {len(skipped_synthetic)} synthetic stub club(s) with no real-world logo."
        )

    if not grade_targets:
        print("No real-world logos to grade — logo-vlm no-op.")
        return 0

    if len(grade_targets) > MAX_PR_LOGOS:
        print(
            f"ERROR: {len(grade_targets)} logos exceeds max {MAX_PR_LOGOS} per PR; "
            "split the PR into smaller league/nation batches.",
            file=sys.stderr,
        )
        return 1

    failures: list[dict[str, Any]] = []
    results_all: list[dict[str, Any]] = []
    pool_workers = max(1, min(workers, len(grade_targets)))
    with ThreadPoolExecutor(max_workers=pool_workers) as pool:
        futures = [
            pool.submit(
                _grade_one,
                key,
                entity,
                shots_dir,
                refs,
                criteria,
                min_sim,
                cache_dir=cache_dir,
                dry_run=dry_run,
            )
            for key, entity in grade_targets
        ]
        for fut in as_completed(futures):
            row = fut.result()
            results_all.append(row)
            key = row["key"]
            name = row["name"]
            if row.get("error"):
                print(f"FAIL {key} ({name}): {row['error']}", file=sys.stderr)
                failures.append(row)
                continue
            status = "PASS" if row["pass"] else "FAIL"
            score = row["similarity_pct"]
            parts = " ".join(
                f"{k}={v}" for k, v in (row.get("scores") or {}).items()
            )
            print(
                f"{status} {key} ({name}): {score}% (min {min_sim}%) "
                f"[{parts}] — {row.get('reason', '')}"
            )
            if not row["pass"]:
                failures.append(row)

    if fail_file is not None:
        fail_file.parent.mkdir(parents=True, exist_ok=True)
        fail_file.write_text(json.dumps(failures, indent=2) + "\n", encoding="utf-8")

    if failures:
        print(
            f"\nlogo-vlm failed: {len(failures)}/{len(grade_targets)} logo(s) below "
            f"{min_sim}% similarity or missing reference/render.",
            file=sys.stderr,
        )
        return 1

    print(
        f"logo-vlm passed: {len(grade_targets)}/{len(grade_targets)} logo(s) "
        f">= {min_sim}% similar to real reference."
    )
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--ids",
        required=True,
        help="Comma-separated list of `club:<id>` / `comp:<id>` targets",
    )
    parser.add_argument(
        "--shots-dir",
        type=Path,
        default=Path("shots/logo_vlm"),
        help="Directory containing <kind>__<id>.png rendered by Godot",
    )
    parser.add_argument("--refs", type=Path, default=DEFAULT_REFS)
    parser.add_argument("--rubric", type=Path, default=DEFAULT_RUBRIC)
    parser.add_argument("--db", type=Path, default=DEFAULT_DB)
    parser.add_argument("--min-similarity", type=int, default=None)
    parser.add_argument(
        "--cache-dir",
        type=Path,
        default=Path(".logo_vlm_cache"),
        help="Cache directory for downloaded reference images",
    )
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--fail-file", type=Path)
    parser.add_argument("--workers", type=int, default=5)
    args = parser.parse_args()

    keys = [k.strip() for k in args.ids.split(",") if k.strip()]
    started = time.monotonic()
    code = run_logos(
        keys,
        shots_dir=args.shots_dir,
        refs_path=args.refs,
        rubric_path=args.rubric,
        db_path=args.db,
        min_similarity_override=args.min_similarity,
        cache_dir=args.cache_dir,
        dry_run=args.dry_run,
        fail_file=args.fail_file,
        workers=args.workers,
    )
    print(f"Elapsed: {time.monotonic() - started:.1f}s for {len(keys)} logo(s)")
    return code


if __name__ == "__main__":
    raise SystemExit(main())
