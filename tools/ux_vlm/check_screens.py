#!/usr/bin/env python3
"""Grade UI screenshots against UX visual rubrics via Cheaper Inference vision.

Modes:
  --mode items     Grade explicit {screen_id, image_url|image_path} list
  --mode catalogue Grade every catalogue baseline_url (local/dev)
  --mode live      Grade shots_dir/<screen_id>.png for every catalogue id (tier-2)

Env:
  CHEAPER_INFERENCE_API_KEY   (or CHEAPERINFERENCE_API_KEY)
  CHEAPER_INFERENCE_BASE_URL  default https://api.cheaperinference.com/v1
  CHEAPER_INFERENCE_MODEL     default qwen3.5-flash
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import re
import ssl
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from typing import Any

_HERE = Path(__file__).resolve().parent
if str(_HERE) not in sys.path:
    sys.path.insert(0, str(_HERE))

from catalogue import (  # noqa: E402
    DEFAULT_RUBRICS,
    DEFAULT_SCREENS,
    cta_labels,
    cta_requirement,
    cta_side,
    label_seen,
    load_catalogue,
    screen_by_id,
)


def _ssl_context() -> ssl.SSLContext:
    try:
        import certifi

        return ssl.create_default_context(cafile=certifi.where())
    except Exception:  # noqa: BLE001 — fall back to system CAs
        return ssl.create_default_context()

DEFAULT_BASE_URL = "https://api.cheaperinference.com/v1"
DEFAULT_MODEL = "qwen3.5-flash"
# Raised with the expanded catalogue (every player-facing surface). Shared-path
# PRs grade the full set, so the cap must be ≥ len(screens).
MAX_PR_IMAGES = 37
# Seven rubric rows with short reasons fit under 400; busy screens (match-hud)
# still truncate there and fall through to "unparseable verdict", so the cap
# carries the extra `density` row (DR-20261202-02) with headroom.
DEFAULT_MAX_TOKENS = 1280
GRADE_RETRIES = 2


def _api_key() -> str:
    key = (
        os.environ.get("CHEAPER_INFERENCE_API_KEY")
        or os.environ.get("CHEAPERINFERENCE_API_KEY")
        or ""
    ).strip()
    if not key:
        raise SystemExit(
            "Missing CHEAPER_INFERENCE_API_KEY (or CHEAPERINFERENCE_API_KEY)."
        )
    return key


def _base_url() -> str:
    return (
        os.environ.get("CHEAPER_INFERENCE_BASE_URL") or DEFAULT_BASE_URL
    ).rstrip("/")


def _model() -> str:
    return os.environ.get("CHEAPER_INFERENCE_MODEL") or DEFAULT_MODEL


def _download(url: str, timeout: float = 20.0) -> tuple[bytes, str]:
    req = urllib.request.Request(url, headers={"User-Agent": "footballsim-ux-vlm"})
    with urllib.request.urlopen(req, timeout=timeout, context=_ssl_context()) as resp:
        data = resp.read()
        ctype = (resp.headers.get("Content-Type") or "image/png").split(";")[0]
    if not data:
        raise RuntimeError(f"empty image at {url}")
    return data, ctype


def _data_url(data: bytes, ctype: str) -> str:
    b64 = base64.standard_b64encode(data).decode("ascii")
    return f"data:{ctype};base64,{b64}"


def re_strip_fence(text: str) -> str:
    lines = text.strip().splitlines()
    if lines and lines[0].startswith("```"):
        lines = lines[1:]
    if lines and lines[-1].startswith("```"):
        lines = lines[:-1]
    return "\n".join(lines).strip()


def _chat(
    messages: list[dict[str, Any]],
    timeout: float = 90.0,
    *,
    max_tokens: int = DEFAULT_MAX_TOKENS,
) -> str:
    payload: dict[str, Any] = {
        "model": _model(),
        "messages": messages,
        "temperature": 0,
        "max_tokens": max_tokens,
        # Thinking / reasoning off for Flash-class graders.
        "reasoning": {"effort": "none"},
        "enable_thinking": False,
    }
    body = json.dumps(payload).encode("utf-8")
    headers = {
        "Authorization": f"Bearer {_api_key()}",
        "Content-Type": "application/json",
        "User-Agent": "footballsim-ux-vlm",
    }

    def _post(data: bytes) -> dict[str, Any]:
        req = urllib.request.Request(
            f"{_base_url()}/chat/completions",
            data=data,
            headers=headers,
            method="POST",
        )
        with urllib.request.urlopen(
            req, timeout=timeout, context=_ssl_context()
        ) as resp:
            return json.loads(resp.read().decode("utf-8"))

    attempts = 3
    raw: dict[str, Any] | None = None
    last_err: BaseException | None = None
    for attempt in range(attempts):
        try:
            raw = _post(body)
            break
        except urllib.error.HTTPError as exc:
            detail = exc.read().decode("utf-8", errors="replace")
            if exc.code == 400 and (
                "reasoning" in detail
                or "thinking" in detail
                or "enable_thinking" in detail
            ):
                payload.pop("reasoning", None)
                payload.pop("enable_thinking", None)
                body = json.dumps(payload).encode("utf-8")
                raw = _post(body)
                break
            raise RuntimeError(f"VLM HTTP {exc.code}: {detail}") from exc
        except (TimeoutError, urllib.error.URLError, OSError) as exc:
            last_err = exc
            if attempt + 1 >= attempts:
                raise RuntimeError(
                    f"VLM transport failed after {attempts} attempts: {exc}"
                ) from exc
            time.sleep(1.5 * (attempt + 1))
    if raw is None:
        raise RuntimeError(f"VLM transport failed: {last_err}")

    choices = raw.get("choices") or []
    if not choices:
        raise RuntimeError(f"VLM empty choices: {raw!r}")
    message = choices[0].get("message") or {}
    content = message.get("content") or ""
    if isinstance(content, list):
        content = "".join(
            part.get("text", "") if isinstance(part, dict) else str(part)
            for part in content
        )
    return str(content).strip()


def _verdict_of(obj: Any) -> tuple[bool, str] | None:
    """One verdict object → (pass, reason), or None when it is not a verdict."""
    if not isinstance(obj, dict):
        return None
    if "pass" not in obj and "passed" not in obj:
        return None
    passed = bool(obj.get("pass", obj.get("passed", False)))
    reason = str(obj.get("reason") or obj.get("explanation") or "").strip()
    return passed, reason or ("pass" if passed else "fail")


def _aggregate(results: list[Any]) -> tuple[bool, str]:
    """A results array passes only when every row passes."""
    verdicts = [v for v in (_verdict_of(row) for row in results) if v is not None]
    if not verdicts:
        return False, "unparseable verdict: empty results"
    failed = [reason for passed, reason in verdicts if not passed]
    if failed:
        return False, failed[0]
    return True, verdicts[0][1]


def _parse_verdict(text: str) -> tuple[bool, str]:
    cleaned = text.strip()
    if cleaned.startswith("```"):
        cleaned = re_strip_fence(cleaned)
    for opener, closer in (("{", "}"), ("[", "]")):
        start = cleaned.find(opener)
        end = cleaned.rfind(closer)
        if start < 0 or end <= start:
            continue
        try:
            parsed = json.loads(cleaned[start : end + 1])
        except json.JSONDecodeError:
            continue
        if isinstance(parsed, list):
            return _aggregate(parsed)
        if isinstance(parsed, dict):
            if isinstance(parsed.get("results"), list):
                return _aggregate(parsed["results"])
            verdict = _verdict_of(parsed)
            if verdict is not None:
                return verdict
            for value in parsed.values():
                if isinstance(value, list):
                    return _aggregate(value)
    upper = cleaned.upper()
    if upper.startswith("PASS") or "\nPASS" in upper:
        return True, cleaned[:240]
    if upper.startswith("FAIL") or "\nFAIL" in upper:
        return False, cleaned[:240]
    return False, f"unparseable verdict: {cleaned[:240]}"


def _salvage_row_dicts(text: str) -> list[dict[str, Any]]:
    """Recover complete rubric-row objects from a malformed grader reply.

    A model can splice one broken object into the results array; the complete
    rows around it still carry real verdicts. Rubrics with no recovered row
    stay fail-closed through the normal missing-row path.
    """
    decoder = json.JSONDecoder()
    rows: list[dict[str, Any]] = []
    index = 0
    while True:
        start = text.find("{", index)
        if start < 0:
            break
        try:
            value, end = decoder.raw_decode(text, start)
        except json.JSONDecodeError:
            index = start + 1
            continue
        index = end
        if isinstance(value, dict) and "rubric_id" in value:
            rows.append(value)
    return rows


def _results_from_rows(
    rubrics: list[dict[str, Any]],
    rows: list[Any],
    top: dict[str, Any],
) -> list[dict[str, Any]]:
    by_id = {str(r.get("rubric_id")): r for r in rows if isinstance(r, dict)}
    results: list[dict[str, Any]] = []
    for rubric in rubrics:
        rid = str(rubric["id"])
        row = by_id.get(rid)
        if not row:
            results.append(
                {
                    "rubric_id": rid,
                    "pass": False,
                    "reason": "missing rubric result from model",
                }
            )
            continue
        results.append(
            {
                "rubric_id": rid,
                "pass": bool(row.get("pass", row.get("passed", False))),
                "reason": str(row.get("reason") or "").strip() or "n/a",
            }
        )
        if rid == "cta":
            label = row.get("cta_label")
            if label is None:
                label = top.get("cta_label")
            side = row.get("cta_side") or top.get("cta_side")
            if label is not None:
                results[-1]["cta_label"] = str(label).strip()
            if side is not None:
                results[-1]["cta_side"] = str(side).strip().lower()
    return results


_CTA_REPORT = (
    'Inside the cta row object ONLY, add two keys next to "pass" and "reason": '
    '"cta_label" is the exact label text of the primary action you can read '
    '(empty string if none), and "cta_side" is "left", "center", or "right" '
    "for where that control sits. Do not add extra result rows or change any "
    "rubric_id."
)


def build_prompt(
    rubrics: list[dict[str, Any]], screen: dict[str, Any] | None = None
) -> str:
    """Grader prompt: shared rubrics plus this screen's required primary CTA."""
    rubric_block = "\n".join(f"- {r['id']}: {r['prompt']}" for r in rubrics)
    parts = [
        "You are a strict UI visual QA grader for a football simulation game.",
        "Judge ONLY what is visible in the screenshot against each rubric.",
        "Reply with ONE JSON object only, no markdown, shape:",
        '{"results":[{"rubric_id":"...","pass":true,"reason":"..."}, ...]}',
        "Include every rubric id below. Be conservative: fail on clear defects.",
        "Keep each reason under 20 words so the JSON stays complete.",
    ]
    if screen is not None:
        parts.append(f"Screen requirement:\n{cta_requirement(screen)}")
        kind = str(screen.get("kind") or "").strip().lower()
        if cta_labels(screen) or kind == "browse":
            parts.append(_CTA_REPORT)
    parts.append(f"Rubrics:\n{rubric_block}")
    return "\n\n".join(parts)


