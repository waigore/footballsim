#!/usr/bin/env python3
"""Fail a listing surface that paints a club or player name without a door.

The product rule (UX, "Holding a club name" and the entity-door amendment):
every listing row that prints a club identity carries its country flag and a
door to the club page, and every player identity opens the player page. The
shared helper is `scripts/ui/entity_label.gd`; the flag set ships in
`assets/icons/flags/`.

The registry in `data/entity_surfaces.json` names the listing surfaces, the
exceptions still allowed to paint a raw name (each with a reason), and a budget
that may only shrink. For every registered surface this lint checks that

  1. the file uses the shared helper (`EntityLabel`), and
  2. every `items.append(...)` block that names a club or player pinpoints a
     door (`club:` / `player:` / an `EntityLabel` door) or a flag.

`--self-test` proves the rules catch a raw sample and pass the helper sample.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTRY = ROOT / "data" / "entity_surfaces.json"
HELPER = ROOT / "scripts" / "ui" / "entity_label.gd"
FLAG_DIR = ROOT / "assets" / "icons" / "flags"

NAME_KEYS = (
    "player_name",
    "seller_name",
    "buyer_name",
    "loanee_name",
    "parent_name",
    "from_name",
    "to_name",
    "manager_name",
    "club_name",
    "home_name",
    "away_name",
    "winner_name",
    "runner_up_name",
)
DOOR_TOKENS = ('"club:', '"player:', '"manager:', "EntityLabel.")

SAMPLES_BAD = """extends RefCounted

func layout(items: Array, rows: Array) -> void:
\tfor row in rows:
\t\titems.append({"id": "", "kind": "war", "row": row,
\t\t\t"rect": Rect2(0.0, 0.0, 10.0, 10.0)})
"""

SAMPLES_GOOD = """extends RefCounted

func layout(items: Array, rows: Array) -> void:
\tfor row in rows:
\t\tvar club := EntityLabel.club(str(row["buyer_id"]), str(row["buyer_name"]))
\t\titems.append({"id": club["id"], "kind": "war", "flag": club["flag"],
\t\t\t"row": row, "rect": Rect2(0.0, 0.0, 10.0, 10.0)})
"""


def append_blocks(source: str) -> list[str]:
    out: list[str] = []
    for match in re.finditer(r"items\.append\(", source):
        start = match.end() - 1
        depth = 0
        for index in range(start, len(source)):
            char = source[index]
            if char in "([{":
                depth += 1
            elif char in ")]}":
                depth -= 1
                if depth == 0:
                    out.append(source[start:index + 1])
                    break
    return out


def checks(source: str) -> list[str]:
    faults: list[str] = []
    if "EntityLabel." not in source:
        faults.append("does not use the shared entity helper (EntityLabel)")
    for block in append_blocks(source):
        if not any(key in block for key in NAME_KEYS):
            continue
        if not any(token in block for token in DOOR_TOKENS):
            faults.append("paints an entity name with no door: " + " ".join(block.split())[:90])
    return faults


def load_registry(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def registry_faults(registry: dict) -> list[str]:
    faults: list[str] = []
    surfaces = registry.get("surfaces", [])
    if not surfaces:
        faults.append("the registry lists no surfaces")
    for entry in surfaces:
        rel = str(entry.get("path", ""))
        if rel == "" or not (ROOT / rel).exists():
            faults.append(f"registry names a missing surface: {rel}")
    exceptions = registry.get("exceptions", [])
    budget = int(registry.get("exceptions_budget", 0))
    if len(exceptions) > budget:
        faults.append(
            f"exceptions grew to {len(exceptions)} over the recorded budget of {budget}"
        )
    pending = registry.get("pending", [])
    pending_budget = int(registry.get("pending_budget", 0))
    if len(pending) > pending_budget:
        faults.append(
            f"pending surfaces grew to {len(pending)} over the recorded budget of {pending_budget}"
        )
    for rel in pending:
        if not (ROOT / str(rel)).exists():
            faults.append(f"registry names a missing pending surface: {rel}")
    for entry in exceptions:
        if str(entry.get("why", "")).strip() == "":
            faults.append(f"exception {entry.get('path', '')} gives no reason")
    if not HELPER.exists():
        faults.append("the shared entity helper is missing")
    if not FLAG_DIR.is_dir() or not any(FLAG_DIR.glob("*.svg")):
        faults.append("the flag icon set is missing")
    return faults


def surface_faults(registry: dict) -> list[str]:
    faults: list[str] = []
    for entry in registry.get("surfaces", []):
        rel = str(entry.get("path", ""))
        path = ROOT / rel
        if not path.exists():
            continue
        for fault in checks(path.read_text(encoding="utf-8")):
            faults.append(f"{rel}: {fault}")
    return faults


def self_test() -> int:
    bad = checks(SAMPLES_BAD)
    good = checks(SAMPLES_GOOD)
    ok = bool(bad) and not good
    print(f"self-test: bad={'caught' if bad else 'MISSED'} good={'clean' if not good else 'FLAGGED'}")
    return 0 if ok else 1


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--registry", default=str(REGISTRY))
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    registry_file = Path(args.registry)
    if not registry_file.exists():
        print(f"missing registry: {registry_file}", file=sys.stderr)
        return 1
    registry = load_registry(registry_file)
    faults = registry_faults(registry) + surface_faults(registry)
    if faults:
        for fault in faults:
            print(f"entity-doors: {fault}", file=sys.stderr)
        return 1
    print(f"entity-doors: {len(registry.get('surfaces', []))} surfaces clean")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
