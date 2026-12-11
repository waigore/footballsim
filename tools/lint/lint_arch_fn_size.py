#!/usr/bin/env python3
"""RUB-P3-01: per-function soft and hard body-line ceilings, shrink-only."""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ALLOWLIST_PATH = ROOT / "tools" / "arch" / "arch_fn_size_allowlist.txt"
ALLOWLIST_REL = "tools/arch/arch_fn_size_allowlist.txt"
SOFT_LINES = 80
HARD_LINES = 130
ORCHESTRATOR_SOFT = 25
ORCHESTRATOR_HARD = 80
ORCHESTRATOR_NAMES = frozenset({"page", "from_dict", "apply"})
ORCHESTRATOR_PREFIX = "_execute_"
FUNC_RE = re.compile(r"^([ \t]*)(?:static\s+)?func\s+(\w+)\s*\(", re.M)
CLASS_RE = re.compile(r"^([ \t]*)class\s+(\w+)\s*:")


def strip_comments(text: str) -> str:
    out: list[str] = []
    i = 0
    n = len(text)
    while i < n:
        if text[i : i + 3] in ('"""', "'''"):
            quote = text[i : i + 3]
            end = text.find(quote, i + 3)
            out.append(quote)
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


def _indent(line: str) -> int:
    return len(line[: len(line) - len(line.lstrip(" \t"))].expandtabs(4))


def ceilings(name: str) -> tuple[int, int]:
    if name in ORCHESTRATOR_NAMES or name.startswith(ORCHESTRATOR_PREFIX):
        return ORCHESTRATOR_SOFT, ORCHESTRATOR_HARD
    return SOFT_LINES, HARD_LINES


def _class_before(lines: list[str], index: int, func_indent: int) -> str:
    for scan in range(index - 1, -1, -1):
        found = CLASS_RE.match(lines[scan])
        if found and _indent(lines[scan]) < func_indent:
            return found.group(2)
    return ""


def scan_text(text: str) -> list[dict]:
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
        cls = _class_before(lines, index, func_indent)
        label = f"{cls}.{found.group(2)}" if cls else found.group(2)
        count = sum(
            1 for body_line in lines[sig_end + 1 : end]
            if strip_comments(body_line).strip()
        )
        spans.append(
            {
                "key": label,
                "name": found.group(2),
                "line": index + 1,
                "lines": count,
            }
        )
    return spans


def load_allowlist(path: Path = ALLOWLIST_PATH) -> dict[str, int]:
    if not path.is_file():
        return {}
    rows: dict[str, int] = {}
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.rsplit(None, 1)
        if len(parts) != 2 or "::" not in parts[0]:
            raise ValueError(f"bad function allowlist line: {raw!r}")
        key, value = parts
        try:
            limit = int(value)
        except ValueError as exc:
            raise ValueError(f"bad function allowlist limit: {raw!r}") from exc
        if limit <= 0 or key in rows:
            raise ValueError(f"bad or duplicate function allowlist row: {raw!r}")
        rows[key] = limit
    return rows


def _ui_files() -> list[Path]:
    paths: list[Path] = []
    for root_name in ("scripts", "ui"):
        root = ROOT / root_name
        if root.is_dir():
            paths.extend(sorted(root.rglob("*.gd")))
    return paths


