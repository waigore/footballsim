#!/usr/bin/env python3
"""RUB-P3-01: canonical domain-owner fingerprints stay in one module."""

from __future__ import annotations

import fnmatch
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OWNERS_PATH = ROOT / "tools" / "arch" / "arch_owners.json"
OWNERS_REL = "tools/arch/arch_owners.json"
DEFAULT_SCOPE = ("scripts/", "ui/")


def strip_comments(text: str) -> str:
    out: list[str] = []
    i = 0
    n = len(text)
    while i < n:
        if text[i : i + 3] == '"""':
            end = text.find('"""', i + 3)
            out.append('"""')
            i = n if end < 0 else end + 3
            continue
        if text[i : i + 3] == "'''":
            end = text.find("'''", i + 3)
            out.append("'''")
            i = n if end < 0 else end + 3
            continue
        ch = text[i]
        if ch in "\"'":
            quote = ch
            out.append(ch)
            i += 1
            while i < n:
                out.append(text[i])
                if text[i] == "\\" and i + 1 < n:
                    out.append(text[i + 1])
                    i += 2
                    continue
                if text[i] == quote:
                    i += 1
                    break
                i += 1
            continue
        if ch == "#":
            while i < n and text[i] != "\n":
                i += 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def load_registry(path: Path = OWNERS_PATH) -> list[dict]:
    if not path.is_file():
        raise ValueError(f"missing {path.relative_to(ROOT).as_posix()}")
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        raise ValueError(f"bad JSON in {path.name}: {exc}") from exc
    fingerprints = data.get("fingerprints")
    if not isinstance(fingerprints, list) or not fingerprints:
        raise ValueError(f"{path.name}: 'fingerprints' must be a non-empty list")
    seen: set[str] = set()
    for fp in fingerprints:
        if not isinstance(fp, dict):
            raise ValueError(f"{path.name}: each fingerprint must be an object")
        fid = str(fp.get("id", ""))
        if not fid or fid in seen:
            raise ValueError(f"{path.name}: missing or duplicate fingerprint id {fid!r}")
        seen.add(fid)
        owners = fp.get("owners")
        if not isinstance(owners, list) or not owners:
            raise ValueError(f"{path.name}: {fid} needs a non-empty owners list")
        strays = fp.get("strays") or []
        if not isinstance(strays, list):
            raise ValueError(f"{path.name}: {fid} strays must be a list")
        overlap = set(owners) & set(strays)
        if overlap:
            raise ValueError(f"{path.name}: {fid} owner is also a stray: {sorted(overlap)}")
        patterns = fp.get("patterns")
        co_occur = fp.get("co_occur")
        if bool(patterns) == bool(co_occur):
            raise ValueError(
                f"{path.name}: {fid} needs exactly one of patterns or co_occur"
            )
        raw_patterns = patterns if patterns else co_occur
        compiled: list[re.Pattern[str]] = []
        for pattern in raw_patterns:
            try:
                compiled.append(re.compile(str(pattern)))
            except re.error as exc:
                raise ValueError(f"{path.name}: {fid} bad regex: {exc}") from exc
        fp["_compiled"] = compiled
        fp["_co_occur"] = bool(co_occur)
    return fingerprints


def in_scope(rel: str, fingerprint: dict) -> bool:
    scope = fingerprint.get("scope") or list(DEFAULT_SCOPE)
    for entry in scope:
        entry = str(entry)
        if any(ch in entry for ch in "*?["):
            if fnmatch.fnmatchcase(rel, entry):
                return True
        elif rel.startswith(entry):
            return True
    return False


def match(fingerprint: dict, text: str) -> re.Match[str] | None:
    body = strip_comments(text)
    compiled = fingerprint["_compiled"]
    if fingerprint.get("_co_occur"):
        first: re.Match[str] | None = None
        for pattern in compiled:
            found = pattern.search(body)
            if found is None:
                return None
            if first is None:
                first = found
        return first
    for pattern in compiled:
        found = pattern.search(body)
        if found is not None:
            return found
    return None


def _iter_scoped(fingerprint: dict) -> list[Path]:
    paths: list[Path] = []
    for root_name in ("scripts", "ui"):
        root = ROOT / root_name
        if root.is_dir():
            paths.extend(sorted(root.rglob("*.gd")))
    found: list[Path] = []
    for path in paths:
        rel = path.relative_to(ROOT).as_posix()
        if in_scope(rel, fingerprint):
            found.append(path)
    return found


def _line_of(text: str, index: int) -> int:
    return text.count("\n", 0, index) + 1


def check_owner_files(failures: list[str], fingerprints: list[dict]) -> None:
    for fp in fingerprints:
        for rel in fp["owners"]:
            if not (ROOT / str(rel)).is_file():
                failures.append(
                    f"{OWNERS_REL}:1: {fp.get('rubric', 'RUB-P3-01')} "
                    f"{fp['id']} names a missing owner {rel!r}"
                )


