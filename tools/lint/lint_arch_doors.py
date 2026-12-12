#!/usr/bin/env python3
"""RUB-P3-02: UI door/press handlers stay registered and under a branch budget."""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DOORS_PATH = ROOT / "tools" / "arch" / "arch_doors.json"
DOORS_REL = "tools/arch/arch_doors.json"
REGISTRY_PATH = ROOT / "scripts" / "ui" / "league_door_registry.gd"
ROUTER = "LeagueDoorRegistry"
MAX_BRANCHES = 5
DELEGATE_MAX_BRANCHES = 8
PRESS_NAMES = frozenset({"press", "_press", "route", "_route", "_navigate"})
DELEGATE_RE = re.compile(r"\b[A-Za-z_]\w*(?:Registry|Doors)\.press\s*\(")
FUNC_RE = re.compile(r"^([ \t]*)(?:static\s+)?func\s+(\w+)\s*\(", re.M)
CLASS_RE = re.compile(r"(?m)^class_name\s+(\w+)")
PRESS_DEF_RE = re.compile(r"(?m)^(?:static\s+)?func\s+press\s*\(")
OWNERS_RE = re.compile(
    r"(?s)static\s+func\s+owners\s*\(\s*\)[^:]*:\s*return\s*\[(.*?)\]"
)


def load_registry(path: Path = DOORS_PATH) -> dict:
    if not path.is_file():
        raise ValueError(f"missing {path.relative_to(ROOT).as_posix()}")
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        raise ValueError(f"bad JSON in {path.name}: {exc}") from exc
    doors = data.get("doors")
    if not isinstance(doors, list) or not doors:
        raise ValueError(f"{path.name}: 'doors' must be a non-empty list")
    seen_paths: set[str] = set()
    seen_classes: set[str] = set()
    for entry in doors:
        if not isinstance(entry, dict):
            raise ValueError(f"{path.name}: each door must be an object")
        door_path = str(entry.get("path", ""))
        class_name = str(entry.get("class_name", ""))
        router = str(entry.get("router", ""))
        if not door_path or not class_name:
            raise ValueError(f"{path.name}: door needs path and class_name")
        if door_path in seen_paths or class_name in seen_classes:
            raise ValueError(f"{path.name}: duplicate door {door_path or class_name}")
        seen_paths.add(door_path)
        seen_classes.add(class_name)
        if router not in ("", ROUTER):
            raise ValueError(f"{path.name}: unknown router {router!r}")
    exceptions = data.get("branch_exceptions") or {}
    if not isinstance(exceptions, dict):
        raise ValueError(f"{path.name}: branch_exceptions must be an object")
    parsed: dict[str, int] = {}
    for key, value in exceptions.items():
        key = str(key)
        if "::" not in key:
            raise ValueError(f"{path.name}: exception key needs path::func: {key!r}")
        if not isinstance(value, int) or isinstance(value, bool) or value <= 0:
            raise ValueError(f"{path.name}: exception for {key!r} needs a positive int")
        parsed[key] = value
    return {"doors": doors, "branch_exceptions": parsed}


def strip_comments(text: str) -> str:
    out: list[str] = []
    i = 0
    n = len(text)
    while i < n:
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


def _indent(line: str) -> int:
    return len(line[: len(line) - len(line.lstrip(" \t"))].expandtabs(4))


def function_spans(text: str) -> list[dict]:
    lines = text.splitlines()
    spans: list[dict] = []
    for index, line in enumerate(lines):
        found = FUNC_RE.match(line)
        if found is None:
            continue
        func_indent = _indent(line)
        depth = 0
        sig_end: int | None = None
        scan = index
        while scan < len(lines):
            body = strip_comments(lines[scan]).rstrip()
            depth += body.count("(") - body.count(")")
            if depth <= 0 and body.endswith(":"):
                sig_end = scan
                break
            scan += 1
        if sig_end is None:
            continue
        end = sig_end + 1
        while end < len(lines):
            if lines[end].strip() and _indent(lines[end]) <= func_indent:
                break
            end += 1
        spans.append(
            {
                "name": found.group(2),
                "line": index + 1,
                "start": sig_end + 1,
                "end": end,
            }
        )
    return spans


def branch_count(lines: list[str], start: int, end: int) -> int:
    total = 0
    for line in lines[start:end]:
        stripped = strip_comments(line).lstrip()
        if re.match(r"(?:if|elif)\b", stripped):
            total += 1
    for index in range(start, end):
        stripped = strip_comments(lines[index])
        if not re.match(r"^[ \t]*match\b", stripped):
            continue
        base = _indent(stripped)
        arm_indent: int | None = None
        for scan in range(index + 1, end):
            candidate = strip_comments(lines[scan])
            if not candidate.strip():
                continue
            if _indent(candidate) <= base:
                break
            arm_indent = _indent(candidate)
            break
        if arm_indent is None:
            continue
        for scan in range(index + 1, end):
            candidate = strip_comments(lines[scan]).rstrip()
            if not candidate.strip():
                continue
            if _indent(candidate) <= base:
                break
            if _indent(candidate) != arm_indent or not candidate.endswith(":"):
                continue
            if re.match(
                r"^[ \t]*(?:func|class|if|elif|else|for|while|match|static|var|const)\b",
                candidate,
            ):
                continue
            total += 1
    return total