def _reason_affirms_label(labels: list[str], reason: str) -> bool:
    """True when free text says the button reads/says a required label."""
    for label in labels:
        escaped = re.escape(label)
        if re.search(
            rf"(?:reads?|says|labelled|labeled)\s+['\"]?{escaped}['\"]?",
            reason,
            re.I,
        ):
            return True
        if re.search(
            rf"['\"]?{escaped}['\"]?\s+is\s+present",
            reason,
            re.I,
        ):
            return True
    return False


def enforce_cta(
    screen: dict[str, Any] | None, results: list[dict[str, Any]]
) -> list[dict[str, Any]]:
    """Fail the cta rubric when the grader never read the screen's named door.

    The prompt asks for the label; this makes the requirement hard rather than
    trusting a model that is happy to call any door "the obvious primary".
    When the model returns pass=false but still names the required door in
    cta_label or affirms it in the reason text, trust that read — models often
    contradict themselves while describing the correct button.
    """
    labels = cta_labels(screen or {})
    if not labels:
        return results
    side = cta_side(screen or {})
    wanted = " or ".join(f"'{label}'" for label in labels)
    out: list[dict[str, Any]] = []
    for result in results:
        if result.get("rubric_id") != "cta":
            out.append(result)
            continue
        read = str(result.get("cta_label") or "").strip()
        reason = str(result.get("reason") or "")
        probe = read or reason
        label_ok = any(label_seen(label, probe) for label in labels)
        seen_side = str(result.get("cta_side") or "").strip().lower()
        side_ok = not side or not seen_side or seen_side == side
        if result.get("pass"):
            if not label_ok:
                failed = dict(result)
                failed["pass"] = False
                failed["reason"] = (
                    f"required primary CTA {wanted} is not readable "
                    f"(grader read: {read or 'nothing'})"
                )
                out.append(failed)
                continue
            if not side_ok:
                failed = dict(result)
                failed["pass"] = False
                failed["reason"] = (
                    f"required primary CTA {wanted} must sit on the {side}; "
                    f"the grader placed it on the {seen_side}"
                )
                out.append(failed)
                continue
            out.append(result)
            continue
        affirmed = (bool(read) and label_ok) or _reason_affirms_label(labels, reason)
        if affirmed and side_ok:
            salvaged = dict(result)
            salvaged["pass"] = True
            salvaged["reason"] = (
                f"grader affirmed {wanted}; ignoring contradictory fail reason"
            )
            out.append(salvaged)
            continue
        out.append(result)
    return out


