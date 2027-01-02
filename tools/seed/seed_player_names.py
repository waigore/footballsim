#!/usr/bin/env python3
"""Nationality-aware masculine seed names (Python mirror of PlayerNameGen).

Reads the upgraded ``data/youth_names.json`` pools and cultural profiles and
resolves AFC regional pools (``afc_seed_data``) and the pan-European fallback
(``uefa_seed_data``) for associations that declare no pool of their own. Every
pair is deterministic from ``(club_key, slot, salt)``, fits the ``name`` (32)
and ``full_name`` (64) caps, and is strictly masculine with no bare-initial
full name.
"""

from __future__ import annotations

import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
NAMES_PATH = ROOT / "data" / "youth_names.json"
NATIONALITIES_PATH = ROOT / "data" / "nationalities.json"

NAME_MAX = 32
FULL_MAX = 64

PROFILES = (
    "western_single",
    "hispanic_dual",
    "lusophone",
    "east_asian_western_order",
    "east_asian_family_first",
)

_HISPANIC = {
    "Spain", "Colombia", "Ecuador", "Chile", "Paraguay", "Peru", "Bolivia",
    "Venezuela", "Argentina", "Uruguay",
}
_LUSOPHONE = {"Brazil", "Portugal"}
_BARE_INITIAL_RE = re.compile(r"^[^\W\d_]{1,3}\.$", re.UNICODE)

_DATA: dict | None = None


def _seed_modules():
    here = str(Path(__file__).resolve().parent)
    if here not in sys.path:
        sys.path.insert(0, here)
    import afc_seed_data
    import uefa_seed_data
    return afc_seed_data, uefa_seed_data


def _usable_first(value: object) -> str:
    text = " ".join(str(value or "").split())
    if not text or text.endswith(".") or _BARE_INITIAL_RE.match(text):
        return ""
    if len(text.strip(".")) <= 1:
        return ""
    return text


def _usable_last(value: object) -> str:
    return " ".join(str(value or "").split())


def _infer_profile(key: str) -> str:
    if key in _HISPANIC:
        return "hispanic_dual"
    if key in _LUSOPHONE:
        return "lusophone"
    if key == "Japan":
        return "east_asian_western_order"
    if key == "South Korea":
        return "east_asian_family_first"
    return "western_single"


def _prepare_pool(key: str, raw: dict) -> dict:
    profile = str(raw.get("profile") or _infer_profile(key))
    firsts = [_usable_first(item) for item in raw.get("first", [])]
    firsts = [item for item in firsts if item]
    lasts = [_usable_last(item) for item in raw.get("last", [])]
    lasts = [item for item in lasts if item]
    pool: dict = {
        "key": key,
        "profile": profile,
        "first": firsts,
        "last": lasts,
    }
    mononyms = []
    for entry in raw.get("mononyms", []) or []:
        if not isinstance(entry, dict):
            continue
        name = " ".join(str(entry.get("name") or "").split())
        first = _usable_first(entry.get("first"))
        if name and first:
            mononyms.append({"name": name, "first": first})
    if mononyms:
        pool["mononyms"] = mononyms
    for field in ("dual_share", "mononym_share", "two_word_share"):
        if field in raw and raw[field] is not None:
            pool[field] = float(raw[field])
    if profile == "hispanic_dual" and "dual_share" not in pool:
        pool["dual_share"] = 0.40 if key in ("Argentina", "Uruguay") else 1.0
    if profile == "lusophone":
        if key == "Brazil":
            pool.setdefault("mononym_share", 0.27)
            pool.setdefault("two_word_share", 0.18)
        elif key == "Portugal":
            pool.setdefault("mononym_share", 0.06)
            pool.setdefault("two_word_share", 0.14)
        else:
            pool.setdefault("mononym_share", 0.0)
            pool.setdefault("two_word_share", 0.0)
    return pool


