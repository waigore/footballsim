#!/usr/bin/env python3
"""Shared dependency graph for tier-1 test impact (#1529).

Edges come from `class_name` identifier use (comments/strings stripped),
`preload`/`load` path literals, `extends` (res:// path or `class_name`),
`.tscn` `ext_resource` paths, and `[autoload]` names. Raw ``"res://..."``
data strings are not edges because only stripped source is scanned for
identifiers and only load/preload/extends call shapes yield path edges.

Report mode compares the winning `tests/impact_map.toml` domain with direct
(1-hop), 2-hop, and hub-stopped nearest-non-empty suite sets.
"""

from __future__ import annotations

import argparse
import fnmatch
import re
import sys
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:  # Python < 3.11
    import tomli as tomllib  # type: ignore

ROOT = Path(__file__).resolve().parents[2]

GAME_ROOTS = ("scripts", "scenes", "ui", "autoload", "tests", "playtests")
SCAN_SUFFIXES = frozenset({".gd", ".tscn"})
MAX_FILE_SUITES = 15

CLASS_NAME_RE = re.compile(r"(?m)^class_name\s+(\w+)")
LOAD_RE = re.compile(r"""(?:preload|load)\s*\(\s*["'](res://[^"']+)["']""")
EXTENDS_PATH_RE = re.compile(r"""(?m)^extends\s+["'](res://[^"']+)["']""")
EXTENDS_CLASS_RE = re.compile(r"(?m)^extends\s+([A-Za-z_]\w*)\s*$")
EXT_RESOURCE_RE = re.compile(r"""(?m)^\[ext_resource\b[^\]]*?path="(res://[^"]+)\"""")
IDENT_RE = re.compile(r"\b[A-Za-z_]\w*\b")

_LAYER_PREFIXES = (
    ("scripts/sim/", "sim"),
    ("scripts/data/", "data"),
    ("scripts/ui/", "ui"),
    ("scripts/view/", "view"),
    ("scripts/platform/", "platform"),
    ("scripts/audio/", "audio"),
    ("autoload/", "autoload"),
    ("scenes/", "scenes"),
    ("ui/", "ui_scenes"),
)


def layer_of(path: str) -> str | None:
    for prefix, name in _LAYER_PREFIXES:
        if path.startswith(prefix):
            return name
    return None


def strip_gd_comments_and_strings(text: str) -> str:
    """Blank comments and string literals while keeping newlines."""
    out: list[str] = []
    i = 0
    n = len(text)
    while i < n:
        if text.startswith('"""', i):
            end = text.find('"""', i + 3)
            end = n if end < 0 else end + 3
            out.append("".join("\n" if c == "\n" else " " for c in text[i:end]))
            i = end
            continue
        if text.startswith("'''", i):
            end = text.find("'''", i + 3)
            end = n if end < 0 else end + 3
            out.append("".join("\n" if c == "\n" else " " for c in text[i:end]))
            i = end
            continue
        ch = text[i]
        if ch in "\"'":
            quote = ch
            j = i + 1
            while j < n:
                if text[j] == "\\":
                    j += 2
                    continue
                if text[j] == quote:
                    j += 1
                    break
                j += 1
            out.append(" ")
            i = j
            continue
        if ch == "#":
            while i < n and text[i] != "\n":
                i += 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def _rel(target: str) -> str:
    return target[len("res://") :] if target.startswith("res://") else target


def iter_scan_files() -> list[Path]:
    files: list[Path] = []
    for base in GAME_ROOTS:
        root = ROOT / base
        if not root.is_dir():
            continue
        for path in sorted(root.rglob("*")):
            if path.suffix in SCAN_SUFFIXES and path.is_file():
                files.append(path)
    return files


def parse_autoloads() -> dict[str, str]:
    """Return autoload name -> repo-relative script path."""
    project = ROOT / "project.godot"
    if not project.is_file():
        return {}
    result: dict[str, str] = {}
    in_section = False
    for raw in project.read_text(encoding="utf-8").splitlines():
        stripped = raw.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            in_section = stripped == "[autoload]"
            continue
        if not in_section or "=" not in stripped or stripped.startswith(";"):
            continue
        name, rhs = stripped.split("=", 1)
        name = name.strip().strip('"')
        match = re.search(r"res://[^\s\"']+", rhs)
        if name and match:
            result[name] = _rel(match.group(0))
    return result


