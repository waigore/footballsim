#!/usr/bin/env python3
"""Seed ratings constraints: the build-time proof over the shipped seed.

``--check``/``--plants``/``--oracle``/``--self-test`` are the shared
``constraints_registry`` pass. ``--prove`` runs C-SEED-01..05 over
``data/pl_snapshot.json`` and ``data/pl_seed.sqlite``: every non-stub club sits
in a competition band, unmatched players anchor to their club median or table
place inside that band, the shipped seed matches the rules, a ratings run is
deterministic, idempotent and only bumps ``db_version`` on request, and every
player carries a clean trimmed ``name`` and ``full_name`` (real players their
sanitized sheet full name, synthesized players a masculine pool pair).

No runtime oracle hook or Alloy model is needed: ratings are fixed at seed
build time. ``tools/seed/pl_snapshot.py verify`` calls the same audit so the
existing seed CI job fails on any violation.
"""

from __future__ import annotations

import argparse
import ast
import contextlib
import csv
import io
import json
import re
import sqlite3
import statistics
import sys
import tempfile
import unicodedata
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from constraints_registry import ROOT, main_for  # noqa: E402

sys.path.insert(0, str(ROOT / "tools" / "seed"))
import fc_ratings  # noqa: E402
import seed_player_names  # noqa: E402

SNAPSHOT_PATH = ROOT / "data" / "pl_snapshot.json"
SEED_PATH = ROOT / "data" / "pl_seed.sqlite"
SEED_SOURCE = ROOT / "tools" / "seed" / "pl_snapshot.py"
SEED_DIR = ROOT / "tools" / "seed"
INITIAL_ONLY_RE = re.compile(r"^[^\W\d_]{1,3}\.\s", re.UNICODE)
POOL_INITIAL_RE = re.compile(r"^[^\W\d_]{1,2}\.$", re.UNICODE)
FACE_COLUMNS = {
    "pace": "pac", "shooting": "sho", "passing": "pas",
    "dribbling": "dri", "defending": "def", "physic": "phy",
}
GK_COLUMNS = ("div", "han", "kic", "ref", "spd")


def _whole(value: object) -> bool:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return False
    return float(value).is_integer()


def band_problems(competitions: dict) -> list[str]:
    """C-SEED-01: every competition declares one whole-number (high, low) band."""
    problems: list[str] = []
    for cid, spec in competitions.items():
        strength = spec.get("strength") if isinstance(spec, dict) else None
        if not isinstance(strength, (tuple, list)) or len(strength) != 2:
            problems.append(f"C-SEED-01: {cid} declares no strength band")
            continue
        high, low = strength
        if not (_whole(high) and _whole(low)):
            problems.append(f"C-SEED-01: {cid} strength band is not whole numbers")
            continue
        hi, lo = int(high), int(low)
        if not 40 <= lo <= hi <= 99:
            problems.append(
                f"C-SEED-01: {cid} strength ({hi}, {lo}) breaks 40 <= low <= high <= 99")
    return problems


def _function_sources(source: str) -> dict[str, str]:
    try:
        tree = ast.parse(source)
    except SyntaxError:
        return {}
    lines = source.splitlines()
    out: dict[str, str] = {}
    for node in tree.body:
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)) and node.end_lineno:
            out[node.name] = "\n".join(lines[node.lineno - 1: node.end_lineno])
    return out


def code_problems(source_text: str) -> list[str]:
    """C-SEED-01: no default band in _rating_band, no old literals in _club_base."""
    problems: list[str] = []
    functions = _function_sources(source_text)
    band = functions.get("_rating_band")
    if band is None:
        problems.append("C-SEED-01: _rating_band is missing")
    else:
        if "COMPETITIONS" not in band or "strength" not in band:
            problems.append("C-SEED-01: _rating_band does not read COMPETITIONS strength")
        if re.search(r"\b\d+\.\d+", band):
            problems.append("C-SEED-01: _rating_band keeps a hardcoded numeric band")
        if re.search(r"get\(\s*[\"']strength[\"']\s*,", band):
            problems.append("C-SEED-01: _rating_band passes a default strength band")
    club = functions.get("_club_base")
    if club is None:
        problems.append("C-SEED-01: _club_base is missing")
    else:
        for literal in ("80.0", "66.0", "76.0"):
            if re.search(rf"\b{re.escape(literal)}\b", club):
                problems.append(f"C-SEED-01: _club_base keeps the {literal} literal")
    return problems