def _load() -> dict:
    global _DATA
    if _DATA is not None:
        return _DATA
    afc, uefa = _seed_modules()
    raw_pools = json.loads(NAMES_PATH.read_text(encoding="utf-8"))
    default_pool = _prepare_pool("Default", raw_pools.get("Default", {}))
    if not default_pool["first"] or not default_pool["last"]:
        raise SystemExit("data/youth_names.json: the Default pool has no usable names")
    pools = {}
    for key, raw in raw_pools.items():
        if not isinstance(raw, dict):
            continue
        pool = _prepare_pool(key, raw)
        if not pool["first"]:
            pool["first"] = list(default_pool["first"])
        if not pool["last"]:
            pool["last"] = list(default_pool["last"])
        pools[key] = pool
    lower_keys = {key.lower(): key for key in pools}
    code_alias: dict[str, str] = {}
    for key, pool in pools.items():
        for code in raw_pools.get(key, {}).get("codes", []) or []:
            code_alias.setdefault(str(code).upper(), key)
    document = json.loads(NATIONALITIES_PATH.read_text(encoding="utf-8"))
    name_to_code: dict[str, str] = {}
    code_to_name: dict[str, str] = {}
    for row in document.get("rows", []):
        code = str(row.get("code") or "").strip()
        name = str(row.get("name") or "").strip()
        if not code:
            continue
        code_to_name[code] = name
        name_to_code[code.lower()] = code
        name_to_code[name.lower()] = code
    afc_pools = {}
    afc_name_to_pool = {}
    for iso, raw in afc.NAME_POOLS.items():
        pool = _prepare_pool(iso, raw)
        if not pool["first"] or not pool["last"]:
            pool["first"] = pool["first"] or list(default_pool["first"])
            pool["last"] = pool["last"] or list(default_pool["last"])
        afc_pools[iso.upper()] = pool
    for iso, display in afc.NATIONALITY.items():
        pool = afc_pools.get(iso.upper())
        if pool is not None:
            afc_name_to_pool[display.lower()] = pool
    uefa_pool = _prepare_pool("UEFA", uefa.STUB_NAMES)
    uefa_pool["profile"] = "western_single"
    if not uefa_pool["first"]:
        uefa_pool["first"] = list(default_pool["first"])
    uefa_codes = {str(code).upper() for code, _name in uefa.ASSOCIATIONS.values()}
    uefa_names = {str(name).lower() for _code, name in uefa.ASSOCIATIONS.values()}
    uefa_names.add("czech republic")
    _DATA = {
        "pools": pools,
        "default": default_pool,
        "lower_keys": lower_keys,
        "code_alias": code_alias,
        "names": raw_pools,
        "name_to_code": name_to_code,
        "code_to_name": code_to_name,
        "codes": set(code_to_name),
        "afc_pools": afc_pools,
        "afc_name_to_pool": afc_name_to_pool,
        "uefa_pool": uefa_pool,
        "uefa_codes": uefa_codes,
        "uefa_names": uefa_names,
    }
    return _DATA


def pool_for(nationality: str) -> dict:
    """Resolve a nationality name, FIFA code or AFC association to its pool."""
    data = _load()
    raw = str(nationality or "").strip()
    if not raw:
        return data["default"]
    pools = data["pools"]
    if raw in pools:
        return pools[raw]
    low = raw.lower()
    key = data["lower_keys"].get(low)
    if key:
        return pools[key]
    up = raw.upper()
    code = data["name_to_code"].get(low)
    if code is None and up in data["codes"]:
        code = up
    if code:
        alias = data["code_alias"].get(code)
        if alias:
            return pools[alias]
        display = data["code_to_name"].get(code, "")
        if display in pools:
            return pools[display]
        key = data["lower_keys"].get(display.lower())
        if key:
            return pools[key]
        if code in data["afc_pools"]:
            return data["afc_pools"][code]
        if code in data["uefa_codes"]:
            return data["uefa_pool"]
    if up in data["afc_pools"]:
        return data["afc_pools"][up]
    afc_pool = data["afc_name_to_pool"].get(low)
    if afc_pool is not None:
        return afc_pool
    if low in data["uefa_names"] or up in data["uefa_codes"]:
        return data["uefa_pool"]
    return data["default"]


def _collapse(text: object) -> str:
    return " ".join(str(text or "").split())


def normalise(text: object) -> str:
    return _collapse(text).casefold()


def _mix(parts: tuple) -> int:
    raw = "|".join(str(part) for part in parts)
    digest = hashlib.sha1(raw.encode("utf-8")).hexdigest()
    return int(digest[:16], 16)


def _unit(base: tuple, index: int) -> float:
    return (_mix(base + (index,)) % 100000) / 100000.0


def _two_surnames(lasts: list[str], base: tuple, first_roll: int, second_roll: int) -> tuple[str, str]:
    count = len(lasts)
    first_idx = _mix(base + (first_roll,)) % count
    if count < 2:
        return lasts[first_idx], lasts[first_idx]
    second_idx = _mix(base + (second_roll,)) % (count - 1)
    if second_idx >= first_idx:
        second_idx += 1
    return lasts[first_idx], lasts[second_idx]