def delegates(lines: list[str], start: int, end: int) -> bool:
    body = strip_comments("\n".join(lines[start:end]))
    return DELEGATE_RE.search(body) is not None


def owners_classes(text: str) -> set[str] | None:
    found = OWNERS_RE.search(text)
    if found is None:
        return None
    return set(re.findall(r"\b([A-Z][A-Za-z0-9_]*)\b", found.group(1)))


def membership_failures(
    registered: set[str], required: set[str], rel: str
) -> list[str]:
    return [
        f"{rel}:1: RUB-P3-02 door module {path!r} is missing from {DOORS_REL}"
        for path in sorted(required - registered)
    ]


def drift_failures(
    listed: set[str], owners: set[str] | None, rel: str
) -> list[str]:
    if owners is None:
        return [f"{rel}:1: RUB-P3-02 cannot parse LeagueDoorRegistry.owners()"]
    failures: list[str] = []
    for name in sorted(owners - listed):
        failures.append(
            f"{rel}:1: RUB-P3-02 {name} is in LeagueDoorRegistry.owners() but "
            f"missing from {DOORS_REL}"
        )
    for name in sorted(listed - owners):
        failures.append(
            f"{DOORS_REL}:1: RUB-P3-02 {name} is registered under {ROUTER} "
            f"but absent from LeagueDoorRegistry.owners()"
        )
    return failures


def row_failure(
    key: str,
    count: int,
    limit: int,
    recorded: int | None,
) -> str | None:
    if count <= limit:
        if recorded is not None:
            return (
                f"RUB-P3-02 {key} is now within the {limit}-branch budget "
                f"({count}); drop its exception"
            )
        return None
    if recorded is None:
        return (
            f"RUB-P3-02 {key} has {count} branches (max {limit}); "
            f"delegate to a door instead of growing the ladder"
        )
    if count > recorded:
        return (
            f"RUB-P3-02 {key} grew to {count} branches (recorded {recorded}); "
            f"the ratchet is shrink-only"
        )
    if count < recorded:
        return (
            f"RUB-P3-02 {key} has {count} branches but records {recorded}; "
            f"tighten or drop the exception"
        )
    return None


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


def _baseline(base_ref: str) -> dict[str, int] | None:
    text = _git_show_text(base_ref, DOORS_REL)
    if text is None:
        return None
    try:
        data = json.loads(text)
    except json.JSONDecodeError:
        return None
    exceptions = data.get("branch_exceptions") or {}
    if not isinstance(exceptions, dict):
        return None
    return {
        str(key): int(value)
        for key, value in exceptions.items()
        if isinstance(value, int) and not isinstance(value, bool)
    }


def growth_failures(
    exceptions: dict[str, int], base: dict[str, int]
) -> list[str]:
    problems = [
        f"branch exception grew ({key!r} not at the base ref)"
        for key in sorted(set(exceptions) - set(base))
    ]
    problems += [
        f"branch exception raised for {key!r} ({base[key]} -> {value})"
        for key, value in sorted(exceptions.items())
        if key in base and value > base[key]
    ]
    return problems


def check_policy(failures: list[str], exceptions: dict[str, int], base_ref: str) -> None:
    base = _baseline(base_ref)
    if base is None:
        return
    for problem in growth_failures(exceptions, base):
        failures.append(
            f"{DOORS_REL}:1: RUB-P3-02 {problem}; the ratchet is shrink-only"
        )


def _ui_files() -> list[Path]:
    paths: list[Path] = []
    for root_name in ("scripts/ui", "ui"):
        root = ROOT / root_name
        if root.is_dir():
            paths.extend(sorted(root.rglob("*.gd")))
    return paths


def _registered_paths(doors: list[dict]) -> set[str]:
    return {str(entry["path"]) for entry in doors}


def _door_files() -> set[str]:
    root = ROOT / "scripts" / "ui"
    return {
        path.relative_to(ROOT).as_posix()
        for path in sorted(root.glob("*_doors.gd"))
    } if root.is_dir() else set()


def _press_action_files() -> set[str]:
    root = ROOT / "scripts" / "ui"
    found: set[str] = set()
    if not root.is_dir():
        return found
    for path in sorted(root.glob("*_actions.gd")):
        if PRESS_DEF_RE.search(path.read_text(encoding="utf-8", errors="replace")):
            found.add(path.relative_to(ROOT).as_posix())
    return found


def check_membership(failures: list[str], doors: list[dict]) -> None:
    registered = _registered_paths(doors)
    failures.extend(membership_failures(registered, _door_files(), DOORS_REL))
    failures.extend(membership_failures(registered, _press_action_files(), DOORS_REL))
    for entry in doors:
        rel = str(entry["path"])
        path = ROOT / rel
        if not path.is_file():
            failures.append(f"{DOORS_REL}:1: RUB-P3-02 door {rel!r} names a missing file")
            continue
        found = CLASS_RE.search(path.read_text(encoding="utf-8", errors="replace"))
        actual = found.group(1) if found else ""
        if actual != entry["class_name"]:
            failures.append(
                f"{DOORS_REL}:1: RUB-P3-02 door {rel!r} lists class "
                f"{entry['class_name']!r} but code has {actual!r}"
            )