def _derived_card(player: dict, problems: list[str], tag: str, check_card: bool) -> int:
    role = str(player.get("role", ""))
    extras = player.get("extras") if isinstance(player.get("extras"), dict) else {}
    rep = int(extras.get("international_reputation", 1) or 1)
    subs = player.get("subs") if isinstance(player.get("subs"), dict) else {}
    card = fc_ratings.card_of(subs, role, rep)
    stored_ovr = int(player.get("ovr", -1))
    if stored_ovr != int(card["ovr"]):
        problems.append(
            f"C-SEED-04: {tag} overall {stored_ovr} does not re-derive ({card['ovr']})")
    if check_card:
        for face, column in FACE_COLUMNS.items():
            if int(player.get(column, -1)) != int(card.get(face, 0)):
                problems.append(f"C-SEED-04: {tag} {column} does not re-derive")
        stored_gk = player.get("gk") if isinstance(player.get("gk"), dict) else {}
        for key in GK_COLUMNS:
            if int(stored_gk.get(key, -1)) != int(card["gk"].get(key, 0)):
                problems.append(f"C-SEED-04: {tag} gk.{key} does not re-derive")
    return int(card["ovr"])


def seed_problems(
    snapshot: dict,
    competitions: dict,
    seed_module,
    label: str = "snapshot",
    check_card: bool = True,
    check_club_base: bool = True,
) -> list[str]:
    """C-SEED-02/03/04 over one seed-shaped snapshot (JSON or SQLite)."""
    problems: list[str] = []
    table = snapshot.get("table", []) or []
    positions: dict[str, int] = {}
    sizes: dict[str, int] = {}
    for row in table:
        position = int(row.get("position", 0))
        club_id = str(row.get("club_id", ""))
        if position > 0 and club_id:
            positions[club_id] = position
            cid = str(row.get("competition_id", "PL"))
            sizes[cid] = max(sizes.get(cid, 0), position)
    for club in snapshot.get("clubs", []):
        club_id = str(club.get("id", ""))
        if int(club.get("stub", 0)):
            for player in club.get("players", []):
                _derived_card(player, problems, f"{label}/{club_id}/{player.get('id', '?')}",
                              check_card)
            continue
        cid = str(club.get("competition_id", "PL"))
        band = competitions.get(cid, {}).get("strength") if cid in competitions else None
        if not isinstance(band, (tuple, list)) or len(band) != 2 \
                or not _whole(band[0]) or not _whole(band[1]):
            problems.append(
                f"C-SEED-01: {label} {club_id} competition {cid} has no strength band")
            for player in club.get("players", []):
                _derived_card(player, problems, f"{label}/{club_id}/{player.get('id', '?')}",
                              check_card)
            continue
        high, low = int(band[0]), int(band[1])
        matched: list[int] = []
        unmatched: list[dict] = []
        for player in club.get("players", []):
            ovr = _derived_card(player, problems, f"{label}/{club_id}/{player.get('id', '?')}",
                                check_card)
            if int(player.get("ratings_matched", 0)):
                matched.append(ovr)
                if check_club_base and "club_base" in player:
                    problems.append(
                        f"C-SEED-04: {label}/{club_id}/{player.get('id', '?')} "
                        "keeps a club_base while matched")
            else:
                unmatched.append({**player, "_ovr": ovr})
        anchor = seed_module._club_base(snapshot, club, matched)
        for player in unmatched:
            pid = player.get("id", "?")
            tag = f"{label}/{club_id}/{pid}"
            ovr = int(player["_ovr"])
            if not low <= ovr <= high:
                problems.append(
                    f"C-SEED-02: {tag} overall {ovr} is outside {cid} band {low}..{high}")
            if abs(ovr - anchor) > 3:
                problems.append(
                    f"C-SEED-02: {tag} overall {ovr} is {ovr - anchor:+.1f} from anchor {anchor}")
            wobble = seed_module._wobble(str(player.get("name", "")))
            target = seed_module._clamp(
                fc_ratings.half_up(anchor) + wobble, low, high)
            if ovr != target:
                problems.append(
                    f"C-SEED-02: {tag} overall {ovr} is not the target {target}")
            if check_club_base:
                stored = player.get("club_base")
                if stored is None or abs(float(stored) - anchor) > 1e-9:
                    problems.append(
                        f"C-SEED-04: {tag} club_base {stored} is not anchor {anchor}")
        if len(matched) >= 5 and unmatched:
            values = [int(player["_ovr"]) for player in unmatched]
            mean = sum(values) / float(len(values))
            mid = statistics.median(values)
            if abs(mean - anchor) > 3 or abs(mid - anchor) > 3:
                problems.append(
                    f"C-SEED-03: {label}/{club_id} unmatched mean {mean:.1f} / median {mid} "
                    f"miss anchor {anchor} by more than 3")
            matched_mid = statistics.median(matched)
            if low <= matched_mid <= high \
                    and (abs(mean - matched_mid) > 3 or abs(mid - matched_mid) > 3):
                problems.append(
                    f"C-SEED-03: {label}/{club_id} unmatched mean {mean:.1f} / median {mid} "
                    f"miss matched median {matched_mid} by more than 3")
    return problems