def row_failure(
    key: str, count: int, soft: int, hard: int, recorded: int | None
) -> str | None:
    if count > hard:
        return (
            f"RUB-P3-01 {key} has {count} body lines (hard max {hard}); "
            f"split the function"
        )
    if count > soft:
        if recorded is None:
            return (
                f"RUB-P3-01 {key} has {count} body lines (soft max {soft}); "
                f"extract helpers or record it in {ALLOWLIST_REL}"
            )
        if count > recorded:
            return (
                f"RUB-P3-01 {key} grew to {count} body lines (recorded {recorded}); "
                f"the ratchet is shrink-only"
            )
        if count < recorded:
            return (
                f"RUB-P3-01 {key} has {count} body lines but records {recorded}; "
                f"tighten or drop the entry"
            )
        return None
    if recorded is not None:
        return (
            f"RUB-P3-01 {key} is now within the soft max ({count} <= {soft}); "
            f"drop its allowlist entry"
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
    text = _git_show_text(base_ref, ALLOWLIST_REL)
    if text is None:
        return None
    rows: dict[str, int] = {}
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.rsplit(None, 1)
        if len(parts) != 2 or "::" not in parts[0]:
            return None
        try:
            rows[parts[0]] = int(parts[1])
        except ValueError:
            return None
    return rows


def growth_failures(
    allowlist: dict[str, int], base: dict[str, int]
) -> list[str]:
    problems = [
        f"function allowlist grew ({key!r} not at the base ref)"
        for key in sorted(set(allowlist) - set(base))
    ]
    problems += [
        f"function allowlist raised for {key!r} ({base[key]} -> {value})"
        for key, value in sorted(allowlist.items())
        if key in base and value > base[key]
    ]
    return problems


def check_policy(
    failures: list[str], allowlist: dict[str, int], base_ref: str
) -> None:
    base = _baseline(base_ref)
    if base is None:
        return
    for problem in growth_failures(allowlist, base):
        failures.append(
            f"{ALLOWLIST_REL}:1: RUB-P3-01 {problem}; the ratchet is shrink-only"
        )


def check_fn_sizes(
    failures: list[str], allowlist: dict[str, int], base_ref: str
) -> None:
    seen: set[str] = set()
    for path in _ui_files():
        rel = path.relative_to(ROOT).as_posix()
        text = path.read_text(encoding="utf-8", errors="replace")
        for span in scan_text(text):
            key = f"{rel}::{span['key']}"
            seen.add(key)
            soft, hard = ceilings(span["name"])
            problem = row_failure(
                key, span["lines"], soft, hard, allowlist.get(key)
            )
            if problem is not None:
                failures.append(f"{rel}:{span['line']}: {problem}")
    for key in sorted(set(allowlist) - seen):
        failures.append(
            f"{ALLOWLIST_REL}:1: RUB-P3-01 stale function allowlist entry "
            f"{key!r}; the function is gone, so delete the row"
        )
    check_policy(failures, allowlist, base_ref)


def _sample_body(lines: int, indent: str = "") -> str:
    body = "".join(f"{indent}\tvalue += {n}\n" for n in range(lines))
    return body


def self_test() -> int:
    problems: list[str] = []
    general = "func build():\n" + _sample_body(SOFT_LINES + 1) + "\treturn value\n"
    spans = scan_text(general)
    if not spans or spans[0]["name"] != "build":
        problems.append("self-test: a general function was not parsed")
    elif spans[0]["lines"] != SOFT_LINES + 2:
        problems.append("self-test: general body line count wrong")
    page = "func page():\n" + _sample_body(ORCHESTRATOR_SOFT + 1) + "\treturn value\n"
    spans = scan_text(page)
    if not spans or spans[0]["lines"] != ORCHESTRATOR_SOFT + 2:
        problems.append("self-test: orchestrator body line count wrong")
    inner = "class Inner:\n\tfunc build():\n" + _sample_body(2, "\t") + "\t\treturn value\n"
    spans = scan_text(inner)
    if len(spans) != 1 or spans[0]["key"] != "Inner.build":
        problems.append("self-test: an inner-class method was not keyed by class")
    multiline = (
        "func apply(\n"
        "\tfirst: int,\n"
        "\tsecond: int,\n"
        ") -> int:\n"
        "\n"
        "\tvar value := first + second\n"
        "\n"
        "\treturn value\n"
    )
    spans = scan_text(multiline)
    if len(spans) != 1 or spans[0]["lines"] != 2:
        problems.append("self-test: multi-line signature or blank lines counted wrong")
    if row_failure("p::build", HARD_LINES + 1, SOFT_LINES, HARD_LINES, HARD_LINES + 1) is None:
        problems.append("self-test: an allowlisted hard-ceiling breach passed")
    if row_failure("p::build", SOFT_LINES + 1, SOFT_LINES, HARD_LINES, None) is None:
        problems.append("self-test: an unlisted over-soft function passed")
    if row_failure("p::build", 90, SOFT_LINES, HARD_LINES, 90) is not None:
        problems.append("self-test: an exact allowlisted count failed")
    if row_failure("p::build", 89, SOFT_LINES, HARD_LINES, 90) is None:
        problems.append("self-test: a slack allowlist row passed")
    if row_failure("p::build", 91, SOFT_LINES, HARD_LINES, 90) is None:
        problems.append("self-test: a raised allowlist row passed")
    if row_failure("p::build", 80, SOFT_LINES, HARD_LINES, 90) is None:
        problems.append("self-test: a stale now-clean allowlist row passed")
    if row_failure("p::apply", 26, ORCHESTRATOR_SOFT, ORCHESTRATOR_HARD, None) is None:
        problems.append("self-test: an over-soft orchestrator passed")
    if row_failure("p::apply", ORCHESTRATOR_HARD + 1, ORCHESTRATOR_SOFT,
                   ORCHESTRATOR_HARD, None) is None:
        problems.append("self-test: an over-hard orchestrator passed")
    base = {"p::build": 90}
    if not growth_failures({"p::build": 90, "p::new": 30}, base):
        problems.append("self-test: allowlist growth was not detected")
    if not growth_failures({"p::build": 95}, base):
        problems.append("self-test: a raised function ceiling was not detected")
    if growth_failures({"p::build": 90}, base):
        problems.append("self-test: an unchanged function row failed the ratchet")
    if problems:
        print("\n".join(problems), file=sys.stderr)
        print(f"self-test: {len(problems)} function-size case(s) wrong", file=sys.stderr)
        return 1
    print("arch-lint self-test OK (function-size ratchet).")
    return 0


if __name__ == "__main__":
    raise SystemExit(self_test())