def check_strays(failures: list[str], fingerprints: list[dict]) -> None:
    for fp in fingerprints:
        rubric = fp.get("rubric", "RUB-P3-01")
        for rel in fp.get("strays") or []:
            path = ROOT / str(rel)
            if not path.is_file():
                failures.append(
                    f"{OWNERS_REL}:1: {rubric} stale stray {rel!r} in "
                    f"{fp['id']} names a missing file; delete the entry"
                )
                continue
            if match(fp, path.read_text(encoding="utf-8", errors="replace")) is None:
                failures.append(
                    f"{OWNERS_REL}:1: {rubric} stale stray {rel!r} no longer "
                    f"matches {fp['id']}; delete the entry (shrink-only)"
                )


def exempt(fingerprint: dict, rel: str) -> bool:
    return rel in {str(x) for x in fingerprint["owners"]} or rel in {
        str(x) for x in (fingerprint.get("strays") or [])
    }


def new_keys(current: set[str], baseline: set[str]) -> list[str]:
    return sorted(current - baseline)


def raised(current: dict[str, int], baseline: dict[str, int]) -> list[str]:
    return sorted(
        key for key, value in current.items()
        if key in baseline and value > baseline[key]
    )


def check_scan(failures: list[str], fingerprints: list[dict]) -> None:
    for fp in fingerprints:
        owners = {str(owner) for owner in fp["owners"]}
        rubric = fp.get("rubric", "RUB-P3-01")
        for path in _iter_scoped(fp):
            rel = path.relative_to(ROOT).as_posix()
            if exempt(fp, rel):
                continue
            text = path.read_text(encoding="utf-8", errors="replace")
            found = match(fp, text)
            if found is None:
                continue
            failures.append(
                f"{rel}:{_line_of(strip_comments(text), found.start())}: {rubric} "
                f"{fp['id']} appears outside its canonical owner "
                f"({', '.join(sorted(owners))})"
            )


def _git_show_text(base_ref: str, rel: str) -> str | None:
    try:
        return subprocess.check_output(
            ["git", "show", f"{base_ref}:{rel}"],
            cwd=ROOT,
            text=True,
            stderr=subprocess.DEVNULL,
        )
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None


def _baseline(base_ref: str) -> dict[str, dict[str, set[str]]] | None:
    text = _git_show_text(base_ref, OWNERS_REL)
    if text is None:
        return None
    try:
        data = json.loads(text)
    except json.JSONDecodeError:
        return None
    fingerprints = data.get("fingerprints")
    if not isinstance(fingerprints, list):
        return None
    base: dict[str, dict[str, set[str]]] = {}
    for fp in fingerprints:
        if not isinstance(fp, dict):
            continue
        fid = str(fp.get("id", ""))
        if not fid:
            continue
        base[fid] = {
            "owners": {str(x) for x in (fp.get("owners") or [])},
            "strays": {str(x) for x in (fp.get("strays") or [])},
        }
    return base


def check_policy(failures: list[str], fingerprints: list[dict], base_ref: str) -> None:
    base = _baseline(base_ref)
    if base is None:
        return
    for fp in fingerprints:
        fid = fp["id"]
        strays = {str(x) for x in (fp.get("strays") or [])}
        owners = {str(x) for x in fp["owners"]}
        rubric = fp.get("rubric", "RUB-P3-01")
        if fid not in base:
            for rel in sorted(strays):
                failures.append(
                    f"{OWNERS_REL}:1: {rubric} {fid} admits stray {rel!r} but "
                    f"the fingerprint is new vs {base_ref}; strays are shrink-only"
                )
            continue
        for rel in new_keys(strays, base[fid]["strays"]):
            failures.append(
                f"{OWNERS_REL}:1: {rubric} {fid} stray grew ({rel!r} not at "
                f"{base_ref}); the ratchet is shrink-only"
            )
        for rel in new_keys(owners, base[fid]["owners"]):
            failures.append(
                f"{OWNERS_REL}:1: {rubric} {fid} owner grew ({rel!r} not at "
                f"{base_ref}); owners change only with an explicit review"
            )


def check_owners(
    failures: list[str], fingerprints: list[dict], base_ref: str
) -> None:
    check_owner_files(failures, fingerprints)
    check_strays(failures, fingerprints)
    check_scan(failures, fingerprints)
    check_policy(failures, fingerprints, base_ref)