def _sheet_name_index(sheet: list[dict], seed_module) -> dict:
    """Sanitized sheet long/short names for the C-SEED-05 matched-player proof."""
    every_long: set[str] = set()
    every_short: set[str] = set()
    short_with_long: set[str] = set()
    for row in sheet:
        entry = seed_module.sheet_player(row)
        if entry is None:
            continue
        long_name = seed_module.sanitize_full_name(entry["long_name"])
        short_name = seed_module.sanitize_full_name(entry["short_name"])
        if short_name:
            every_short.add(short_name)
        if long_name:
            every_long.add(long_name)
            if short_name:
                short_with_long.add(short_name)
    return {"long": every_long, "short": every_short, "short_with_long": short_with_long}


def _text_field_problems(tag: str, field: str, value: str) -> list[str]:
    problems: list[str] = []
    if value == "":
        return [f"C-SEED-05: {tag} empty {field}"]
    if value != value.strip():
        problems.append(f"C-SEED-05: {tag} {field} has leading or trailing whitespace")
    if "  " in value:
        problems.append(f"C-SEED-05: {tag} {field} has repeated internal spaces")
    for ch in value:
        category = unicodedata.category(ch)
        if category in ("Cc", "Cf", "Cs"):
            problems.append(f"C-SEED-05: {tag} {field} carries a control or format character")
            break
        if category.startswith("L") and "LATIN" not in unicodedata.name(ch, ""):
            problems.append(f"C-SEED-05: {tag} {field} carries a non-Latin script character")
            break
    return problems


