#!/usr/bin/env python3
"""Unit checks for catalogue mapping, completeness, CTA map, and live PNG fail-closed."""

from __future__ import annotations

import contextlib
import io
import json
import re
import sys
import tempfile
from pathlib import Path

_HERE = Path(__file__).resolve().parent
if str(_HERE) not in sys.path:
    sys.path.insert(0, str(_HERE))

from catalogue import (  # noqa: E402
    assert_catalogue_complete,
    cta_requirement,
    is_ui_path,
    load_catalogue,
    screens_for_paths,
    unmapped_changed_paths,
    unmapped_ui_scripts,
)
import pr_gate  # noqa: E402
from pr_gate import live_png_errors  # noqa: E402
from check_screens import MAX_PR_IMAGES, build_prompt, enforce_cta  # noqa: E402


def _assert(cond: bool, msg: str) -> None:
    if not cond:
        raise AssertionError(msg)


def _screen(screens: list[dict], screen_id: str) -> dict:
    for screen in screens:
        if screen["id"] == screen_id:
            return screen
    raise AssertionError(f"{screen_id} missing from catalogue")


def _cta(*, label: str = "", side: str = "", passed: bool = True) -> list[dict]:
    row: dict = {"rubric_id": "cta", "pass": passed, "reason": f"saw {label}"}
    if label:
        row["cta_label"] = label
    if side:
        row["cta_side"] = side
    return [row]


def _rejects(screens: list[dict]) -> bool:
    try:
        load_catalogue(screens_path=_write_screens(screens))
    except ValueError:
        return True
    return False


def _write_screens(screens: list[dict]) -> Path:
    import yaml

    doc = {"version": 1, "screens": screens}
    handle = tempfile.NamedTemporaryFile(
        "w", suffix=".yaml", delete=False, encoding="utf-8"
    )
    with handle:
        yaml.safe_dump(doc, handle)
    return Path(handle.name)


MATCH_SCENARIO = _HERE.parent / "shots" / "scenarios" / "match.gd"
NON_SEASON_SCREENS = {
    "main-menu",
    "settings",
    "fixture-picker",
    "pre-match",
    "match-hud",
    "match-hud-hidden",
    "quit-confirm",
    "custom-clubs",
    "custom-club-editor",
    "custom-competitions",
    "custom-competition-editor",
    "encyclopedia",
}


def _catalogue_shot_ids(source: str) -> set[str]:
    return set(re.findall(r'_catalogue_shot\("([^"]+)"\)', source))


def _maybe_guard_ids(source: str) -> set[str]:
    return set(re.findall(r'_maybe\("([^"]+)"', source))


REQUIRED_ENCYCLOPEDIA_SUBPOSES = (
    "encyclopedia-club",
    "encyclopedia-manager",
    "encyclopedia-player-simplified",
    "encyclopedia-player-full",
    "encyclopedia-drawer",
)

REQUIRED_POPULATED_SUBPOSES = (
    "league-hub-headlines",
    "league-hub-banner",
    "league-hub-drawer",
    "league-hub-modal",
    "match-report-stories",
    "match-hud-active",
)

REQUIRED_POPULATED_SCRIPT_TRIGGERS = {
    "scripts/ui/headline_strip.gd": ("league-hub", "match-report"),
    "scripts/ui/headline_card.gd": ("league-hub", "match-report"),
    "scripts/ui/story_pill.gd": ("league-hub", "match-report"),
    "ui/components/plan_row.gd": ("league-hub", "match-report"),
}


def _const_block(source: str, name: str) -> str:
    start = source.find(f"const {name} := {{")
    if start < 0:
        return ""
    i = source.find("{", start)
    depth = 0
    for j in range(i, len(source)):
        ch = source[j]
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return source[i + 1 : j]
    return ""


def _audit_subposes(source: str) -> dict[str, list[str]]:
    block = _const_block(source, "AUDIT_SUBPOSES")
    if not block:
        return {}
    out: dict[str, list[str]] = {}
    for key, values in re.findall(r'"([^"]+)":\s*\[(.*?)\]', block, re.S):
        out[key] = re.findall(r'"([^"]+)"', values)
    return out


def _audit_subpose_manifests(source: str) -> dict[str, str]:
    block = _const_block(source, "AUDIT_SUBPOSE_MANIFESTS")
    if not block:
        return {}
    return dict(re.findall(r'"([^"]+)":\s*(\{[^{}]*\})', block, re.S))


def _geometry_exemptions(source: str) -> dict[str, str]:
    block = _const_block(source, "GEOMETRY_AUDIT_EXEMPTIONS")
    if not block:
        return {}
    return dict(re.findall(r'"([^"]+)":\s*"([^"]*)"', block))