SAMPLES: dict[str, dict[str, list[str]]] = {
    "club_finance_cash": {
        "hits": [
            'db.execute("UPDATE club_finance SET cash = cash + ? WHERE club_id = ?;", [1, "a"])',
            'db.execute("INSERT INTO club_finance (club_id, cash) VALUES (?, ?);", ["a", 1])',
        ],
        "misses": [
            'db.execute("INSERT INTO club_ledger (club_id, amount) VALUES (?, ?);", ["a", 1])',
        ],
    },
    "club_competition_door": {
        "hits": ['var row := db.row("SELECT competition_id FROM club WHERE id = ?;", [id])'],
        "misses": ['var row := db.row("SELECT id, competition_id FROM club WHERE stub = 0;")'],
    },
    "sqlite_master_probe": {
        "hits": [
            'db.query("SELECT name FROM sqlite_master WHERE type = \'table\' AND name = ?;", [n])',
            'db.query("SELECT count(*) FROM sqlite_master WHERE type = \'table\';")',
        ],
        "misses": ['db.query("SELECT sql FROM sqlite_master WHERE name = \'league_table\';")'],
    },
    "standings_sort_tally": {
        "hits": [
            'sql += "ORDER BY t.competition_id, t.points DESC, (t.gf - t.ga) DESC, '
            't.gf DESC, c.name ASC;"',
        ],
        "misses": [
            'sql += "ORDER BY t.competition_id, t.position;"',
            'sql += "ORDER BY points DESC, name ASC;"',
        ],
    },
    "knockout_legs_sampler": {
        "hits": [
            "var et := PoissonModel.extra_time_goals(seed, home, away)\n"
            "var pens := LeagueShootout.settle(seed, home, away)\n",
        ],
        "misses": ["var pens := LeagueShootout.settle(seed, home, away)\n"],
    },
    "continental_readers": {
        "hits": [
            "var tie := LeagueCupState.final(competition_id)",
            'var row := db.row("SELECT SUM(amount) FROM club_ledger WHERE kind = \'prize\';")',
            'var row := db.row("SELECT home_club_id FROM cup_tie UNION '
            'SELECT away_club_id FROM cup_tie;")',
            'var row := db.row("SELECT * FROM league_fixture WHERE competition_id IN (?) '
            'AND kickoff = ?;", [marks, day])',
        ],
        "misses": [
            'db.execute("INSERT INTO club_ledger (kind) VALUES (\'prize\');")',
            'var row := db.row("SELECT home_club_id FROM cup_tie WHERE competition_id = ?;")',
        ],
    },
    "constraint_oracle_plumbing": {
        "hits": [
            "static func _record(found: Array) -> void:",
            "static var _log: Dictionary = {}",
            "return ConstraintRegistry.report(scope, unique, counts)",
            "ConstraintBreaches.record(DOMAIN, found)",
        ],
        "misses": [
            "static func _finish(scope: String) -> Dictionary:",
            "func _record_form(player_id: String) -> void:",
        ],
    },
    "competition_member_writes": {
        "hits": [
            'PLDatabase.insert_many("competition_member", cols, rows, "IGNORE")',
            'db.execute("DELETE FROM competition_member WHERE member_id = ?;", [id])',
        ],
        "misses": [
            'db.rows("SELECT member_id FROM competition_member WHERE competition_id = ?;")',
            "db.execute(\"INSERT INTO club_ledger (kind) VALUES ('prize');\")",
        ],
    },
}


def self_test() -> int:
    problems: list[str] = []
    try:
        fingerprints = load_registry()
    except ValueError as exc:
        print(f"self-test FAIL: {exc}", file=sys.stderr)
        return 1
    ids = {fp["id"] for fp in fingerprints}
    for fid in sorted(ids - set(SAMPLES)):
        problems.append(f"self-test: no samples for fingerprint {fid}")
    for fp in fingerprints:
        samples = SAMPLES.get(fp["id"])
        if not samples:
            continue
        for sample in samples.get("hits", []):
            if match(fp, sample) is None:
                problems.append(
                    f"self-test: {fp['id']} missed a synthetic hit: {sample[:60]!r}"
                )
        for sample in samples.get("misses", []):
            if match(fp, sample) is not None:
                problems.append(
                    f"self-test: {fp['id']} flagged a lookalike: {sample[:60]!r}"
                )
        owner = str(fp["owners"][0])
        if not exempt(fp, owner):
            problems.append(f"self-test: {fp['id']} did not exempt its owner")
        if exempt(fp, "scripts/not/an/owner.gd"):
            problems.append(f"self-test: {fp['id']} exempted a non-owner")
    if match(fingerprints[0], "# UPDATE club_finance SET cash = 1") is not None:
        problems.append("self-test: a commented hit was still flagged")
    if new_keys({"a"}, {"a"}):
        problems.append("self-test: unchanged strays were flagged as growth")
    if new_keys({"a", "b"}, {"a"}) != ["b"]:
        problems.append("self-test: an added stray was not detected")
    if raised({"a": 3}, {"a": 5}):
        problems.append("self-test: a shrink was flagged as a raised ceiling")
    if raised({"a": 6}, {"a": 5}) != ["a"]:
        problems.append("self-test: a raised ceiling was not detected")
    if problems:
        print("\n".join(problems), file=sys.stderr)
        print(f"self-test: {len(problems)} owner case(s) wrong", file=sys.stderr)
        return 1
    print("arch-lint self-test OK (canonical-owner fingerprints).")
    return 0


if __name__ == "__main__":
    raise SystemExit(self_test())
