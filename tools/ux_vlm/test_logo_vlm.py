#!/usr/bin/env python3
"""Unit tests for the logo-vlm side-by-side similarity gate."""

from __future__ import annotations

import json
import sys
import tempfile
from pathlib import Path

_HERE = Path(__file__).resolve().parent
if str(_HERE) not in sys.path:
    sys.path.insert(0, str(_HERE))

import check_logos as cl  # noqa: E402
from catalogue import (  # noqa: E402
    assert_catalogue_complete,
    load_catalogue,
    unmapped_changed_paths,
)
from logo_gate import affected_logo_keys, is_logo_gate_path, is_logo_recipe_path  # noqa: E402
from logo_refs import (  # noqa: E402
    is_synthetic_club,
    load_references,
    load_seed_entities,
    sniff_image_mime,
)


def _assert(cond: bool, msg: str) -> None:
    if not cond:
        raise AssertionError(msg)


PNG_BYTES = b"\x89PNG\r\n\x1a\n" + b"\x00" * 32


def _check_rubric() -> tuple[int, list[dict]]:
    min_sim, criteria = cl.load_logo_rubric()
    _assert(min_sim == 80, f"expected min_similarity=80, got {min_sim}")
    _assert(len(criteria) == 5, f"expected 5 criteria, got {len(criteria)}")
    _assert(sum(int(c["max_score"]) for c in criteria) == 100, "criteria must sum to 100")
    return min_sim, criteria


def _check_references_and_seed() -> None:
    clubs, comps = load_seed_entities()
    _assert(len(clubs) == 2387, f"expected 2387 clubs, got {len(clubs)}")
    _assert(len(comps) == 109, f"expected 109 competitions, got {len(comps)}")

    synthetic = [c for c in clubs.values() if c["synthetic"]]
    _assert(len(synthetic) == 482, f"expected 482 synthetic stubs, got {len(synthetic)}")
    _assert(all(c["stub"] == 1 for c in synthetic), "all synthetic clubs must be stub=1")
    _assert(not is_synthetic_club("ENG-ARS1", 0), "Arsenal is not synthetic")
    _assert(not is_synthetic_club("GER-ETI1", 1), "SV Eintracht Trier 05 is not synthetic")
    _assert(not is_synthetic_club("LUX-D01", 1), "Differdange 03 is not synthetic")
    _assert(is_synthetic_club("SUI-SUIR11", 1), "SUI-SUIR11 is synthetic")
    _assert(not is_synthetic_club("SUI-SUIR11", 0), "non-stub is never synthetic")

    refs = load_references()
    _assert("club:ENG-ARS1" in refs, "Arsenal reference must be present")
    _assert("club:ENG-MUN1" in refs, "Man Utd reference must be present")
    for key, url in refs.items():
        kind, eid = key.split(":", 1)
        _assert(url.startswith("https://"), f"{key} must use https://")
        if kind == "club":
            _assert(eid in clubs, f"referenced club {eid} missing from seed DB")
        else:
            _assert(eid in comps, f"referenced comp {eid} missing from seed DB")


def _check_mime_sniffing() -> None:
    _assert(sniff_image_mime(PNG_BYTES) == "image/png", "PNG magic")
    _assert(sniff_image_mime(b"\xff\xd8\xff\xe0abc") == "image/jpeg", "JPEG magic")
    _assert(sniff_image_mime(b"RIFF\x00\x00\x00\x00WEBPxyz") == "image/webp", "WEBP magic")
    _assert(sniff_image_mime(b"<html>404</html>") is None, "HTML rejected")
    _assert(sniff_image_mime(b"<svg></svg>") is None, "SVG rejected")


def _check_verdict_parsing(min_sim: int, criteria: list[dict]) -> None:
    raw_pass = json.dumps(
        {
            "scores": {"silhouette": 18, "palette": 23, "layout": 17, "motif": 20, "text": 8},
            "broken_render": False,
            "reason": "Faithful shield, colours, and cannon.",
        }
    )
    verdict = cl.parse_logo_verdict(raw_pass, criteria, min_sim)
    _assert(verdict is not None, "valid JSON must parse")
    _assert(verdict["similarity_pct"] == 86, f"expected 86, got {verdict}")
    _assert(verdict["pass"] is True, "86 >= 80 must pass")

    raw_fail = json.dumps(
        {
            "scores": {"silhouette": 15, "palette": 20, "layout": 15, "motif": 15, "text": 10},
            "broken_render": False,
            "reason": "Missing iconic crest motif.",
        }
    )
    verdict_fail = cl.parse_logo_verdict(raw_fail, criteria, min_sim)
    _assert(verdict_fail is not None and verdict_fail["similarity_pct"] == 75, str(verdict_fail))
    _assert(verdict_fail["pass"] is False, "75 < 80 must fail")

    raw_broken = json.dumps(
        {
            "scores": {"silhouette": 20, "palette": 25, "layout": 20, "motif": 25, "text": 10},
            "broken_render": True,
            "reason": "Severely clipped render.",
        }
    )
    verdict_broken = cl.parse_logo_verdict(raw_broken, criteria, min_sim)
    _assert(verdict_broken is not None and verdict_broken["pass"] is False, "broken_render fails")

    # Clamping out-of-range criterion scores prevents inflated totals.
    raw_inflated = json.dumps(
        {
            "scores": {"silhouette": 999, "palette": 0, "layout": 0, "motif": 0, "text": 0},
            "broken_render": False,
            "reason": "Inflated silhouette only.",
        }
    )
    verdict_clamped = cl.parse_logo_verdict(raw_inflated, criteria, min_sim)
    _assert(
        verdict_clamped is not None
        and verdict_clamped["scores"]["silhouette"] == 20
        and verdict_clamped["similarity_pct"] == 20
        and verdict_clamped["pass"] is False,
        f"must clamp scores to criterion max: {verdict_clamped}",
    )

    fenced = f"```json\n{raw_pass}\n```"
    _assert(cl.parse_logo_verdict(fenced, criteria, min_sim)["pass"] is True, "fenced JSON parses")
    _assert(cl.parse_logo_verdict("not json", criteria, min_sim) is None, "garbage returns None")