def _check_geometry_poses(
    screens: list[dict], shared: list[str], support: list[str]
) -> None:
    source = MATCH_SCENARIO.read_text(encoding="utf-8")
    ids = {str(screen["id"]) for screen in screens}
    graded = _catalogue_shot_ids(source)
    subposes = _audit_subposes(source)
    manifests = _audit_subpose_manifests(source)
    _assert(
        "encyclopedia" in subposes,
        "AUDIT_SUBPOSES has no encyclopedia entry",
    )
    _assert(
        "_audit_screen_geometry(screen_id)" in source,
        "_catalogue_shot no longer audits geometry on every graded screen",
    )
    for key, subs in subposes.items():
        _assert(key in ids, f"AUDIT_SUBPOSES key {key} is not a catalogue screen")
        _assert(
            f'_maybe("{key}"' in source,
            f"AUDIT_SUBPOSES key {key} has no triggered catalogue pose",
        )
        for sub in subs:
            _assert(sub not in graded, f"sub-pose {sub} duplicates a graded screen id")
            _assert(sub not in ids, f"sub-pose {sub} collides with a catalogue id")
    for required in REQUIRED_ENCYCLOPEDIA_SUBPOSES:
        _assert(
            required in subposes.get("encyclopedia", []),
            f"required encyclopedia geometry sub-pose {required} is missing",
        )
    all_subs = [sub for subs in subposes.values() for sub in subs]
    for required in REQUIRED_POPULATED_SUBPOSES:
        _assert(
            required in all_subs,
            f"required populated geometry sub-pose {required} is missing",
        )
    for sub in all_subs:
        body = manifests.get(sub, "")
        _assert(body != "", f"sub-pose {sub} has no node-presence manifest")
        _assert(
            re.search(
                r'"(labels|state|min_labels|min_hud_records)"', body
            )
            is not None,
            f"sub-pose {sub} has an empty node-presence manifest",
        )
    for key in manifests:
        _assert(key in all_subs, f"stale node-presence manifest for sub-pose {key}")
    hud_manifest = manifests.get("match-hud-active", "")
    _assert(
        re.search(r'"min_hud_records"\s*:\s*4\b', hud_manifest) is not None,
        "match-hud-active manifest must require at least four painted hud records",
    )
    for script, required in REQUIRED_POPULATED_SCRIPT_TRIGGERS.items():
        hits = {
            str(screen["id"])
            for screen in screens_for_paths([script], screens, shared, support)
        }
        for screen_id in required:
            _assert(
                screen_id in hits,
                f"editing {script} must select {screen_id}, got {sorted(hits)}",
            )
    _assert(
        "--audit-viewports=" in source,
        "match.gd no longer supports single-boot multi-viewport audits",
    )
    ci = (_HERE.parents[1] / ".github" / "workflows" / "ci.yml").read_text(
        encoding="utf-8"
    )
    _assert(
        "--audit-viewports=desktop,phone_portrait" in ci,
        "CI ux-vlm layout audit must single-boot desktop and phone portrait",
    )
    _assert(
        "--audit-viewport=phone_portrait" not in ci,
        "CI ux-vlm layout audit still boots phone portrait separately",
    )
    exemptions = _geometry_exemptions(source)
    for exempt, reason in exemptions.items():
        _assert(exempt in ids, f"stale geometry audit exemption {exempt}")
        _assert(reason.strip() != "", f"geometry audit exemption {exempt} needs a reason")
    missing = sorted(ids - graded - set(exemptions))
    _assert(not missing, f"screens with no geometry audit pose: {missing}")


def _lambda_shot_pairs(source: str) -> list[tuple[str, str]]:
    lines = source.splitlines()
    pairs: list[tuple[str, str]] = []
    index = 0
    while index < len(lines):
        line = lines[index]
        match = re.search(r'_maybe\("([^"]+)",\s*func\(\) -> void:', line)
        if not match:
            index += 1
            continue
        guard = match.group(1)
        rest = line[match.end() :]
        body = rest
        if rest.strip() == "":
            base = len(line) - len(line.lstrip("\t"))
            cursor = index + 1
            while cursor < len(lines):
                nxt = lines[cursor]
                if nxt.strip() and len(nxt) - len(nxt.lstrip("\t")) <= base:
                    break
                body += "\n" + nxt
                cursor += 1
            index = cursor
        else:
            index += 1
        for shot in re.findall(r'_catalogue_shot\("([^"]+)"\)', body):
            pairs.append((guard, shot))
    return pairs


def _named_guard_function_pairs(source: str) -> list[tuple[str, str]]:
    pairs: list[tuple[str, str]] = []
    for guard, name in re.findall(r'_maybe\("([^"]+)",\s*_(\w+)', source):
        body = re.search(
            rf"^\tfunc _{re.escape(name)}\(.*?(?=^\tfunc |\Z)",
            source,
            re.M | re.S,
        )
        if not body:
            continue
        for shot in re.findall(r'_catalogue_shot\("([^"]+)"\)', body.group(0)):
            pairs.append((guard, shot))
    return pairs