def build_class_index() -> tuple[dict[str, str], dict[str, list[str]]]:
    """class_name -> path, and duplicates by class_name."""
    by_name: dict[str, str] = {}
    dupes: dict[str, list[str]] = {}
    for path in iter_scan_files():
        if path.suffix != ".gd":
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        match = CLASS_NAME_RE.search(text)
        if not match:
            continue
        rel = path.relative_to(ROOT).as_posix()
        name = match.group(1)
        if name in by_name:
            dupes.setdefault(name, [by_name[name]]).append(rel)
            continue
        by_name[name] = rel
    return by_name, dupes


def scan_gd_text(
    rel: str,
    raw: str,
    class_index: dict[str, str],
    autoloads: dict[str, str],
) -> set[str]:
    """Targets referenced by one .gd source (pure, for self-test)."""
    targets: set[str] = set()
    for match in LOAD_RE.finditer(raw):
        target = _rel(match.group(1))
        if (ROOT / target).is_file():
            targets.add(target)
    for match in EXTENDS_PATH_RE.finditer(raw):
        target = _rel(match.group(1))
        if (ROOT / target).is_file():
            targets.add(target)
    for match in EXTENDS_CLASS_RE.finditer(raw):
        target = class_index.get(match.group(1))
        if target and target != rel:
            targets.add(target)

    identifiers = set(IDENT_RE.findall(strip_gd_comments_and_strings(raw)))
    identifiers.discard("class_name")
    for name in identifiers:
        target = class_index.get(name)
        if target and target != rel:
            targets.add(target)
        autoload = autoloads.get(name)
        if autoload and autoload != rel:
            targets.add(autoload)
    return targets


def scan_tscn_text(raw: str) -> set[str]:
    targets: set[str] = set()
    for match in EXT_RESOURCE_RE.finditer(raw):
        target = _rel(match.group(1))
        if (ROOT / target).is_file():
            targets.add(target)
    return targets


def scan_file_edges(
    path: Path,
    class_index: dict[str, str],
    autoloads: dict[str, str],
) -> set[str]:
    rel = path.relative_to(ROOT).as_posix()
    raw = path.read_text(encoding="utf-8", errors="replace")
    if path.suffix == ".tscn":
        return scan_tscn_text(raw)
    return scan_gd_text(rel, raw, class_index, autoloads)


def build_graph() -> dict:
    class_index, dupes = build_class_index()
    autoloads = parse_autoloads()
    forward: dict[str, set[str]] = {}
    reverse: dict[str, set[str]] = {}
    for path in iter_scan_files():
        rel = path.relative_to(ROOT).as_posix()
        targets = scan_file_edges(path, class_index, autoloads)
        forward[rel] = targets
        for target in targets:
            reverse.setdefault(target, set()).add(rel)
    return {
        "forward": forward,
        "reverse": reverse,
        "class_index": class_index,
        "duplicates": dupes,
        "autoloads": autoloads,
    }


def suite_files() -> list[str]:
    root = ROOT / "tests"
    if not root.is_dir():
        return []
    return sorted(
        path.relative_to(ROOT).as_posix()
        for path in root.glob("test_*.gd")
        if path.is_file()
    )


def direct_suite_consumers(graph: dict) -> dict[str, set[str]]:
    suites = set(suite_files())
    return {
        rel: targets & suites
        for rel, targets in graph["reverse"].items()
        if rel not in suites and targets & suites
    }


def fan_out(graph: dict) -> list[tuple[str, int]]:
    rows = [
        (rel, len(targets))
        for rel, targets in direct_suite_consumers(graph).items()
    ]
    return sorted(rows, key=lambda row: (-row[1], row[0]))


def layer_edges(graph: dict) -> list[tuple[str, str, str]]:
    """(src, dst, ban) for every banned layer edge present in the graph."""
    found: list[tuple[str, str, str]] = []
    for src, targets in graph["forward"].items():
        src_layer = layer_of(src)
        if src_layer is None:
            continue
        for dst in targets:
            dst_layer = layer_of(dst)
            if dst_layer is None:
                continue
            if src_layer == "sim" and dst_layer == "ui":
                found.append((src, dst, "sim->ui"))
            elif src_layer == "data" and dst_layer == "ui":
                found.append((src, dst, "data->ui"))
            elif src_layer == "view" and dst_layer == "ui":
                found.append((src, dst, "view->ui"))
            elif (
                src_layer == "data"
                and dst_layer == "sim"
                and not dst.startswith("scripts/sim/shared/")
            ):
                found.append((src, dst, "data->sim"))
    return sorted(found)