def name_problems(
    snapshot: dict,
    seed_module,
    label: str = "snapshot",
    sheet_index: dict | None = None,
    club_kinds: dict[str, bool] | None = None,
) -> list[str]:
    """C-SEED-05: clean, full, pool-conforming player names across one seed view."""
    problems: list[str] = []
    for club in snapshot.get("clubs", []):
        club_id = str(club.get("id", ""))
        if club_kinds is not None and club_id in club_kinds:
            synthesized = bool(club_kinds[club_id])
        elif club_kinds is not None:
            synthesized = bool(int(club.get("stub", 0)))
        else:
            synthesized = bool(seed_module.is_synthesized_club(club))
        seen_names: set[str] = set()
        seen_full: set[str] = set()
        for player in club.get("players", []):
            pid = player.get("id", "?")
            tag = f"{label}/{club_id}/{pid}"
            name = str(player.get("name", "") or "")
            full_name = str(player.get("full_name", "") or "")
            problems.extend(_text_field_problems(tag, "name", name))
            problems.extend(_text_field_problems(tag, "full_name", full_name))
            if len(name) > 32:
                problems.append(f"C-SEED-05: {tag} name is longer than 32 characters")
            if synthesized:
                if len(full_name) > 64:
                    problems.append(f"C-SEED-05: {tag} full_name is longer than 64 characters")
                if INITIAL_ONLY_RE.match(full_name):
                    problems.append(f"C-SEED-05: {tag} synthesized full_name is initial-only")
                nationality = str(player.get("nationality") or club.get("country") or "")
                if not seed_player_names.pair_valid_for_pool(name, full_name, nationality):
                    problems.append(
                        f"C-SEED-05: {tag} synthesized pair {name!r} / {full_name!r} "
                        f"is not pool-conforming for {nationality!r}")
                normal_name = seed_player_names.normalise(name)
                normal_full = seed_player_names.normalise(full_name)
                if normal_name in seen_names:
                    problems.append(f"C-SEED-05: {tag} duplicate intra-club name {name!r}")
                if normal_full in seen_full:
                    problems.append(f"C-SEED-05: {tag} duplicate intra-club full_name {full_name!r}")
                seen_names.add(normal_name)
                seen_full.add(normal_full)
            elif int(player.get("ratings_matched", 0)) and sheet_index is not None:
                short_name = seed_module.sanitize_full_name(name)
                fallback_ok = (
                    short_name not in sheet_index["short_with_long"]
                    and (
                        full_name == short_name
                        or full_name == seed_module.sanitize_full_name(
                            str(player.get("espn_full_name", "") or ""))
                    )
                )
                if not fallback_ok and full_name not in sheet_index["long"]:
                    problems.append(
                        f"C-SEED-05: {tag} matched player full_name {full_name!r} "
                        "is not a sanitized sheet long_name")
    return problems


def pool_source_problems() -> list[str]:
    """C-SEED-05: no seed pool module keeps a bare-initial name array."""
    problems: list[str] = []
    if not SEED_DIR.is_dir():
        return problems
    for path in sorted(SEED_DIR.glob("*.py")):
        try:
            tree = ast.parse(path.read_text(encoding="utf-8"))
        except (SyntaxError, OSError):
            continue
        found: list[str] = []
        for node in ast.walk(tree):
            if not isinstance(node, (ast.List, ast.Tuple, ast.Set)):
                continue
            values = [
                str(element.value) for element in node.elts
                if isinstance(element, ast.Constant) and isinstance(element.value, str)
            ]
            hits = [value for value in values if POOL_INITIAL_RE.match(value.strip())]
            if len(hits) >= 2:
                found = hits[:6]
                break
        if found:
            problems.append(
                f"C-SEED-05: {path.name} retains a bare-initial name array "
                f"({', '.join(found)})")
    return problems


