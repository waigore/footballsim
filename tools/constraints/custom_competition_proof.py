"""C-SETUP-11 data proof: a Python mirror of the custom competition schema.

The mirror covers the header, identity, link modes (including custom parents and
loops), pyramid-boundary counts, league participant counts and uniqueness, and
cup round arithmetic. It runs over the shipped ``data/custom_competition_example.json``
and every ``custom_competition`` plant, which patches that example.
"""

from __future__ import annotations

import json
import re
from pathlib import Path

TAG = "C-SETUP-11"
FORMAT = "footballsim.custom_competition"
VERSION = 1
KINDS = ("league", "cup", "supercup")
MODES = ("standalone", "attach_below", "replace_tier")
PARTICIPANT_KINDS = ("custom_club", "existing_club", "inline_club")
TOP_KEYS = ("promotion_places", "promotion_playoff_places")
BOTTOM_KEYS = ("relegation_places", "relegation_playoff_places", "playout_places")
CONTINENTAL_KEYS = ("ucl_places", "uel_places", "uecl_places", "europe_playoff_places")
CUSTOM = "custom:"
UUID_RE = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")
CODE_RE = re.compile(r"^[A-Z0-9]{2,5}$")


def whole_in(value: object, low: int, high: int) -> bool:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return False
    return float(value).is_integer() and low <= int(value) <= high


FINANCE_KEYS = ("cash", "revenue_base", "wage_budget", "reputation")


def finance_problems(raw: object, label: str) -> list[str]:
    if raw is None:
        return []
    if not isinstance(raw, dict):
        return [f"{TAG}: {label}: must be an object"]
    problems: list[str] = []
    for key in FINANCE_KEYS:
        value = raw.get(key)
        if value is None:
            continue
        low = 1 if key == "reputation" else 0
        high = 99 if key == "reputation" else 1000000000000
        if not whole_in(value, low, high):
            problems.append(
                f"{TAG}: {label}.{key}: must be empty or a whole number {low} to {high}")
    return problems


def slot_ref(slot: object) -> str:
    if not isinstance(slot, dict):
        return ""
    kind = slot.get("kind")
    if kind == "custom_club":
        return str(slot.get("custom_club_id", ""))
    if kind == "existing_club":
        return str(slot.get("club_id", ""))
    if kind == "inline_club" and isinstance(slot.get("club"), dict):
        return str(slot["club"].get("id", ""))
    return ""


def _header(doc: dict, stem: str) -> list[str]:
    if doc.get("format") != FORMAT:
        return [f"{TAG}: {stem} has the wrong format"]
    if not whole_in(doc.get("version"), 1, VERSION):
        return [f"{TAG}: {stem} has an unsupported version"]
    comp_id = str(doc.get("id", ""))
    if not UUID_RE.match(comp_id) or comp_id != stem:
        return [f"{TAG}: {stem} id {comp_id} is not a UUID v4 matching the file name"]
    if doc.get("kind") not in KINDS:
        return [f"{TAG}: {stem} kind {doc.get('kind')} is unknown"]
    identity = doc.get("identity")
    if not isinstance(identity, dict) or not CODE_RE.match(str(identity.get("code", ""))):
        return [f"{TAG}: {stem} identity is missing or has a bad code"]
    if not isinstance(doc.get("rules"), dict):
        return [f"{TAG}: {stem} has no rules"]
    return []


def _parent_loop(doc: dict, library: dict) -> bool:
    seen = {str(doc.get("id", ""))}
    cursor = doc
    while isinstance(cursor, dict):
        parent = str((cursor.get("link") or {}).get("parent", ""))
        if not parent.startswith(CUSTOM):
            return False
        nxt = parent[len(CUSTOM):]
        if nxt in seen:
            return True
        seen.add(nxt)
        cursor = library.get(nxt)
    return False


def _link(doc: dict, stem: str, chains: dict, library: dict) -> tuple[list[str], bool, bool]:
    link = doc.get("link")
    if not isinstance(link, dict) or link.get("mode") not in MODES:
        return [f"{TAG}: {stem} link mode is missing or unknown"], False, False
    mode = link["mode"]
    parent = str(link.get("parent", ""))
    replaces = str(link.get("replaces", ""))
    if doc.get("kind") != "league" and mode != "standalone":
        return [f"{TAG}: {stem} a {doc.get('kind')} cannot join a pyramid"], False, False
    if (parent and mode != "attach_below") or (replaces and mode != "replace_tier"):
        return [f"{TAG}: {stem} link names a parent or tier its mode does not use"], False, False
    bottoms = {chain[-1] for chain in chains.values() if chain}
    tiers = {tier: index for chain in chains.values() for index, tier in enumerate(chain)}
    if mode == "replace_tier":
        if replaces not in tiers:
            return [f"{TAG}: {stem} replaces {replaces}, not a shipped tier"], False, False
        return [], tiers[replaces] > 0, replaces not in bottoms
    if mode == "standalone":
        return [], False, False
    if parent.startswith(CUSTOM):
        other = library.get(parent[len(CUSTOM):])
        if not isinstance(other, dict) or other.get("kind") != "league":
            return [f"{TAG}: {stem} parent {parent} is not a saved custom league"], True, False
        if _parent_loop(doc, library):
            return [f"{TAG}: {stem} the custom pyramid loops"], True, False
        return [], True, False
    if parent not in bottoms:
        return [f"{TAG}: {stem} parent {parent} is not a bottom tier"], True, False
    return [], True, False