def check_router_drift(failures: list[str], doors: list[dict]) -> None:
    listed = {
        str(entry["class_name"])
        for entry in doors
        if entry.get("router") == ROUTER
    }
    if not REGISTRY_PATH.is_file():
        failures.append(
            f"{DOORS_REL}:1: RUB-P3-02 missing {REGISTRY_PATH.relative_to(ROOT).as_posix()}"
        )
        return
    owners = owners_classes(
        REGISTRY_PATH.read_text(encoding="utf-8", errors="replace")
    )
    failures.extend(
        drift_failures(listed, owners, REGISTRY_PATH.relative_to(ROOT).as_posix())
    )


def check_branches(failures: list[str], exceptions: dict[str, int]) -> None:
    seen: set[str] = set()
    for path in _ui_files():
        rel = path.relative_to(ROOT).as_posix()
        text = path.read_text(encoding="utf-8", errors="replace")
        lines = text.splitlines()
        for span in function_spans(text):
            if span["name"] not in PRESS_NAMES:
                continue
            key = f"{rel}::{span['name']}"
            seen.add(key)
            allowed = DELEGATE_MAX_BRANCHES if delegates(
                lines, span["start"], span["end"]
            ) else MAX_BRANCHES
            count = branch_count(lines, span["start"], span["end"])
            problem = row_failure(key, count, allowed, exceptions.get(key))
            if problem is not None:
                failures.append(f"{rel}:{span['line']}: {problem}")
    for key in sorted(set(exceptions) - seen):
        failures.append(
            f"{DOORS_REL}:1: RUB-P3-02 stale branch exception {key!r}; "
            f"the handler is gone, so delete the entry"
        )


def check_doors(failures: list[str], registry: dict, base_ref: str) -> None:
    doors = registry["doors"]
    exceptions = registry["branch_exceptions"]
    check_membership(failures, doors)
    check_router_drift(failures, doors)
    check_branches(failures, exceptions)
    check_policy(failures, exceptions, base_ref)


def self_test() -> int:
    problems: list[str] = []
    ladder = "\n".join(
        ["if a:", "\tpass", "elif b:", "\tpass", "else:", "\tpass"]
    )
    if branch_count(ladder.splitlines(), 0, len(ladder.splitlines())) != 2:
        problems.append("self-test: an if/elif ladder counted wrong")
    match_body = "\n".join(
        [
            "match id:",
            '\t"a":',
            "\t\tif x:",
            "\t\t\tpass",
            "\t_:",
            "\t\tpass",
        ]
    )
    if branch_count(match_body.splitlines(), 0, len(match_body.splitlines())) != 3:
        problems.append("self-test: match arms plus a nested if counted wrong")
    delegate = "return LeagueDoorRegistry.press(screen, id)"
    if not delegates([delegate], 0, 1):
        problems.append("self-test: a registry press was not treated as delegation")
    if delegates(["return LeagueDoors.go(screen, id)"], 0, 1):
        problems.append("self-test: LeagueDoors.go was wrongly treated as delegation")
    if row_failure("p::press", 9, DELEGATE_MAX_BRANCHES, None) is None:
        problems.append("self-test: a delegated router over 8 branches passed")
    if row_failure("p::press", 6, MAX_BRANCHES, None) is None:
        problems.append("self-test: a 6-branch ladder passed the 5 budget")
    if row_failure("p::press", 18, MAX_BRANCHES, 18) is not None:
        problems.append("self-test: an exact allowlisted count failed")
    if row_failure("p::press", 17, MAX_BRANCHES, 18) is None:
        problems.append("self-test: a slack exception passed")
    if row_failure("p::press", 19, MAX_BRANCHES, 18) is None:
        problems.append("self-test: a raised count passed")
    if row_failure("p::press", 4, MAX_BRANCHES, 6) is None:
        problems.append("self-test: a now-clean exception passed")
    if not membership_failures({"a.gd"}, {"a.gd", "b.gd"}, DOORS_REL):
        problems.append("self-test: an unregistered door passed membership")
    drift = drift_failures({"A"}, {"A", "B"}, "registry.gd")
    if len(drift) != 1 or "B" not in drift[0]:
        problems.append("self-test: registry drift was not detected")
    if not growth_failures({"p::press": 6}, {"p::press": 5}):
        problems.append("self-test: a raised exception passed the ratchet")
    if growth_failures({"p::press": 5}, {"p::press": 5}):
        problems.append("self-test: an unchanged exception failed the ratchet")
    if not growth_failures({"p::new": 6}, {"p::press": 5}):
        problems.append("self-test: a new exception passed the ratchet")
    if problems:
        print("\n".join(problems), file=sys.stderr)
        print(f"self-test: {len(problems)} door case(s) wrong", file=sys.stderr)
        return 1
    print("arch-lint self-test OK (door branch budget).")
    return 0


if __name__ == "__main__":
    raise SystemExit(self_test())