def _need_season_ids(source: str) -> set[str]:
    match = re.search(r"for id in \[(.*?)\]:", source, re.S)
    if not match:
        return set()
    return set(re.findall(r'"([^"]+)"', match.group(1)))


def _check_pose_parity(screens: list[dict]) -> None:
    source = MATCH_SCENARIO.read_text(encoding="utf-8")
    ids = {str(screen["id"]) for screen in screens}
    shots = _catalogue_shot_ids(source)
    _assert(
        not shots - ids,
        f"poses captured but not graded: {sorted(shots - ids)}",
    )
    _assert(
        not ids - shots,
        f"catalogue screens with no captured pose: {sorted(ids - shots)}",
    )
    guards = _maybe_guard_ids(source)
    _assert(
        not ids - guards,
        f"catalogue screens with no independent capture guard: {sorted(ids - guards)}",
    )
    for guard, shot in _lambda_shot_pairs(source) + _named_guard_function_pairs(source):
        _assert(guard == shot, f"_maybe({guard}) captures sibling screen {shot}")
    season = ids - NON_SEASON_SCREENS
    need = _need_season_ids(source)
    missing = sorted(season - need)
    extra = sorted(need - season)
    _assert(not missing, f"season screens missing from need_season: {missing}")
    _assert(not extra, f"need_season names non-season screens: {extra}")


def _check_cta_map(screens: list[dict]) -> None:
    for screen in screens:
        kind = screen["kind"]
        cta = screen.get("primary_cta")
        if kind == "flow":
            _assert(bool(cta and cta.get("labels")), f"{screen['id']}: flow needs CTA")
        else:
            _assert(cta is None, f"{screen['id']}: {kind} must not declare primary_cta")

    hub = _screen(screens, "league-hub")
    _assert(hub["primary_cta"]["labels"] == ["CONTINUE"], "hub requires CONTINUE")
    _assert(hub["primary_cta"].get("side") == "right", "hub CONTINUE is top-right")

    wizard = _screen(screens, "new-league")
    _assert(
        wizard["primary_cta"]["labels"] == ["CREATE SEASON"],
        "new-league needs CREATE SEASON",
    )
    _assert(
        "scripts/ui/start_board.gd" in wizard["scripts"],
        "start_board must map to new-league",
    )
    _assert(
        "scripts/ui/league_start_sheet.gd" not in hub["scripts"],
        "wizard sheet must not ride league-hub",
    )

    setup = _screen(screens, "league-setup")
    _assert(setup["kind"] == "flow", "league-setup is a flow screen")
    _assert(
        setup["primary_cta"]["labels"] == ["SKIP", "START SEASON"],
        "league-setup needs SKIP or START SEASON",
    )
    _assert(setup["primary_cta"].get("side") == "right", "league-setup CTA is right")
    news = _screen(screens, "league-interest-news")
    _assert(news["kind"] == "flow", "league-interest-news is a flow screen")
    _assert(
        news["primary_cta"]["labels"] == ["CONTINUE"],
        "league-interest-news needs CONTINUE",
    )
    _assert(news["primary_cta"].get("side") == "right", "ToI News CONTINUE is right")
    pick = _screen(screens, "league-jobs-pick")
    _assert(pick["kind"] == "browse", "league-jobs-pick is a browse screen")

    picker = _screen(screens, "fixture-picker")
    _assert(picker["primary_cta"]["labels"] == ["KICK OFF"], "picker needs KICK OFF")

    pre = _screen(screens, "pre-match")
    _assert(
        set(pre["primary_cta"]["labels"]) == {"KICK OFF", "CONTINUE"},
        "pre-match accepts KICK OFF or CONTINUE",
    )
    _assert(
        _screen(screens, "main-menu")["primary_cta"]["labels"] == ["START SIM"],
        "menu needs START SIM",
    )
    _assert(
        "QUIT" in _screen(screens, "quit-confirm")["primary_cta"]["labels"],
        "quit confirm names its live door",
    )
    _assert(_screen(screens, "match-hud")["kind"] == "overlay", "HUD is an overlay")
    hidden = _screen(screens, "match-hud-hidden")
    _assert(hidden["kind"] == "overlay", "the hidden HUD is an overlay")
    _assert(
        "scripts/ui/hud.gd" in hidden["scripts"],
        "the hidden HUD must grade when the overlay changes",
    )
    for browse in (
        "settings",
        "league-table",
        "league-calendar",
        "encyclopedia",
        "match-report",
        "load-league",
    ):
        _assert(_screen(screens, browse)["kind"] == "browse", f"{browse} is browse")