def _initial_only(full_name: str) -> bool:
    head = full_name.split(" ", 1)[0]
    return head.endswith(".") and len(head.strip(".")) <= 3


def _fits(pair: dict) -> bool:
    name = pair["name"]
    full_name = pair["full_name"]
    if not name or not full_name:
        return False
    if len(name) > NAME_MAX or len(full_name) > FULL_MAX:
        return False
    if _initial_only(full_name):
        return False
    return name == _collapse(name) and full_name == _collapse(full_name)


def _candidate(pool: dict, club_key: str, slot: int, salt: int, attempt: int) -> dict | None:
    base = (club_key, slot, salt, attempt)
    profile = pool["profile"]
    firsts = pool["first"]
    lasts = pool["last"]
    first = firsts[_mix(base + (0,)) % len(firsts)]
    if profile == "east_asian_family_first":
        last = lasts[_mix(base + (1,)) % len(lasts)]
        pair = {"name": f"{last[0]}. {first}", "full_name": f"{last} {first}"}
    elif profile in ("east_asian_western_order", "western_single"):
        last = lasts[_mix(base + (1,)) % len(lasts)]
        pair = {"name": f"{first[0]}. {last}", "full_name": f"{first} {last}"}
    elif profile == "hispanic_dual":
        mononyms = pool.get("mononyms") or []
        mononym_share = float(pool.get("mononym_share", 0.0))
        dual_share = float(pool.get("dual_share", 1.0))
        if mononyms and _unit(base, 1) < mononym_share:
            entry = mononyms[_mix(base + (2,)) % len(mononyms)]
            legal = str(entry.get("first") or first)
            s1, s2 = _two_surnames(lasts, base, 3, 4)
            dual = dual_share >= 1.0 or _unit(base, 5) < dual_share
            full_name = f"{legal} {s1} {s2}" if dual else f"{legal} {s1}"
            pair = {"name": str(entry.get("name") or f"{legal[0]}. {s1}"),
                    "full_name": full_name}
        else:
            s1, s2 = _two_surnames(lasts, base, 2, 3)
            dual = dual_share >= 1.0 or _unit(base, 4) < dual_share
            full_name = f"{first} {s1} {s2}" if dual else f"{first} {s1}"
            pair = {"name": f"{first[0]}. {s1}", "full_name": full_name}
    elif profile == "lusophone":
        s1, s2 = _two_surnames(lasts, base, 1, 2)
        mononyms = pool.get("mononyms") or []
        mononym_share = float(pool.get("mononym_share", 0.0))
        two_word_share = float(pool.get("two_word_share", 0.0))
        roll = _unit(base, 3)
        if mononyms and roll < mononym_share:
            entry = mononyms[_mix(base + (4,)) % len(mononyms)]
            legal = str(entry.get("first") or first)
            pair = {"name": str(entry.get("name") or f"{legal[0]}. {s2}"),
                    "full_name": f"{legal} {s1} {s2}"}
        else:
            full_name = f"{first} {s1} {s2}"
            if two_word_share > 0.0 and roll < mononym_share + two_word_share:
                two = f"{first} {s2}"
                name = two if len(two) <= NAME_MAX else f"{first[0]}. {s2}"
            else:
                name = f"{first[0]}. {s2}"
            pair = {"name": name, "full_name": full_name}
    else:
        last = lasts[_mix(base + (1,)) % len(lasts)]
        pair = {"name": f"{first[0]}. {last}", "full_name": f"{first} {last}"}
    pair = {"name": _collapse(pair["name"]), "full_name": _collapse(pair["full_name"])}
    return pair if _fits(pair) else None


def generate_pair(
    nationality: str,
    club_key: str,
    slot: int,
    salt: int = 0,
    taken_names: set[str] | None = None,
    taken_full: set[str] | None = None,
) -> dict:
    """One deterministic, collision-avoiding masculine ``{name, full_name}`` pair."""
    pool = pool_for(nationality)
    names = taken_names if taken_names is not None else set()
    fulls = taken_full if taken_full is not None else set()
    fallback = None
    for attempt in range(512):
        pair = _candidate(pool, str(club_key), int(slot), int(salt), attempt)
        if pair is None:
            continue
        if fallback is None:
            fallback = pair
        if normalise(pair["name"]) in names or normalise(pair["full_name"]) in fulls:
            continue
        return pair
    if fallback is not None:
        return fallback
    first = pool["first"][0]
    last = pool["last"][0]
    if pool["profile"] == "east_asian_family_first":
        pair = {"name": f"{last[0]}. {first}", "full_name": f"{last} {first}"}
    else:
        pair = {"name": f"{first[0]}. {last}", "full_name": f"{first} {last}"}
    pair["name"] = pair["name"][:NAME_MAX].strip()
    pair["full_name"] = pair["full_name"][:FULL_MAX].strip()
    return pair