def _sqlite_snapshot(db_path: Path) -> tuple[dict, dict]:
    with sqlite3.connect(f"file:{db_path}?mode=ro", uri=True) as db:
        meta = dict(db.execute("SELECT key, value FROM metadata").fetchall())
        clubs: dict[str, dict] = {}
        for cid, competition_id, stub, country in db.execute(
                "SELECT id, competition_id, stub, country FROM club;").fetchall():
            clubs[str(cid)] = {
                "id": str(cid), "competition_id": str(competition_id),
                "stub": int(stub), "country": str(country or ""), "players": [],
            }
        for row in db.execute(
                "SELECT id, club_id, name, full_name, role, ovr, pac, sho, pas, dri, "
                "def, phy, gk_div, gk_han, gk_kic, gk_ref, gk_spd, subs, extras, "
                "ratings_matched, espn_id, nationality, date_of_birth "
                "FROM player;").fetchall():
            club = clubs.get(str(row[1]))
            if club is None:
                continue
            club["players"].append({
                "id": str(row[0]), "name": str(row[2]), "full_name": str(row[3]),
                "role": str(row[4]),
                "ovr": int(row[5]), "pac": int(row[6]), "sho": int(row[7]),
                "pas": int(row[8]), "dri": int(row[9]), "def": int(row[10]),
                "phy": int(row[11]),
                "gk": {
                    "div": int(row[12] or 0), "han": int(row[13] or 0),
                    "kic": int(row[14] or 0), "ref": int(row[15] or 0),
                    "spd": int(row[16] or 0),
                },
                "subs": json.loads(row[17] or "{}"),
                "extras": json.loads(row[18] or "{}"),
                "ratings_matched": int(row[19]),
                "espn_id": str(row[20] or ""),
                "nationality": str(row[21] or ""),
                "date_of_birth": str(row[22] or ""),
            })
        table = [
            {"club_id": str(row[0]), "competition_id": str(row[1]), "position": int(row[2])}
            for row in db.execute(
                "SELECT club_id, competition_id, position FROM table_row;").fetchall()
        ]
    return {"clubs": list(clubs.values()), "table": table}, meta


def _ratings_run_problems(snapshot: dict, sheet: list[dict], seed_module) -> list[str]:
    """C-SEED-04/05: stub clubs unchanged, stale club_base ignored, re-run identical."""
    problems: list[str] = []
    import copy
    work = {"clubs": copy.deepcopy(snapshot.get("clubs", [])),
            "table": snapshot.get("table", [])}
    stub_before: dict[str, list[tuple]] = {}
    for club in work["clubs"]:
        club_id = str(club.get("id", ""))
        if int(club.get("stub", 0)):
            stub_before[club_id] = [
                (json.dumps(player.get("subs"), sort_keys=True), player.get("club_base"),
                 str(player.get("name", "")), str(player.get("full_name", "")))
                for player in club["players"]
            ]
        else:
            for index, player in enumerate(club["players"]):
                player["club_base"] = float(9000 + index)
    seed_module.remap_ratings(work, sheet)
    shipped = {
        str(player["id"]): (json.dumps(player.get("subs"), sort_keys=True),
                            int(player.get("ovr", -1)), player.get("club_base"),
                            str(player.get("name", "")), str(player.get("full_name", "")))
        for club in snapshot.get("clubs", []) for player in club["players"]
    }
    for club in work["clubs"]:
        club_id = str(club.get("id", ""))
        if int(club.get("stub", 0)):
            after = [
                (json.dumps(player.get("subs"), sort_keys=True), player.get("club_base"),
                 str(player.get("name", "")), str(player.get("full_name", "")))
                for player in club["players"]
            ]
            if after != stub_before.get(club_id):
                problems.append(
                    f"C-SEED-04: stub club {club_id} did not keep its authored subs/club_base")
            continue
        for player in club["players"]:
            pid = str(player["id"])
            key = (json.dumps(player.get("subs"), sort_keys=True),
                   int(player.get("ovr", -1)), player.get("club_base"),
                   str(player.get("name", "")), str(player.get("full_name", "")))
            if pid not in shipped or shipped[pid] != key:
                problems.append(
                    f"C-SEED-04: re-running ratings changed {club_id}/{pid}")
    return problems