def _check_cta_requirement(screens: list[dict]) -> None:
    hub = cta_requirement(_screen(screens, "league-hub"))
    _assert("CONTINUE" in hub and "right-hand side" in hub, hub)
    _assert("flow screen" in hub, hub)

    browse = cta_requirement(_screen(screens, "settings"))
    _assert("BACK" in browse and "do not require CONTINUE" in browse, browse)
    _assert(
        "leave door" in browse
        and "secondary door" in browse
        and "not a cta failure" in browse,
        browse,
    )

    overlay = cta_requirement(_screen(screens, "match-hud"))
    _assert("overlay" in overlay and "Do not require" in overlay, overlay)

    rubrics, _, _, _ = load_catalogue()
    prompt = build_prompt(rubrics, _screen(screens, "league-hub"))
    _assert("Required primary CTA" in prompt, prompt[:400])
    _assert("'CONTINUE'" in prompt, "prompt names the hub's label")
    _assert('"cta_label"' in prompt, "prompt asks for the read label")
    browse_prompt = build_prompt(rubrics, _screen(screens, "league-conmebol"))
    _assert("browse screen" in browse_prompt, browse_prompt[:400])
    _assert("do not require CONTINUE" in browse_prompt, browse_prompt[:400])
    _assert('"cta_label"' in browse_prompt, "browse prompt asks for the read label")
    plain = build_prompt(rubrics)
    _assert("Required primary CTA" not in plain, "no screen, no CTA demand")


def _check_cta_parse(screens: list[dict]) -> None:
    """grade_image parses the label the grader reports (row or top level)."""
    import check_screens as cs

    rubrics, _, _, _ = load_catalogue()
    image = tempfile.NamedTemporaryFile(suffix=".png", delete=False)
    image.write(b"not really a png")
    image.close()

    def fake_chat(reply: dict):
        def chat(messages: list[dict], timeout: float = 45.0) -> str:
            return json.dumps(reply)

        return chat

    rows = [
        {"rubric_id": r["id"], "pass": True, "reason": "clear door"} for r in rubrics
    ]
    top_level = {"results": rows, "cta_label": "CONTINUE", "cta_side": "right"}
    cs._chat = fake_chat(top_level)
    hub = _screen(screens, "league-hub")
    results = cs.grade_image(image.name, rubrics, screen=hub)
    cta = next(r for r in results if r["rubric_id"] == "cta")
    _assert(cta["pass"], f"top-level cta_label must satisfy the hub: {cta}")
    _assert(cta["cta_label"] == "CONTINUE", str(cta))

    for row in rows:
        if row["rubric_id"] == "cta":
            row.update({"cta_label": "BACK", "cta_side": "left"})
    cs._chat = fake_chat({"results": rows})
    results = cs.grade_image(image.name, rubrics, screen=hub)
    cta = next(r for r in results if r["rubric_id"] == "cta")
    _assert(not cta["pass"], "a lenient pass on BACK must be forced to fail")

    Path(image.name).unlink(missing_ok=True)


def _check_truncated_json_retry(screens: list[dict]) -> None:
    """Truncated grader JSON retries once instead of FAIL-closed."""
    import check_screens as cs

    rubrics, _, _, _ = load_catalogue()
    image = tempfile.NamedTemporaryFile(suffix=".png", delete=False)
    image.write(b"not really a png")
    image.close()
    rows = [
        {"rubric_id": r["id"], "pass": True, "reason": "ok"} for r in rubrics
    ]
    good = json.dumps({"results": rows})
    calls = {"n": 0}
    seen: list[list[dict]] = []

    def chat(messages: list[dict], timeout: float = 45.0, **kwargs) -> str:
        calls["n"] += 1
        seen.append(messages)
        if calls["n"] == 1:
            return '{"results":[{"rubric_id":"overflow","pass":true,"reason":"'
        return good

    cs._chat = chat
    results = cs.grade_image(image.name, rubrics, screen=_screen(screens, "match-hud"))
    _assert(calls["n"] == 2, f"expected one retry, got {calls['n']}")
    _assert(all(r["pass"] for r in results), f"retry must parse: {results}")
    retry_turn = seen[1][-1]
    _assert(
        retry_turn["role"] == "user"
        and "not valid JSON" in retry_turn["content"],
        f"retry must give corrective feedback: {retry_turn}",
    )

    Path(image.name).unlink(missing_ok=True)


