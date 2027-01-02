#!/usr/bin/env python3
"""Deterministic test purity gate to keep pure rule checks out of heavy DB suites.

Rules:
1. Pure sim/ai modules (`scripts/sim/**`, `scripts/ai/**` with zero transitive
   edge to `scripts/data/*`) added or modified in a PR must be directly tested
   by at least one zero-DB pure unit suite (legacy gaps live in a shrink-only
   allowlist at `tools/arch/test_purity_allowlist.json`).
2. Newly added or edited `func test_*()` functions in DB-using suites may not
   boot/restore a season (`_fresh(`, `restore(`, `LeagueSeason.create(`,
   `MarketSandbox.open_cached(`) when every referenced production `class_name`
   inside that test body is strictly pure.
3. Suites under `tests/unit/` or carrying `"unit"` in `TAGS` may never import
   DB, save, or UI scene modules; new/edited `test_*()` and `before_each()`
   functions may not call `LeagueSeason.create(` directly.
4. Newly added `tests/test_*.gd` files may not instantiate `LeagueScreen` or
   load `res://scenes/*.tscn` (route UI coverage to `ui_robot` or pure view-models).

Usage:
    python tools/lint/lint_test_purity.py --base origin/main
    python tools/lint/lint_test_purity.py --generate-allowlist
    python tools/lint/lint_test_purity.py --self-test
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "ci"))
import dep_graph  # noqa: E402

ALLOWLIST_REL = "tools/arch/test_purity_allowlist.json"
DB_ROOTS = frozenset({
    "scripts/data/pl_db.gd",
    "scripts/data/league_save.gd",
    "scripts/data/pl_repository.gd",
    "tests/support/season_mint.gd",
    "tests/support/market_sandbox.gd",
    "tests/support/scratch.gd",
})
STATEFUL_PREFIXES = ("scripts/data/", "scenes/", "ui/")
PURE_PROD_PREFIXES = ("scripts/sim/", "scripts/ai/")
BOOT_CALL_RE = re.compile(
    r"(?:\b_fresh\s*\(|\bTestSeasonMint\.restore\s*\(|\bLeagueSeason\.create\s*\("
    r"|\bMarketSandbox\.open_cached\s*\(|\.restore\s*\()"
)
SEASON_CREATE_RE = re.compile(r"\bLeagueSeason\.create\s*\(")
TAGS_UNIT_RE = re.compile(r"(?m)^\s*const\s+TAGS\b[^=\n]*=\s*\[[^\]]*['\"]unit['\"]")
FUNC_RE = re.compile(r"(?m)^func\s+([A-Za-z_]\w*)\s*\(")
IDENT_RE = re.compile(r"\b([A-Za-z_]\w*)\b")
SCENE_LOAD_RE = re.compile(r"""(?:preload|load)\s*\(\s*["']res://scenes/""")
LEAGUE_SCREEN_RE = re.compile(r"\bLeagueScreen\b")


def _has_transitive_edge(
    start: str,
    forward: dict[str, set[str]],
    roots: frozenset[str],
    prefixes: tuple[str, ...],
    skip_self_prefix: bool = False,
) -> bool:
    seen: set[str] = set()
    stack = [start]
    while stack:
        cur = stack.pop()
        if cur in seen:
            continue
        seen.add(cur)
        if cur in roots:
            return True
        if (not skip_self_prefix or cur != start) and any(cur.startswith(p) for p in prefixes):
            return True
        if cur.startswith("scripts/sim/league/league_season"):
            return True
        for nxt in forward.get(cur, ()):
            if nxt not in seen:
                stack.append(nxt)
    return False


def classify_modules(graph: dict) -> tuple[set[str], set[str], set[str]]:
    """Return `(pure_sim, pure_unit_suites, db_suites)`."""
    fwd: dict[str, set[str]] = graph["forward"]
    pure_sim = {
        p for p in fwd
        if any(p.startswith(pfx) for pfx in PURE_PROD_PREFIXES)
        and not _has_transitive_edge(p, fwd, DB_ROOTS, ("scripts/data/",), skip_self_prefix=True)
    }
    test_suites = {
        p for p in fwd
        if p.startswith("tests/") and p.endswith(".gd") and "/support/" not in p
        and (Path(p).name.startswith("test_") or p.startswith("tests/unit/"))
    }
    db_suites = {
        t for t in test_suites
        if _has_transitive_edge(t, fwd, DB_ROOTS, STATEFUL_PREFIXES, skip_self_prefix=False)
    }
    pure_unit_suites = test_suites - db_suites
    return pure_sim, pure_unit_suites, db_suites


def load_allowlist(path: Path) -> set[str]:
    if not path.is_file():
        return set()
    data = json.loads(path.read_text(encoding="utf-8"))
    return {str(x) for x in data.get("pure_sim_db_only", [])}


def write_allowlist(path: Path, entries: set[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "version": 1,
        "description": "Shrink-only grandfather list of pure sim/ai modules tested only via DB suites.",
        "pure_sim_db_only": sorted(entries),
    }
    path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")


def _extract_functions(source: str) -> dict[str, str]:
    matches = list(FUNC_RE.finditer(source))
    out: dict[str, str] = {}
    for idx, m in enumerate(matches):
        start = m.start()
        end = matches[idx + 1].start() if idx + 1 < len(matches) else len(source)
        out[m.group(1)] = source[start:end]
    return out


def _git_diff_files(root: Path, base_ref: str) -> tuple[set[str], set[str]]:
    """Return `(modified_or_added, added_only)` relative paths."""
    changed: set[str] = set()
    added: set[str] = set()
    try:
        out = subprocess.check_output(
            ["git", "diff", "--name-status", "--diff-filter=ACM", f"{base_ref}...HEAD"],
            cwd=root,
            text=True,
            stderr=subprocess.DEVNULL,
        )
        for line in out.splitlines():
            parts = line.strip().split("\t")
            if len(parts) < 2:
                continue
            status, rel = parts[0], parts[-1].replace("\\", "/")
            changed.add(rel)
            if status.startswith("A"):
                added.add(rel)
    except (subprocess.CalledProcessError, FileNotFoundError):
        pass
    return changed, added


def _git_show(root: Path, ref: str, rel: str) -> str | None:
    try:
        return subprocess.check_output(
            ["git", "show", f"{ref}:{rel}"],
            cwd=root,
            text=True,
            stderr=subprocess.DEVNULL,
        )
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None


def _build_class_to_path(class_index: dict[str, list[str] | str]) -> dict[str, str]:
    out: dict[str, str] = {}
    for cls, val in class_index.items():
        if isinstance(val, str):
            out[cls] = val
        elif isinstance(val, list) and len(val) == 1:
            out[cls] = val[0]
    return out


def check_repo(
    root: Path,
    base_ref: str | None,
    graph: dict,
    allowlist_path: Path,
    changed: set[str] | None = None,
    added: set[str] | None = None,
) -> list[str]:
    problems: list[str] = []
    pure_sim, pure_unit_suites, db_suites = classify_modules(graph)
    rev: dict[str, set[str]] = graph["reverse"]
    allowlist = load_allowlist(allowlist_path)
    cls_to_path = _build_class_to_path(graph.get("class_index") or {})

    # Rule 3a: hard boundary on tests/unit/ and @tag unit (always enforced full-tree)
    for t in sorted(db_suites):
        p = root / t
        if not p.is_file():
            continue
        text = p.read_text(encoding="utf-8", errors="ignore")
        if t.startswith("tests/unit/") or TAGS_UNIT_RE.search(text):
            problems.append(f"{t}: Rule 3 — unit suite imports DB/save/UI scene dependencies")

    if not base_ref:
        return problems

    if changed is None or added is None:
        changed, added = _git_diff_files(root, base_ref)

    # Check allowlist is shrink-only vs base
    base_al_raw = _git_show(root, base_ref, ALLOWLIST_REL)
    if base_al_raw is not None:
        try:
            base_al = {str(x) for x in json.loads(base_al_raw).get("pure_sim_db_only", [])}
        except (json.JSONDecodeError, ValueError):
            base_al = set()
        grew = sorted(allowlist - base_al)
        if grew:
            problems.append(
                f"{ALLOWLIST_REL}: Rule 1 — allowlist grew relative to {base_ref}: {', '.join(grew[:5])}"
            )

    # Rule 1: pure sim/ai files added/modified must have a direct pure unit suite
    for rel in sorted(changed):
        if rel not in pure_sim:
            continue
        has_pure_test = any(d in pure_unit_suites for d in rev.get(rel, ()))
        if has_pure_test:
            continue
        if rel not in added and rel in allowlist:
            continue
        problems.append(
            f"{rel}: Rule 1 — pure sim/ai module has no zero-DB unit suite (add one instead of DB-only tests)"
        )

    # Rules 2, 3b, 4 on changed test files
    for rel in sorted(changed):
        if not (rel.startswith("tests/") and rel.endswith(".gd") and "/support/" not in rel):
            continue
        p = root / rel
        if not p.is_file():
            continue
        src = p.read_text(encoding="utf-8", errors="ignore")

        # Rule 4: freeze new SceneTree/LeagueScreen UI suites
        if rel in added and Path(rel).name.startswith("test_"):
            if LEAGUE_SCREEN_RE.search(src) or SCENE_LOAD_RE.search(src):
                problems.append(
                    f"{rel}: Rule 4 — new UI scene test suite is frozen; use tools/e2e/ui_robot/ or pure view-model unit tests"
                )

        if rel not in db_suites:
            continue

        base_src = "" if rel in added else (_git_show(root, base_ref, rel) or "")
        head_funcs = _extract_functions(src)
        base_funcs = _extract_functions(base_src)
        before_each_boots = bool(BOOT_CALL_RE.search(head_funcs.get("before_each", "")))

        for fname, body in sorted(head_funcs.items()):
            if base_funcs.get(fname) == body:
                continue
            if (fname.startswith("test_") or fname == "before_each") and SEASON_CREATE_RE.search(body):
                problems.append(
                    f"{rel}: Rule 3 — `{fname}` calls LeagueSeason.create(); mint once in before_all and restore snapshot"
                )
            if not fname.startswith("test_"):
                continue
            if not (before_each_boots or BOOT_CALL_RE.search(body)):
                continue
            pure_hits: set[str] = set()
            non_pure_hit = False
            for ident in IDENT_RE.findall(body):
                target = cls_to_path.get(ident)
                if target is None:
                    continue
                if target in pure_sim:
                    pure_hits.add(ident)
                elif target.startswith(("scripts/sim/", "scripts/ai/", "scripts/data/")):
                    non_pure_hit = True
                    break
            if pure_hits and not non_pure_hit:
                names = ", ".join(sorted(pure_hits)[:4])
                problems.append(
                    f"{rel}: Rule 2 — `{fname}` boots DB/season to assert only pure module(s): {names}"
                )

    return problems


def generate_allowlist(graph: dict, out_path: Path) -> set[str]:
    pure_sim, pure_unit_suites, db_suites = classify_modules(graph)
    rev: dict[str, set[str]] = graph["reverse"]
    entries: set[str] = set()
    for s in sorted(pure_sim):
        direct = [d for d in rev.get(s, ()) if d in pure_unit_suites or d in db_suites]
        if direct and not any(d in pure_unit_suites for d in direct):
            entries.add(s)
    write_allowlist(out_path, entries)
    return entries


def self_test() -> int:
    problems: list[str] = []
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        (root / "scripts/sim/pure").mkdir(parents=True)
        (root / "scripts/data").mkdir(parents=True)
        (root / "tests/unit").mkdir(parents=True)
        (root / "tests/test_db.gd").write_text(
            "extends GdToolsTest\n"
            "func before_each() -> void:\n"
            "\tvar s := _fresh('x')\n"
            "func test_pure_via_db() -> void:\n"
            "\tvar x := PureCalc.add(1, 2)\n"
            "\tassert_eq(x, 3)\n"
            "func test_create_in_test() -> void:\n"
            "\tLeagueSeason.create('a', 'b', '', 1)\n",
            encoding="utf-8",
        )
        (root / "tests/unit/test_bad_unit.gd").write_text(
            "extends GdToolsTest\nconst TAGS := ['unit']\n",
            encoding="utf-8",
        )
        (root / "tests/test_new_ui.gd").write_text(
            "extends GdToolsTest\nvar s := LeagueScreen.new()\n",
            encoding="utf-8",
        )
        fake_graph = {
            "forward": {
                "scripts/sim/pure/calc.gd": set(),
                "scripts/data/pl_db.gd": set(),
                "tests/test_db.gd": {"scripts/data/pl_db.gd", "scripts/sim/pure/calc.gd"},
                "tests/unit/test_bad_unit.gd": {"scripts/data/pl_db.gd"},
                "tests/test_new_ui.gd": set(),
            },
            "reverse": {
                "scripts/sim/pure/calc.gd": {"tests/test_db.gd"},
                "scripts/data/pl_db.gd": {"tests/test_db.gd", "tests/unit/test_bad_unit.gd"},
            },
            "class_index": {"PureCalc": ["scripts/sim/pure/calc.gd"]},
        }
        al = root / "allowlist.json"
        write_allowlist(al, set())
        errs = check_repo(
            root,
            base_ref="origin/main",
            graph=fake_graph,
            allowlist_path=al,
            changed={"scripts/sim/pure/calc.gd", "tests/test_db.gd", "tests/test_new_ui.gd"},
            added={"scripts/sim/pure/calc.gd", "tests/test_new_ui.gd"},
        )
        joined = "\n".join(errs)
        for token in ("Rule 1", "Rule 2", "Rule 3", "Rule 4"):
            if token not in joined:
                problems.append(f"self-test missed {token}: {errs}")
    if problems:
        print("test-purity self-test FAILED:", file=sys.stderr)
        for line in problems:
            print(f"  {line}", file=sys.stderr)
        return 1
    print("test-purity self-test OK (Rules 1-4 caught pure/DB/unit/UI violations).")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--base", default="")
    parser.add_argument("--generate-allowlist", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    graph = dep_graph.build_graph()
    al_path = ROOT / ALLOWLIST_REL
    if args.generate_allowlist:
        entries = generate_allowlist(graph, al_path)
        print(f"wrote {len(entries)} grandfathered pure-sim module(s) to {ALLOWLIST_REL}")
        return 0
    base = args.base.strip() or None
    problems = check_repo(ROOT, base, graph, al_path)
    if problems:
        print(f"test-purity FAIL ({len(problems)} violation(s)):", file=sys.stderr)
        for line in problems:
            print(f"  {line}", file=sys.stderr)
        return 1
    pure_sim, pure_suites, db_suites = classify_modules(graph)
    print(f"test-purity OK (pure_sim={len(pure_sim)}, pure_suites={len(pure_suites)}, db_suites={len(db_suites)})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