def _probe_sheet(sheet: list[dict], path: Path) -> None:
    header = list(sheet[0].keys()) if sheet else []
    rows: list[dict] = []
    clubs: list[dict] = []
    template = dict(sheet[0]) if sheet else {}
    for cid, club_id, club_name in (
            ("PL", "T-PL1", "Probe Alpha"),
            ("LL", "T-LL1", "Probe Beta"),
            ("BL", "T-BL1", "Probe Gamma")):
        squad: list[dict] = []
        for index in range(11):
            short = f"P. {club_name.split()[1]}{index}"
            row = dict(template)
            row["player_id"] = f"probe-{cid}-{index}"
            row["short_name"] = short
            row["long_name"] = short
            row["club_name"] = club_name
            row["dob"] = ""
            row["player_positions"] = "CAM"
            row["overall"] = "70"
            row["international_reputation"] = "1"
            rows.append(row)
            squad.append({
                "id": row["player_id"], "name": short, "role": "CAM",
                "pos": "CAM", "squad": "starter",
                "espn_id": f"probe-{cid}-{index}", "nationality": "England",
                "date_of_birth": "1990-01-01",
            })
        clubs.append({
            "id": club_id, "name": club_name, "competition_id": cid,
            "stub": 0, "players": squad,
        })
    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=header)
        writer.writeheader()
        writer.writerows(rows)
    snapshot_path = path.with_name("snapshot.json")
    snapshot_path.write_text(json.dumps({
        "db_version": 7, "schema_version": 3, "season_label": "2026-27",
        "source": "probe", "ratings_source": "", "clubs": clubs, "table": [],
    }), encoding="utf-8")


def _db_version_problems(sheet: list[dict], seed_module) -> list[str]:
    """C-SEED-04: db_version changes only with --bump-version."""
    problems: list[str] = []
    if not sheet:
        return ["C-SEED-04: the ratings sheet is empty"]
    with tempfile.TemporaryDirectory() as scratch:
        path = Path(scratch) / "sheet.csv"
        _probe_sheet(sheet, path)
        snapshot_path = path.with_name("snapshot.json")
        for bump, expected in ((False, 7), (True, 8), (False, 8)):
            args = argparse.Namespace(
                snapshot=snapshot_path, sheet=str(path), bump_version=bump)
            try:
                with contextlib.redirect_stdout(io.StringIO()):
                    code = seed_module.cmd_ratings(args)
            except SystemExit as error:
                problems.append(f"C-SEED-04: ratings probe exited: {error}")
                return problems
            if code != 0:
                problems.append(f"C-SEED-04: ratings probe returned {code}")
                return problems
            got = int(json.loads(snapshot_path.read_text(encoding="utf-8"))["db_version"])
            if got != expected:
                problems.append(
                    f"C-SEED-04: ratings with bump_version={bump} left db_version {got}, "
                    f"expected {expected}")
    return problems


def unit_checks(seed_module) -> list[str]:
    """C-SEED-05: Python unit checks for sanitize_full_name and seed_player_names."""
    problems: list[str] = []
    cases = (
        ("Achraf Hakimi Mouhأشرف حكيمي", "Achraf Hakimi Mouh"),
        ("Sergej Milinković-SavićСергеј Милинковић-Савић", "Sergej Milinković-Savić"),
        ("Heung-min Son손흥민 孙兴慜", "Heung-min Son"),
        ("Khvicha Kvaratskheliaხვიჩა კვარაცხელია", "Khvicha Kvaratskhelia"),
        ("  -·'.Test  .-  ", "Test"),
        ("Test\u200bName\u00ad Jr.", "TestName Jr."),
        ("Jean-Luc N'Golo Kanté", "Jean-Luc N'Golo Kanté"),
        ("Łukasz ț ș č ř ğ ı ş ć đ", "Łukasz ț ș č ř ğ ı ş ć đ"),
    )
    for raw, expected in cases:
        got = seed_module.sanitize_full_name(raw)
        if got != expected:
            problems.append(
                f"C-SEED-05: sanitize_full_name({raw!r}) = {got!r}, expected {expected!r}")
    for problem in seed_player_names.self_test():
        problems.append(f"C-SEED-05: {problem}")
    return problems