def _check_incomplete_results_retry(screens: list[dict]) -> None:
    """A reply missing a rubric row retries once instead of FAIL-closed."""
    import check_screens as cs

    rubrics, _, _, _ = load_catalogue()
    image = tempfile.NamedTemporaryFile(suffix=".png", delete=False)
    image.write(b"not really a png")
    image.close()
    rows = [
        {"rubric_id": r["id"], "pass": True, "reason": "ok"} for r in rubrics
    ]
    partial = json.dumps({"results": [r for r in rows if r["rubric_id"] != "spacing"]})
    good = json.dumps({"results": rows})
    calls = {"n": 0}
    seen: list[list[dict]] = []

    def chat(messages: list[dict], timeout: float = 45.0, **kwargs) -> str:
        calls["n"] += 1
        seen.append(messages)
        if calls["n"] == 1:
            return partial
        return good

    cs._chat = chat
    results = cs.grade_image(image.name, rubrics, screen=_screen(screens, "match-hud"))
    _assert(calls["n"] == 2, f"expected one retry, got {calls['n']}")
    _assert(all(r["pass"] for r in results), f"retry must parse: {results}")
    retry_turn = seen[1][-1]
    _assert(
        retry_turn["role"] == "user" and "omitted" in retry_turn["content"],
        f"retry must give corrective feedback: {retry_turn}",
    )

    Path(image.name).unlink(missing_ok=True)


def _check_failed_row_retry(screens: list[dict]) -> None:
    """A flaky FAIL row retries once; a persistent fail still fails closed."""
    import check_screens as cs

    rubrics, _, _, _ = load_catalogue()
    image = tempfile.NamedTemporaryFile(suffix=".png", delete=False)
    image.write(b"not really a png")
    image.close()
    rows = [
        {"rubric_id": r["id"], "pass": True, "reason": "ok"} for r in rubrics
    ]
    for row in rows:
        if row["rubric_id"] == "cta":
            row["pass"] = False
            row["reason"] = "Primary action 'CONTINUE' is not clearly visible."
    flaky = json.dumps({"results": rows})
    good = json.dumps(
        {
            "results": [
                {**r, "pass": True, "reason": "ok"} for r in rows
            ]
        }
    )
    calls = {"n": 0}
    seen: list[list[dict]] = []

    def chat(messages: list[dict], timeout: float = 45.0, **kwargs) -> str:
        calls["n"] += 1
        seen.append(messages)
        if calls["n"] == 1:
            return flaky
        return good

    cs._chat = chat
    conmebol = _screen(screens, "league-conmebol")
    results = cs.grade_image(image.name, rubrics, screen=conmebol)
    _assert(calls["n"] == 2, f"expected one retry, got {calls['n']}")
    _assert(all(r["pass"] for r in results), f"retry must pass: {results}")
    retry_turn = seen[1][-1]
    _assert(
        retry_turn["role"] == "user" and "cta" in retry_turn["content"],
        f"retry must name the failed row: {retry_turn}",
    )
    _assert(
        "browse screen" in retry_turn["content"]
        and "do not require CONTINUE" in retry_turn["content"],
        f"browse cta retry must restate the leave-door rule: {retry_turn}",
    )
    for rubric in rubrics:
        _assert(
            str(rubric["id"]) in retry_turn["content"],
            f"retry must require every rubric row: {retry_turn}",
        )

    persistent = {"n": 0}

    def always_fail(messages: list[dict], timeout: float = 45.0, **kwargs) -> str:
        persistent["n"] += 1
        return flaky

    cs._chat = always_fail
    results = cs.grade_image(image.name, rubrics, screen=conmebol)
    _assert(persistent["n"] == 2, f"expected one retry, got {persistent['n']}")
    cta = next(r for r in results if r["rubric_id"] == "cta")
    _assert(not cta["pass"], "a persistent fail must stay failed")

    partial_calls = {"n": 0}
    partial = json.dumps(
        {"results": [r for r in rows if r["rubric_id"] == "cta"]}
    )

    def fail_then_partial(messages: list[dict], timeout: float = 45.0, **kwargs) -> str:
        partial_calls["n"] += 1
        if partial_calls["n"] == 1:
            return flaky
        return partial

    cs._chat = fail_then_partial
    results = cs.grade_image(image.name, rubrics, screen=conmebol)
    _assert(
        all(r["reason"] != "missing rubric result from model" for r in results),
        f"a degraded retry must keep the first complete grade: {results}",
    )
    cta = next(r for r in results if r["rubric_id"] == "cta")
    _assert(not cta["pass"], "the first complete fail must be kept")

    Path(image.name).unlink(missing_ok=True)