def _has_child(doc: dict, library: dict) -> bool:
    own = CUSTOM + str(doc.get("id", ""))
    return any(isinstance(other, dict) and (other.get("link") or {}).get("parent") == own
               for key, other in library.items() if key != doc.get("id"))


def _league(doc: dict, stem: str, parent: bool, child: bool) -> list[str]:
    rules = doc["rules"]
    problems: list[str] = []
    clubs = rules.get("clubs")
    if not whole_in(clubs, 2, 40):
        return [f"{TAG}: {stem} rules.clubs {clubs} is outside 2..40"]
    groups = int(rules.get("groups", 1)) if whole_in(rules.get("groups", 1), 1, 8) else 0
    if groups == 0:
        return [f"{TAG}: {stem} rules.groups is outside 1..8"]
    slots = doc.get("participants")
    if not isinstance(slots, list) or len(slots) != int(clubs) * groups:
        problems.append(f"{TAG}: {stem} needs {int(clubs) * groups} participants")
    if not parent and any(int(rules.get(key, 0)) for key in TOP_KEYS):
        problems.append(f"{TAG}: {stem} promotes with no league above")
    if not child and any(int(rules.get(key, 0)) for key in BOTTOM_KEYS):
        problems.append(f"{TAG}: {stem} relegates with no league below")
    if (doc.get("link") or {}).get("mode") != "replace_tier" \
            and any(int(rules.get(key, 0)) for key in CONTINENTAL_KEYS):
        problems.append(f"{TAG}: {stem} keeps continental places without replacing a tier")
    top = sum(int(rules.get(key, 0)) for key in TOP_KEYS)
    bottom = sum(int(rules.get(key, 0)) for key in BOTTOM_KEYS)
    if top + bottom > int(clubs):
        problems.append(f"{TAG}: {stem} moves {top + bottom} clubs out of {clubs}")
    if not whole_in(rules.get("win_points"), 1, 5):
        problems.append(f"{TAG}: {stem} rules.win_points is outside 1..5")
    return problems


def _cup(doc: dict, stem: str) -> list[str]:
    rules = doc["rules"]
    rounds = rules.get("rounds")
    entrants = rules.get("entrants")
    if not isinstance(rounds, list) or not rounds or not isinstance(entrants, dict):
        return [f"{TAG}: {stem} has no rounds or entrants"]
    if rules.get("europe", {}) != {}:
        return [f"{TAG}: {stem} a custom cup earns continental places"]
    alive = 0
    for index, row in enumerate(rounds):
        field = alive + int(entrants.get(str(row.get("id", "")), 0))
        if field < 2 or field % 2:
            return [f"{TAG}: {stem} rounds[{index}] cannot pair {field} clubs"]
        if "ties" in row and int(row["ties"]) * 2 != field:
            return [f"{TAG}: {stem} rounds[{index}] ties do not match {field} clubs"]
        alive = field // 2
    if alive != 1:
        return [f"{TAG}: {stem} the last round is not a single final"]
    return []


def _participants(doc: dict, stem: str) -> list[str]:
    seen: set[str] = set()
    problems: list[str] = []
    for index, slot in enumerate(doc.get("participants") or []):
        ref = slot_ref(slot)
        if not isinstance(slot, dict) or slot.get("kind") not in PARTICIPANT_KINDS or not ref:
            problems.append(f"{TAG}: {stem} participants[{index}] is not a known club slot")
            continue
        if ref in seen:
            problems.append(f"{TAG}: {stem} participants[{index}] repeats {ref}")
        seen.add(ref)
        if "claim" in slot and slot.get("kind") != "existing_club":
            problems.append(f"{TAG}: {stem} participants[{index}] claims a non-shipped club")
        if slot.get("kind") == "existing_club":
            if "finance_overrides" in slot:
                problems.append(
                    f"{TAG}: {stem} participants[{index}].finance_overrides: only custom or "
                    "inline clubs can have finance overrides")
        else:
            problems.extend(finance_problems(slot.get("finance_overrides"),
                                             f"{stem} participants[{index}].finance_overrides"))
    return problems


def competition_problems(doc: object, stem: str, chains: dict, library: dict) -> list[str]:
    if not isinstance(doc, dict):
        return [f"{TAG}: {stem} is not a JSON object"]
    head = _header(doc, stem)
    if head:
        return head
    problems, parent, child = _link(doc, stem, chains, library)
    if problems:
        return problems
    child = child or _has_child(doc, library)
    if doc["kind"] == "league":
        problems.extend(_league(doc, stem, parent, child))
    else:
        problems.extend(_cup(doc, stem))
    problems.extend(_participants(doc, stem))
    return problems


def plant_problems(spec: dict, example: dict, chains: dict, patched) -> list[str]:
    docs = [(str(spec.get("file", example.get("id", ""))), patched(example,
                                                                  spec.get("patch", [])))]
    for other in spec.get("others", []):
        docs.append((str(other.get("file", "")), patched(example, other.get("patch", []))))
    library = {stem: doc for stem, doc in docs
               if isinstance(doc, dict) and doc.get("id") == stem}
    problems: list[str] = []
    for stem, doc in docs:
        problems.extend(competition_problems(doc, stem, chains, library))
    ids = [doc.get("id") for _, doc in docs if isinstance(doc, dict)]
    if len(ids) != len(set(ids)):
        problems.append(f"{TAG}: two files share one id")
    return problems


def load_example(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))