def grade_image(
    image_url: str,
    rubrics: list[dict[str, Any]],
    *,
    screen: dict[str, Any] | None = None,
    dry_run: bool = False,
) -> list[dict[str, Any]]:
    results: list[dict[str, Any]] = []
    if dry_run:
        for rubric in rubrics:
            results.append(
                {"rubric_id": rubric["id"], "pass": True, "reason": "dry-run"}
            )
        return results

    # Prefer HTTPS URLs (wiki raw) so the provider fetches the image — faster
    # and stays under the request body size cap. Fall back to data URLs for
    # local file paths.
    if image_url.startswith("https://") or image_url.startswith("http://"):
        vision_url = image_url
    else:
        path = Path(image_url)
        data = path.read_bytes()
        suffix = path.suffix.lower()
        ctype = {
            ".jpg": "image/jpeg",
            ".jpeg": "image/jpeg",
            ".webp": "image/webp",
            ".gif": "image/gif",
        }.get(suffix, "image/png")
        vision_url = _data_url(data, ctype)
    prompt = build_prompt(rubrics, screen)
    base_messages = [
        {
            "role": "user",
            "content": [
                {"type": "text", "text": prompt},
                {"type": "image_url", "image_url": {"url": vision_url}},
            ],
        }
    ]
    messages = base_messages
    last_content = ""
    best_complete: list[dict[str, Any]] | None = None
    for attempt in range(GRADE_RETRIES):
        content = _chat(messages)
        last_content = content
        cleaned = content.strip()
        if cleaned.startswith("```"):
            cleaned = re_strip_fence(cleaned)
        try:
            start = cleaned.find("{")
            end = cleaned.rfind("}")
            obj = json.loads(cleaned[start : end + 1])
            rows = obj.get("results") or []
            results = enforce_cta(screen, _results_from_rows(rubrics, rows, obj))
            incomplete = any(
                r["reason"] == "missing rubric result from model" for r in results
            )
            failed = [str(r["rubric_id"]) for r in results if not r["pass"]]
            if not incomplete:
                best_complete = results
            if (not incomplete and not failed) or attempt + 1 >= GRADE_RETRIES:
                if incomplete and best_complete is not None:
                    return best_complete
                return results
            if incomplete:
                feedback = (
                    "That reply omitted one or more rubric results. Reply "
                    "again with ONE valid JSON object only: one results row "
                    "per rubric_id, cta_label and cta_side inside the cta "
                    "row, no extra rows."
                )
            else:
                feedback = (
                    "These rubric rows failed: "
                    + ", ".join(failed)
                    + ". Re-inspect the screenshot for those rows, then reply "
                    "again with ONE valid JSON object only containing a results "
                    "row for EVERY rubric_id ("
                    + ", ".join(str(r["id"]) for r in rubrics)
                    + "), with cta_label and cta_side inside the cta row and "
                    "no extra rows."
                )
                if "cta" in failed and screen is not None:
                    feedback += "\n\n" + cta_requirement(screen)
            messages = base_messages + [
                {"role": "assistant", "content": last_content},
                {"role": "user", "content": feedback},
            ]
            continue
        except (json.JSONDecodeError, ValueError, TypeError, IndexError):
            salvaged = _salvage_row_dicts(cleaned)
            if salvaged:
                seen = {str(r.get("rubric_id")) for r in salvaged}
                complete = all(str(r["id"]) in seen for r in rubrics)
                if complete or attempt + 1 >= GRADE_RETRIES:
                    return enforce_cta(
                        screen, _results_from_rows(rubrics, salvaged, {})
                    )
            # Truncated/malformed JSON (token cap or model slip) — retry once
            # with corrective feedback before FAIL-closed. A bare repeat at
            # temperature 0 tends to reproduce the same malformed reply.
            if attempt + 1 < GRADE_RETRIES:
                messages = base_messages + [
                    {"role": "assistant", "content": last_content},
                    {
                        "role": "user",
                        "content": (
                            "That reply was not valid JSON for the required "
                            "shape. Reply again with ONE valid JSON object only: "
                            "one results row per rubric_id, cta_label and "
                            "cta_side inside the cta row, no extra rows."
                        ),
                    },
                ]
                continue
    results = []
    passed, reason = _parse_verdict(last_content)
    for rubric in rubrics:
        results.append(
            {"rubric_id": rubric["id"], "pass": passed, "reason": reason}
        )
    return enforce_cta(screen, results)