def _check_malformed_verdict_salvage(screens: list[dict]) -> None:
    """A broken extra row must not sink the complete rows around it."""
    import check_screens as cs

    rubrics, _, _, _ = load_catalogue()
    image = tempfile.NamedTemporaryFile(suffix=".png", delete=False)
    image.write(b"not really a png")
    image.close()

    rows = [
        {"rubric_id": r["id"], "pass": True, "reason": "ok"} for r in rubrics
    ]
    for row in rows:
        if row["rubric_id"] == "cta":
            row["reason"] = "'KICK OFF' is clear and legible, centered."
    cta_i = next(i for i, r in enumerate(rows) if r["rubric_id"] == "cta")
    malformed = '{"rubric_id":"cta_label":"KICK OFF","cta_side":"center"}'
    parts = [json.dumps(row) for row in rows]
    parts.insert(cta_i + 1, malformed)
    bad = '{"results":[' + ",".join(parts) + "]}"

    cs._chat = lambda messages, timeout=45.0, **kw: bad
    picker = _screen(screens, "fixture-picker")
    results = cs.grade_image(image.name, rubrics, screen=picker)
    _assert(
        all(r["pass"] for r in results),
        f"complete rows around a malformed row must parse: {results}",
    )

    partial = (
        '{"results":['
        + json.dumps(rows[0])
        + ',{"rubric_id":"cta_label":"KICK OFF"}]}'
    )
    cs._chat = lambda messages, timeout=45.0, **kw: partial
    results = cs.grade_image(image.name, rubrics, screen=picker)
    missing = [
        r
        for r in results
        if not r["pass"] and r["reason"] == "missing rubric result from model"
    ]
    _assert(
        len(missing) == len(rubrics) - 1,
        f"unrecovered rubrics must fail closed: {results}",
    )

    Path(image.name).unlink(missing_ok=True)


def _check_cta_enforcement(screens: list[dict]) -> None:
    hub = _screen(screens, "league-hub")
    ok, = enforce_cta(hub, _cta(label="CONTINUE", side="right"))
    _assert(ok["pass"], f"CONTINUE top-right passes: {ok}")

    weak, = enforce_cta(hub, _cta(label="BACK", side="left"))
    _assert(not weak["pass"], "hub must not pass on BACK")
    _assert("CONTINUE" in weak["reason"], weak["reason"])

    silent, = enforce_cta(hub, _cta(passed=True, label=""))
    _assert(not silent["pass"], "unreadable CTA fails closed")

    wrong_side, = enforce_cta(hub, _cta(label="CONTINUE", side="left"))
    _assert(not wrong_side["pass"], "CONTINUE must sit on the right")
    _assert("right" in wrong_side["reason"], wrong_side["reason"])

    grader_fail, = enforce_cta(hub, _cta(passed=False, label=""))
    _assert(not grader_fail["pass"], "grader fail without a label is kept")

    salvage, = enforce_cta(
        hub, _cta(label="CONTINUE", side="right", passed=False)
    )
    _assert(salvage["pass"], "a matching cta_label salvages a contradictory fail")

    menu = _screen(screens, "main-menu")
    text_only, = enforce_cta(
        menu,
        [
            {
                "rubric_id": "cta",
                "pass": False,
                "reason": (
                    "The required primary CTA label 'START SIM' is missing; "
                    "the button reads 'START SIM' instead of 'START SIM'."
                ),
            }
        ],
    )
    _assert(text_only["pass"], "a reason that affirms the button text salvages")

    pre = _screen(screens, "pre-match")
    either, = enforce_cta(pre, _cta(label="KICK OFF", side="right"))
    _assert(either["pass"], "pre-match accepts KICK OFF")

    browse, = enforce_cta(_screen(screens, "settings"), _cta(label="BACK"))
    _assert(browse["pass"], "browse screens keep BACK")


def _check_validation() -> None:
    _assert(
        _rejects([{"id": "x", "kind": "flow", "baseline_url": "u"}]),
        "flow screen without primary_cta must be rejected",
    )
    _assert(
        _rejects(
            [{"id": "x", "kind": "browse", "primary_cta": {"labels": ["BACK"]}}]
        ),
        "browse screen must not declare primary_cta",
    )
    _assert(
        _rejects([{"id": "x", "kind": "mystery"}]),
        "unknown kind must be rejected",
    )
    _assert(
        _rejects(
            [{"id": "x", "kind": "flow", "primary_cta": {"labels": ["GO"], "side": "up"}}]
        ),
        "unknown side must be rejected",
    )
    _assert(
        _rejects([{"id": "x", "kind": "flow", "primary_cta": {"labels": []}}]),
        "empty labels must be rejected",
    )


def _check_completeness(screens: list[dict], support: list[str]) -> None:
    assert_catalogue_complete(screens, support)
    _assert(unmapped_ui_scripts(screens, support) == [], "tree must be fully mapped")
    orphan = unmapped_changed_paths(
        ["scripts/ui/start_board.gd"], screens, [], support
    )
    _assert(orphan == [], "start_board must not be an unmapped change")
    wizard = screens_for_paths(
        ["scripts/ui/start_board.gd"], screens, [], support
    )
    _assert(
        "new-league" in [s["id"] for s in wizard],
        f"start_board → new-league, got {[s['id'] for s in wizard]}",
    )
    report = screens_for_paths(
        ["scripts/ui/report_board.gd"], screens, [], support
    )
    _assert(
        [s["id"] for s in report] == ["match-report"],
        f"report_board map: {[s['id'] for s in report]}",
    )
    for script, screen_id in (
        ("scripts/ui/interest_news_card.gd", "league-interest-news"),
        ("scripts/ui/league_job_pick_sheet.gd", "league-jobs-pick"),
        ("scripts/ui/league_setup_sheet.gd", "league-setup"),
    ):
        hit = screens_for_paths([script], screens, [], support)
        _assert(
            [s["id"] for s in hit] == [screen_id],
            f"{script} must map strictly to {screen_id}, got {[s['id'] for s in hit]}",
        )