def audit_snapshot(
    snapshot: dict,
    competitions: dict,
    seed_module,
    source_text: str | None = None,
    db_path: Path | None = None,
    sheet: list[dict] | None = None,
    check_run: bool = True,
) -> list[str]:
    """The shared C-SEED-01..05 predicate audit used by --prove and verify."""
    problems: list[str] = []
    if source_text is not None:
        problems.extend(band_problems(competitions))
        problems.extend(code_problems(source_text))
        problems.extend(pool_source_problems())
    synth_map = {
        str(club.get("id", "")): bool(seed_module.is_synthesized_club(club))
        for club in snapshot.get("clubs", [])
    }
    sheet_index = _sheet_name_index(sheet, seed_module) if sheet else None
    problems.extend(seed_problems(snapshot, competitions, seed_module, label="snapshot"))
    problems.extend(name_problems(
        snapshot, seed_module, "snapshot", sheet_index=sheet_index))
    if db_path is not None and db_path.is_file():
        db_snapshot, meta = _sqlite_snapshot(db_path)
        problems.extend(seed_problems(
            db_snapshot, competitions, seed_module, label="sqlite",
            check_card=True, check_club_base=False))
        problems.extend(name_problems(
            db_snapshot, seed_module, "sqlite", sheet_index=sheet_index,
            club_kinds=synth_map))
        if str(meta.get("db_version")) != str(snapshot.get("db_version")):
            problems.append(
                f"C-SEED-04: sqlite db_version {meta.get('db_version')} does not match "
                f"snapshot {snapshot.get('db_version')}")
    elif db_path is not None:
        problems.append(f"C-SEED-04: missing {db_path}")
    if check_run and sheet:
        problems.extend(_ratings_run_problems(snapshot, sheet, seed_module))
        problems.extend(_db_version_problems(sheet, seed_module))
    return problems


def _load_seed_module():
    seed_dir = str(ROOT / "tools" / "seed")
    if seed_dir not in sys.path:
        sys.path.insert(0, seed_dir)
    import importlib
    return importlib.import_module("pl_snapshot")


def prove() -> int:
    problems: list[str] = []
    if not SNAPSHOT_PATH.is_file():
        problems.append(f"C-SEED-01: {SNAPSHOT_PATH} is missing")
    if not SEED_PATH.is_file():
        problems.append(f"C-SEED-04: {SEED_PATH} is missing")
    if not SEED_SOURCE.is_file():
        problems.append(f"C-SEED-01: {SEED_SOURCE} is missing")
    if problems:
        print("\n".join(f"FAIL {p}" for p in problems), file=sys.stderr)
        return 1
    seed_module = _load_seed_module()
    snapshot = json.loads(SNAPSHOT_PATH.read_text(encoding="utf-8"))
    sheet = seed_module.sheet_rows(seed_module.RATINGS_SHEET)
    source_text = SEED_SOURCE.read_text(encoding="utf-8")
    problems.extend(audit_snapshot(
        snapshot, seed_module.COMPETITIONS, seed_module,
        source_text=source_text, db_path=SEED_PATH, sheet=sheet, check_run=True))
    problems.extend(unit_checks(seed_module))
    for problem in problems:
        print(f"FAIL {problem}", file=sys.stderr)
    if problems:
        return 1
    print(
        f"proved C-SEED-01..05 over {len(snapshot.get('clubs', []))} clubs, "
        f"{len(snapshot.get('table', []))} table rows and {len(sheet)} sheet rows")
    return 0


def main(argv: list[str] | None = None) -> int:
    argv = list(sys.argv[1:] if argv is None else argv)
    if "--prove" in argv:
        rest = [part for part in argv if part != "--prove"]
        if any(part not in ("--print-summary",) for part in rest):
            return main_for("seed-ratings", rest)
        return prove()
    return main_for("seed-ratings", argv)


if __name__ == "__main__":
    sys.exit(main())