def suites_within(reverse: dict, start: str, suites: set[str], depth: int) -> set[str]:
    """Suites reachable by walking reverse edges at most `depth` steps."""
    frontier = {start}
    seen = {start}
    found: set[str] = set()
    for _ in range(depth):
        nxt: set[str] = set()
        for node in frontier:
            for parent in reverse.get(node, ()):
                if parent in suites:
                    found.add(parent)
                elif parent not in seen:
                    nxt.add(parent)
        seen |= nxt | found
        frontier = nxt
        if not frontier:
            break
    return found


def hub_stopped_bfs(
    reverse: dict,
    start: str,
    suites: set[str],
    hubs: dict[str, set[str]],
    max_depth: int = 64,
) -> tuple[set[str], set[str], int | None]:
    """Nearest-non-empty reverse BFS, stopping at allowlisted hubs.

    Returns (suites, hubs_reached, depth). Suites found at a depth win over
    hubs reached at that same depth; hub internals inherit the hub allowlist.
    `depth` is None when traversal exhausted without a suite or hub.
    """
    if start in hubs:
        return set(hubs[start]), {start}, 0
    frontier = {start}
    seen = {start}
    for depth in range(1, max_depth + 1):
        found: set[str] = set()
        hit: set[str] = set()
        nxt: set[str] = set()
        for node in frontier:
            for parent in reverse.get(node, ()):
                if parent in hubs:
                    hit.add(parent)
                elif parent in suites:
                    found.add(parent)
                elif parent not in seen:
                    nxt.add(parent)
        seen |= nxt | found | hit
        if found:
            return found, hit, depth
        if hit:
            inherited: set[str] = set()
            for hub in hit:
                inherited |= hubs[hub]
            return inherited, hit, depth
        frontier = nxt
        if not frontier:
            break
    return set(), set(), None


def _load_impact_map() -> dict:
    path = ROOT / "tests" / "impact_map.toml"
    if not path.is_file():
        return {"domains": {}, "rules": []}
    data = tomllib.loads(path.read_text(encoding="utf-8"))
    return {"domains": data.get("domains") or {}, "rules": data.get("rules") or []}


def impact_domain(path: str, mapping: dict) -> str:
    """Winning domain for a path (first match), or '-' when unmapped."""
    for rule in mapping.get("rules") or []:
        pattern = rule.get("match")
        if not isinstance(pattern, str) or not fnmatch.fnmatchcase(path, pattern):
            continue
        if rule.get("full"):
            return "ALL"
        domain = rule.get("domain")
        return domain if isinstance(domain, str) else "-"
    return "-"


def _fmt(names: set[str], limit: int = 6) -> str:
    ordered = sorted(names)
    if len(ordered) <= limit:
        return ",".join(ordered) or "-"
    return ",".join(ordered[:limit]) + f",+{len(ordered) - limit}"