def _check_live_pngs() -> None:
    shots = Path(tempfile.mkdtemp())
    missing = live_png_errors(["new-league"], shots)
    _assert(len(missing) == 1 and "missing" in missing[0], missing)

    empty = shots / "new-league.png"
    empty.write_bytes(b"")
    empty_errs = live_png_errors(["new-league"], shots)
    _assert(len(empty_errs) == 1 and "empty" in empty_errs[0], empty_errs)

    empty.write_bytes(b"live-capture-bytes-v1")
    _assert(live_png_errors(["new-league"], shots) == [], "non-empty PNG passes")


def _gate_stdout(changed: list[str], *flags: str) -> str:
    """Run the gate over a fixed diff and return what CI would capture."""
    real_changed, real_argv = pr_gate._changed_files, sys.argv
    out = io.StringIO()
    pr_gate._changed_files = lambda _base: changed
    sys.argv = ["pr_gate.py", *flags]
    try:
        with contextlib.redirect_stdout(out):
            code = pr_gate.main()
    finally:
        pr_gate._changed_files, sys.argv = real_changed, real_argv
    _assert(code == 0, f"gate exited {code} for {changed} {flags}")
    return out.getvalue()


def _check_list_affected_output() -> None:
    no_ui = ["scripts/sim/league/league_splits.gd"]
    listed = _gate_stdout(no_ui, "--list-affected")
    _assert(listed == "", f"ci.yml reads stdout as screen ids, got {listed!r}")
    _assert("no-op" in _gate_stdout(no_ui), "the plain gate still says why it skips")
    listed = _gate_stdout(["scripts/ui/report_board.gd"], "--list-affected")
    _assert(listed.strip() == "match-report", f"affected ids only, got {listed!r}")


def _flat(text: str) -> str:
    return " ".join(str(text).split())


def _check_spacing_floors(rubrics: list[dict]) -> None:
    """The spacing/density rubrics must name DR-20261202-02's numeric floors."""
    by_id = {str(r["id"]): r for r in rubrics}
    for required in ("spacing", "density", "clipping"):
        _assert(required in by_id, f"the {required} rubric is missing")
    spacing = _flat(by_id["spacing"]["prompt"])
    for floor in ("8 design units", "plus 4", "8 units left/right", "4 units top/bottom"):
        _assert(floor in spacing, f"the spacing rubric lost the {floor!r} floor: {spacing}")
    for failure in ("sitting on the scoreline", "hint touching",
                    "shorter than the text it paints", "collide",
                    "vertically centered", "high or low in its plate",
                    "text input value", "placeholder", "caret",
                    "search dropdown result row", "empty-state note",
                    "single-line non-match row/cell label",
                    "desktop, touch, and scaled display sizes"):
        _assert(failure in spacing, f"the spacing rubric lost the {failure!r} failure")
    _assert(
        "match overlay" in spacing and "judged by the density rubric" in spacing,
        f"the spacing rubric must scope the match overlay to the density rubric: {spacing}",
    )
    _assert(
        "decorative edge handle" in spacing
        and "skip it under spacing" in spacing
        and "scrollbar thumb" in spacing,
        f"the spacing rubric must skip decorative edge handles: {spacing}",
    )
    for panel_rule in (
        "at least 8 design units between stacked chrome bands and panels",
        "panel or form sheet whose top or bottom border sits flush against",
        "header, step rail, tab bar, preview strip, or footer button bar",
        "inspect the outer border of every large panel or form sheet",
        "practically no visible gap against the band above or below",
        "large dark form sheet sits directly below the row of step tabs",
        "no visible background strip between them is a spacing failure",
        "Zoom in on the horizontal seams at the top and bottom of the large content sheet",
        "clear strip of backdrop between them",
        "treat it as a clear defect and fail spacing",
        "panel that outsets past its content band or screen margin",
        "sticky column or table headers designed to sit flush",
        "modal dim backdrops covering the screen behind a dialog",
        "live match broadcast HUD are also exempt from the panel band-clearance floor",
    ):
        _assert(panel_rule in spacing,
                f"the spacing rubric lost the panel band-clearance rule {panel_rule!r}: {spacing}")
    clipping = _flat(by_id["clipping"]["prompt"])
    for failure in ("wedge or sliver", "rounded plate", "decorative stripe"):
        _assert(failure in clipping, f"the clipping rubric lost the {failure!r} failure")
    density = _flat(by_id["density"]["prompt"])
    for failure in ("broken scale", "hairline body rows", "larger than the header",
                    "cut off", "past its plate"):
        _assert(failure in density, f"the density rubric lost the {failure!r} failure")
    _assert(
        "live match HUD resolves the same 11 closed typography roles" in density,
        f"the density rubric must name the HUD role ladder: {density}",
    )