def _surname_counts(pool: dict) -> tuple[int, ...]:
    profile = pool["profile"]
    if profile == "lusophone":
        return (2,)
    if profile == "hispanic_dual":
        dual_share = float(pool.get("dual_share", 1.0))
        return (2,) if dual_share >= 1.0 else (1, 2)
    return (1,)


def _surname_units(tokens: list[str], lasts: set[str], counts: tuple[int, ...]) -> list[str] | None:
    if 1 in counts and tokens:
        joined = " ".join(tokens)
        if joined in lasts:
            return [joined]
    if 2 in counts and len(tokens) >= 2:
        for split in range(1, len(tokens)):
            left = " ".join(tokens[:split])
            right = " ".join(tokens[split:])
            if left in lasts and right in lasts and left != right:
                return [left, right]
    return None


def pair_valid_for_pool(name: str, full_name: str, nationality: str) -> bool:
    """Does this ``{name, full_name}`` pair come from the nationality's pool rules?"""
    if not isinstance(name, str) or not isinstance(full_name, str):
        return False
    if name != _collapse(name) or full_name != _collapse(full_name):
        return False
    if not name or not full_name:
        return False
    if len(name) > NAME_MAX or len(full_name) > FULL_MAX:
        return False
    if _initial_only(full_name):
        return False
    pool = pool_for(nationality)
    first_ok = set(pool["first"])
    mononym_names: dict[str, set[str]] = {}
    for entry in pool.get("mononyms") or []:
        legal = str(entry.get("first") or "")
        if legal:
            first_ok.add(legal)
            mononym_names.setdefault(legal, set()).add(str(entry.get("name")))
    lasts = set(pool["last"])
    tokens = full_name.split(" ")
    profile = pool["profile"]
    if profile == "east_asian_family_first":
        if len(tokens) < 2:
            return False
        last = tokens[0]
        first = " ".join(tokens[1:])
        if last not in lasts or first not in first_ok:
            return False
        return name == f"{last[0]}. {first}"
    first = tokens[0]
    if first not in first_ok:
        return False
    units = _surname_units(tokens[1:], lasts, _surname_counts(pool))
    if units is None:
        return False
    if name in mononym_names.get(first, set()):
        return True
    if profile in ("western_single", "east_asian_western_order"):
        return name == f"{first[0]}. {units[0]}"
    if profile == "hispanic_dual":
        return name == f"{first[0]}. {units[0]}"
    if profile == "lusophone":
        if len(units) < 2:
            return False
        return name in (f"{first[0]}. {units[1]}", f"{first} {units[1]}")
    return False


def self_test() -> list[str]:
    problems: list[str] = []
    for nationality in (
        "England", "Spain", "Brazil", "Japan", "South Korea", "Argentina",
        "Turkey", "KSA", "Brazil", "CRO", "France", "Denmark",
    ):
        taken_names: set[str] = set()
        taken_full: set[str] = set()
        first = generate_pair(nationality, "test-club", 0, 0, taken_names, taken_full)
        again = generate_pair(nationality, "test-club", 0, 0, set(), set())
        if first != again:
            problems.append(f"not deterministic for {nationality}: {first} vs {again}")
        if not pair_valid_for_pool(first["name"], first["full_name"], nationality):
            problems.append(f"pair not conforming for {nationality}: {first}")
        taken_names.add(normalise(first["name"]))
        taken_full.add(normalise(first["full_name"]))
        for slot in range(1, 20):
            pair = generate_pair(nationality, "test-club", slot, 0, taken_names, taken_full)
            if len(pair["name"]) > NAME_MAX or len(pair["full_name"]) > FULL_MAX:
                problems.append(f"cap broken for {nationality}: {pair}")
            if _initial_only(pair["full_name"]):
                problems.append(f"initial-only full name for {nationality}: {pair}")
            if not pair_valid_for_pool(pair["name"], pair["full_name"], nationality):
                problems.append(f"pair not conforming for {nationality}: {pair}")
            taken_names.add(normalise(pair["name"]))
            taken_full.add(normalise(pair["full_name"]))
    return problems


if __name__ == "__main__":
    failures = self_test()
    for line in failures:
        print(f"FAIL {line}", file=sys.stderr)
    if failures:
        sys.exit(1)
    print("seed_player_names: self-test OK")