def _item_image(item: dict[str, str]) -> str:
    """Prefer a local capture path; fall back to image_url."""
    path = str(item.get("image_path") or "").strip()
    if path:
        return path
    return str(item.get("image_url") or "")


def _grade_one(
    item: dict[str, str],
    rubrics: list[dict[str, Any]],
    screens: list[dict[str, Any]],
    *,
    dry_run: bool,
) -> dict[str, Any]:
    sid = item["screen_id"]
    url = _item_image(item)
    screen = screen_by_id(screens, sid)
    try:
        results = grade_image(url, rubrics, screen=screen, dry_run=dry_run)
        return {
            "screen_id": sid,
            "image_url": url,
            "scripts": list((screen or {}).get("scripts") or []),
            "results": results,
            "error": None,
        }
    except Exception as exc:  # noqa: BLE001 — surface to CI
        return {
            "screen_id": sid,
            "image_url": url,
            "scripts": list((screen or {}).get("scripts") or []),
            "results": [],
            "error": str(exc),
        }


def run_items(
    items: list[dict[str, str]],
    rubrics: list[dict[str, Any]],
    screens: list[dict[str, Any]],
    *,
    dry_run: bool = False,
    fail_file: Path | None = None,
    workers: int = 5,
) -> int:
    if len(items) > MAX_PR_IMAGES:
        print(
            f"ERROR: {len(items)} images exceeds max {MAX_PR_IMAGES}; split the PR.",
            file=sys.stderr,
        )
        return 1

    failures: list[dict[str, Any]] = []
    workers = max(1, min(workers, len(items) or 1))
    with ThreadPoolExecutor(max_workers=workers) as pool:
        futures = [
            pool.submit(_grade_one, item, rubrics, screens, dry_run=dry_run)
            for item in items
        ]
        for fut in as_completed(futures):
            row = fut.result()
            sid = row["screen_id"]
            print(f"== grading {sid} ==")
            print(f"   image: {row['image_url']}")
            if row["error"]:
                print(f"FAIL {sid}: grader error: {row['error']}", file=sys.stderr)
                failures.append(
                    {
                        "screen_id": sid,
                        "scripts": row["scripts"],
                        "error": row["error"],
                    }
                )
                continue
            screen_failed = False
            for result in row["results"]:
                status = "PASS" if result["pass"] else "FAIL"
                print(f"   {status} {result['rubric_id']}: {result['reason']}")
                if not result["pass"]:
                    screen_failed = True
            if screen_failed:
                failures.append(
                    {
                        "screen_id": sid,
                        "scripts": row["scripts"],
                        "results": row["results"],
                    }
                )

    if fail_file is not None:
        fail_file.write_text(json.dumps(failures, indent=2) + "\n", encoding="utf-8")

    if failures:
        print("\nFailed screens:", file=sys.stderr)
        for fail in failures:
            sid = fail["screen_id"]
            scripts = ", ".join(fail.get("scripts") or []) or "(no scripts)"
            print(f"  - {sid} ← {scripts}", file=sys.stderr)
        return 1

    print("All screens passed.")
    return 0