def main() -> int:
    rubrics, screens, shared, support = load_catalogue()
    _assert(len(rubrics) >= 6, "expected ≥6 rubrics")
    _check_spacing_floors(rubrics)
    _assert(
        any(r["id"] == "pitch-action" for r in rubrics),
        "the pitch-action rubric is missing",
    )
    _assert(
        len(screens) <= MAX_PR_IMAGES,
        f"catalogue ({len(screens)}) must stay ≤ MAX_PR_IMAGES ({MAX_PR_IMAGES})",
    )
    ids = {str(s["id"]) for s in screens}
    for required in (
        "main-menu",
        "new-league",
        "league-setup",
        "load-league",
        "match-report",
        "league-podium",
        "league-transfers",
        "league-news",
        "league-news-hub",
        "league-news-article",
        "league-interest-news",
        "league-jobs-pick",
    ):
        _assert(required in ids, f"{required} missing")
    _check_pose_parity(screens)
    _check_geometry_poses(screens, shared, support)
    _check_cta_map(screens)
    _check_cta_requirement(screens)
    _check_cta_enforcement(screens)
    _check_cta_parse(screens)
    _check_truncated_json_retry(screens)
    _check_incomplete_results_retry(screens)
    _check_failed_row_retry(screens)
    _check_malformed_verdict_salvage(screens)
    _check_validation()
    _check_completeness(screens, support)
    _check_live_pngs()
    _check_list_affected_output()

    _assert(is_ui_path("scripts/ui/menu_screen.gd"), "menu script is UI")
    _assert(is_ui_path("fonts/Inter-Regular.ttf"), "font is UI")
    _assert(not is_ui_path("scripts/sim/match.gd"), "sim is not UI")

    menu = screens_for_paths(
        ["scripts/ui/menu_screen.gd"], screens, shared, support
    )
    _assert([s["id"] for s in menu] == ["main-menu"], f"menu map: {menu}")

    hub = screens_for_paths(["scripts/ui/league_sheet.gd"], screens, shared, support)
    _assert([s["id"] for s in hub] == ["league-hub"], f"hub sheet map: {hub}")

    all_hit = screens_for_paths(["fonts/Inter-Regular.ttf"], screens, shared, support)
    _assert(len(all_hit) == len(screens), "fonts should hit all screens")

    none = screens_for_paths(["scripts/sim/foo.gd"], screens, shared, support)
    _assert(none == [], "non-UI should yield no screens")

    support_only = screens_for_paths(
        ["scripts/ui/wiki_text.gd"], screens, shared, support
    )
    _assert(support_only == [], "support_paths alone are a no-op")

    _assert(
        not is_ui_path("scripts/ui/table_board.gd.uid"),
        "a .uid beside a mapped UI script must not be UI",
    )
    _assert(
        not is_ui_path("scripts/ui/no_such_board.gd.uid"),
        "a .uid beside an unmapped UI script must not be UI",
    )
    _assert(
        screens_for_paths(
            ["scripts/ui/table_board.gd.uid"], screens, shared, support
        )
        == [],
        "a .uid path must trigger no catalogue screens",
    )
    _assert(
        screens_for_paths(
            ["scripts/ui/report_board.gd.uid"], screens, shared, support
        )
        == [],
        "a .uid beside a mapped UI script must trigger no catalogue screens",
    )
    _assert(
        unmapped_changed_paths(
            ["scripts/ui/report_board.gd.uid"], screens, shared, support
        )
        == [],
        "a .uid path must not be an unmapped UI change",
    )
    _assert(
        unmapped_changed_paths(
            ["scripts/ui/no_such_board.gd.uid"], screens, shared, support
        )
        == [],
        "a .uid beside an unmapped UI script must not be an unmapped UI change",
    )

    from check_screens import _parse_verdict

    passed, reason = _parse_verdict(
        '[{"rubric_id": "overflow", "pass": true, "reason": "ok"},'
        ' {"rubric_id": "cta", "pass": false, "reason": "no cta"}]'
    )
    _assert(passed is False and reason == "no cta", "bare array must fail on a row")
    passed, reason = _parse_verdict(
        '{"results": [{"rubric_id": "a", "pass": true, "reason": "fine"}]}'
    )
    _assert(passed is True and reason == "fine", "results envelope must pass")
    passed, reason = _parse_verdict('{"pass": true, "reason": "single"}')
    _assert(passed is True, "single verdict must pass")

    print("test_catalogue: OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