def _check_grade_retry_and_fail_closed(min_sim: int, criteria: list[dict]) -> None:
    tmp = Path(tempfile.mkdtemp())
    cand = tmp / "club__ENG-ARS1.png"
    cand.write_bytes(PNG_BYTES)
    entity = {"id": "ENG-ARS1", "kind": "club", "name": "Arsenal", "country": "ENG"}

    orig_fetch = cl.fetch_reference_image
    orig_chat = cl._chat
    calls = {"n": 0}
    try:
        cl.fetch_reference_image = lambda key, url, cache_dir=None: (PNG_BYTES, "image/png")

        def flaky_chat(messages, max_tokens=512):
            calls["n"] += 1
            if calls["n"] == 1:
                return '{"scores": {"silhouette": 18'
            return json.dumps(
                {
                    "scores": {"silhouette": 18, "palette": 22, "layout": 18, "motif": 20, "text": 8},
                    "broken_render": False,
                    "reason": "Matches real Arsenal crest.",
                }
            )

        cl._chat = flaky_chat
        res = cl.grade_logo(
            entity, cand, "https://example.com/ars.png", criteria, min_sim
        )
        _assert(calls["n"] == 2, f"expected 1 retry, got {calls['n']}")
        _assert(res["pass"] is True and res["similarity_pct"] == 86, str(res))

        # Fail closed when reference URL is missing in run_logos (Option B).
        code = cl.run_logos(
            ["club:ENG-LIV1"],
            shots_dir=tmp,
            dry_run=True,
        )
        _assert(code == 1, "missing reference URL must fail closed")

        # Synthetic stub is exempted even without a reference URL.
        code_synth = cl.run_logos(
            ["club:SUI-SUIR11"],
            shots_dir=tmp,
            dry_run=True,
        )
        _assert(code_synth == 0, "synthetic stub club must be exempted")
    finally:
        cl.fetch_reference_image = orig_fetch
        cl._chat = orig_chat


def _check_gate_mapping() -> None:
    _assert(is_logo_recipe_path("scripts/ui/logos/club_logos_eng_samples.gd"), "sample recipe")
    _assert(is_logo_recipe_path("scripts/ui/logos/clubs/eng_pl.gd.uid"), "nested club uid")
    _assert(not is_logo_recipe_path("scripts/ui/logos/logo_registry.gd"), "registry is infra")
    _assert(not is_logo_recipe_path("scripts/ui/logos/logo_fallback.gd"), "fallback is infra")
    _assert(is_logo_gate_path("scripts/ui/vector_logo.gd"), "renderer triggers logo-vlm")
    _assert(not is_logo_gate_path("scripts/ui/menu_screen.gd"), "unrelated UI ignored")

    hits = affected_logo_keys(["scripts/ui/logos/club_logos_eng_samples.gd"])
    _assert(
        hits == ["club:ENG-ARS1", "club:ENG-MUN1"],
        f"expected Arsenal + Man Utd, got {hits}",
    )

    renderer_hits = affected_logo_keys(["scripts/ui/vector_logo.gd"])
    _assert(
        "club:ENG-ARS1" in renderer_hits and "club:ENG-MUN1" in renderer_hits,
        f"renderer diff must check referenced logos, got {renderer_hits}",
    )

    none = affected_logo_keys(["scripts/sim/match.gd"])
    _assert(none == [], f"non-logo diff must be empty, got {none}")

    # Catalogue completeness must cover nested scripts/ui/logos/** files.
    _, screens, shared, support = load_catalogue()
    assert_catalogue_complete(screens, support)
    _assert(
        unmapped_changed_paths(
            ["scripts/ui/logos/clubs/eng_pl.gd", "scripts/ui/logos/competitions/uefa.gd"],
            screens,
            shared,
            support,
        )
        == [],
        "nested logo recipe files must be covered by screens.yaml support_paths glob",
    )


def main() -> int:
    min_sim, criteria = _check_rubric()
    _check_references_and_seed()
    _check_mime_sniffing()
    _check_verdict_parsing(min_sim, criteria)
    _check_grade_retry_and_fail_closed(min_sim, criteria)
    _check_gate_mapping()
    print("test_logo_vlm: OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