def live_items(screens: list[dict[str, Any]], shots_dir: Path) -> list[dict[str, str]]:
    """Build grade items from shots_dir/<screen_id>.png for every catalogue id."""
    items: list[dict[str, str]] = []
    missing: list[str] = []
    for screen in screens:
        sid = str(screen["id"])
        path = shots_dir / f"{sid}.png"
        if not path.is_file():
            missing.append(sid)
            continue
        items.append(
            {
                "screen_id": sid,
                "image_url": str(path),
                "image_path": str(path),
            }
        )
    if missing:
        raise FileNotFoundError(
            "live mode missing capture PNG(s) under "
            f"{shots_dir}: {', '.join(missing)}"
        )
    return items


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--mode",
        choices=("items", "catalogue", "live"),
        default="items",
        help="items: --items-json; catalogue: baseline_url; live: --shots-dir PNGs",
    )
    parser.add_argument(
        "--items-json",
        help='JSON list of {"screen_id","image_url"} (or path / @path)',
    )
    parser.add_argument(
        "--shots-dir",
        type=Path,
        default=Path("shots/ux_vlm"),
        help="Directory of <screen_id>.png for --mode live",
    )
    parser.add_argument("--rubrics", type=Path, default=DEFAULT_RUBRICS)
    parser.add_argument("--screens", type=Path, default=DEFAULT_SCREENS)
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Skip VLM calls; treat rubrics as pass (wiring test)",
    )
    parser.add_argument(
        "--fail-file",
        type=Path,
        help="Write JSON failure report (screen ids + scripts)",
    )
    args = parser.parse_args()

    rubrics, screens, _shared, support = load_catalogue(args.rubrics, args.screens)
    from catalogue import assert_catalogue_complete  # local import keeps patch surface small

    try:
        assert_catalogue_complete(screens, support)
    except ValueError as exc:
        print(f"ERROR: catalogue incomplete\n{exc}", file=sys.stderr)
        return 1

    if args.mode == "catalogue":
        items = [
            {"screen_id": str(s["id"]), "image_url": str(s["baseline_url"])}
            for s in screens
        ]
    elif args.mode == "live":
        try:
            items = live_items(screens, args.shots_dir)
        except FileNotFoundError as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            return 1
    else:
        if not args.items_json:
            print("--items-json required for --mode items", file=sys.stderr)
            return 2
        raw = args.items_json
        path_candidate = Path(raw[1:] if raw.startswith("@") else raw)
        if raw.startswith("@") or (path_candidate.exists() and not raw.strip().startswith("[")):
            payload = json.loads(path_candidate.read_text(encoding="utf-8"))
        else:
            payload = json.loads(raw)
        if not isinstance(payload, list):
            print("--items-json must be a JSON list", file=sys.stderr)
            return 2
        items = []
        for entry in payload:
            row = {
                "screen_id": str(entry["screen_id"]),
                "image_url": str(entry.get("image_url") or entry.get("image_path") or ""),
            }
            if entry.get("image_path"):
                row["image_path"] = str(entry["image_path"])
            items.append(row)

    started = time.monotonic()
    code = run_items(
        items,
        rubrics,
        screens,
        dry_run=args.dry_run,
        fail_file=args.fail_file,
    )
    elapsed = time.monotonic() - started
    print(f"Elapsed: {elapsed:.1f}s for {len(items)} image(s)")
    return code


if __name__ == "__main__":
    raise SystemExit(main())