def _default_report_paths(graph: dict, hubs: dict[str, set[str]]) -> list[str]:
    paths = sorted(hubs)
    leaves = [
        rel
        for rel in sorted(graph["forward"])
        if rel.endswith(".gd")
        and not rel.startswith("tests/")
        and not rel.startswith("playtests/")
        and rel not in hubs
    ]
    if leaves:
        step = max(1, len(leaves) // 8)
        paths.extend(leaves[::step][:8])
    return paths


def report_impact(args: argparse.Namespace) -> int:
    graph = build_graph()
    suites = set(suite_files())
    direct = direct_suite_consumers(graph)
    hub_paths = {rel for rel, count in fan_out(graph) if count > MAX_FILE_SUITES}
    hubs = {rel: set() for rel in hub_paths}
    if args.hub_list:
        if args.hub_list.is_file():
            for raw in args.hub_list.read_text(encoding="utf-8").splitlines():
                line = raw.strip()
                if not line or line.startswith("#"):
                    continue
                parts = line.split("=", 1)
                hub = parts[0].strip()
                pinned = parts[1].split() if len(parts) > 1 else []
                hubs[hub] = {f"tests/{name}" for name in pinned}
    mapping = _load_impact_map()
    paths = args.paths or _default_report_paths(graph, hubs)
    print(f"{'file':58} {'domain':18} {'1-hop':5} {'2-hop':5} {'hub-bfs':8} depth")
    for path in paths:
        one = direct.get(path, set())
        two = suites_within(graph["reverse"], path, suites, 2)
        best, hit, depth = hub_stopped_bfs(graph["reverse"], path, suites, hubs)
        print(
            f"{path:58} {impact_domain(path, mapping):18} "
            f"{len(one):5d} {len(two):5d} {len(best):8d} "
            f"{'-' if depth is None else depth}"
            + (f" hubs={_fmt(hit)}" if hit else "")
        )
        if args.names:
            print(f"    1-hop         : {_fmt(one)}")
            print(f"    2-hop         : {_fmt(two)}")
            print(f"    hub-bfs       : {_fmt(best)}")
    print(f"-- {len(hub_paths)} measured hubs over {MAX_FILE_SUITES} direct suites")
    return 0


def report_fan_out(args: argparse.Namespace) -> int:
    graph = build_graph()
    rows = fan_out(graph)
    for rel, count in rows:
        if count < args.threshold:
            break
        print(f"{count:4d}  {rel}")
    over = sum(1 for _, count in rows if count > MAX_FILE_SUITES)
    print(f"-- {len(rows)} files with direct test consumers; {over} over {MAX_FILE_SUITES}")
    return 0


def self_test() -> int:
    failures: list[str] = []
    classes = {
        "PlDb": "scripts/data/pl_db.gd",
        "LeagueSeason": "scripts/sim/league/league_season.gd",
    }
    autoloads = {"Bus": "autoload/bus.gd"}

    data_only = 'const BRANCH_HEADER_PATHS: Array[String] = ["res://scripts/data/pl_db.gd"]\n'
    if scan_gd_text("tests/test_impact_map.gd", data_only, classes, autoloads):
        failures.append("raw res:// data strings must not create graph edges")

    comment_only = "# LeagueSeason res://scripts/data/pl_db.gd\nvar x := 1\n"
    if scan_gd_text("tests/test_x.gd", comment_only, classes, autoloads):
        failures.append("comments must not create graph edges")

    loaded = 'const DB = preload("res://scripts/data/pl_db.gd")\n'
    if scan_gd_text("tests/test_x.gd", loaded, classes, autoloads) != {"scripts/data/pl_db.gd"}:
        failures.append("preload path literals must create edges")

    symbol = "var season := LeagueSeason.new()\n"
    if scan_gd_text("tests/test_x.gd", symbol, classes, autoloads) != {
        "scripts/sim/league/league_season.gd"
    }:
        failures.append("class_name identifier use must create edges")

    extends = "extends PlDb\n"
    if scan_gd_text("scripts/data/x.gd", extends, classes, autoloads) != {
        "scripts/data/pl_db.gd"
    }:
        failures.append("extends class_name must create edges")

    scene = '[ext_resource type="Script" path="res://scripts/data/pl_db.gd" id="1"]\n'
    if scan_tscn_text(scene) != {"scripts/data/pl_db.gd"}:
        failures.append(".tscn ext_resource must create edges")

    reverse = {"scripts/sim/league/league_season.gd": {"tests/test_a.gd"}}
    best, hit, depth = hub_stopped_bfs(
        reverse, "scripts/sim/league/league_season.gd", {"tests/test_a.gd"}, {}, 4
    )
    if best != {"tests/test_a.gd"} or depth != 1 or hit:
        failures.append("nearest-non-empty BFS must find the direct suite")
    hub_reverse = {"scripts/data/internal.gd": {"scripts/data/pl_db.gd"}}
    best, hit, depth = hub_stopped_bfs(
        hub_reverse,
        "scripts/data/internal.gd",
        {"tests/test_a.gd"},
        {"scripts/data/pl_db.gd": {"tests/test_a.gd", "tests/test_b.gd"}},
        4,
    )
    if best != {"tests/test_a.gd", "tests/test_b.gd"} or hit != {"scripts/data/pl_db.gd"}:
        failures.append("hub internals must inherit the hub allowlist")
    best, _hit, depth = hub_stopped_bfs({}, "scripts/data/orphan.gd", set(), {}, 4)
    if best or depth is not None:
        failures.append("a 0-suite orphan with no hub must fail closed (depth None)")

    if failures:
        print("dep-graph self-test failed:", file=sys.stderr)
        for line in failures:
            print(f"  {line}", file=sys.stderr)
        return 1
    print("dep-graph self-test OK (edges, no raw res:// strings, hub BFS).")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--fan-out", action="store_true")
    parser.add_argument("--report", action="store_true")
    parser.add_argument("--threshold", type=int, default=1)
    parser.add_argument("--names", action="store_true")
    parser.add_argument("--hub-list", type=Path, default=None)
    parser.add_argument("--duplicates", action="store_true")
    parser.add_argument("paths", nargs="*")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    if args.duplicates:
        graph = build_graph()
        for name, paths in sorted(graph["duplicates"].items()):
            print(f"duplicate class_name {name}: {', '.join(paths)}")
        return 0 if not graph["duplicates"] else 1
    if args.fan_out:
        return report_fan_out(args)
    return report_impact(args)


if __name__ == "__main__":
    raise SystemExit(main())
