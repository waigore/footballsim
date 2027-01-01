#!/usr/bin/env python3
"""Fail-closed linter for tools/e2e/e2e_manifest.toml.

Ensures every SceneTree script in tools/e2e/ is registered with a valid tier,
positive budget, real path globs, and no blanket catch-all globs on PR legs.

Usage:
    python tools/lint/lint_e2e_manifest.py
    python tools/lint/lint_e2e_manifest.py --self-test
"""

from __future__ import annotations

import argparse
import re
import sys
import tempfile
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:
    import tomli as tomllib  # type: ignore

ROOT = Path(__file__).resolve().parents[2]
MANIFEST_REL = "tools/e2e/e2e_manifest.toml"
E2E_DIR_REL = "tools/e2e"
VALID_TIERS = frozenset({"pr", "pr_scoped_and_tier2", "tier2"})
BLANKET_GLOBS = frozenset({"*", "**", "**/*", "scripts/**", "scripts/sim/**", "tools/**"})
EXTENDS_SCENETREE_RE = re.compile(r"(?m)^\s*extends\s+SceneTree\b")


def load_manifest(path: Path) -> list[dict]:
    data = tomllib.loads(path.read_text(encoding="utf-8"))
    entries = data.get("e2e")
    if not isinstance(entries, list):
        raise ValueError(f"{path}: expected [[e2e]] array")
    return [e for e in entries if isinstance(e, dict)]


def discover_e2e_scripts(root: Path) -> set[str]:
    base = root / E2E_DIR_REL
    if not base.is_dir():
        return set()
    found: set[str] = set()
    for path in sorted(base.glob("*.gd")):
        text = path.read_text(encoding="utf-8", errors="ignore")
        if EXTENDS_SCENETREE_RE.search(text):
            found.add(path.relative_to(root).as_posix())
    return found


def _glob_matches_any(root: Path, pattern: str) -> bool:
    pat = pattern.replace("\\", "/")
    if any(ch in pat for ch in ("*", "?", "[")):
        try:
            for hit in root.glob(pat):
                if hit.exists():
                    return True
        except ValueError:
            return False
        return False
    return (root / pat).exists()


def validate_manifest(root: Path, manifest_path: Path) -> list[str]:
    problems: list[str] = []
    if not manifest_path.is_file():
        return [f"{manifest_path}: manifest missing"]
    try:
        entries = load_manifest(manifest_path)
    except Exception as exc:
        return [f"{manifest_path}: parse error ({exc})"]

    discovered = discover_e2e_scripts(root)
    seen_names: set[str] = set()
    registered_scripts: set[str] = set()

    for idx, entry in enumerate(entries):
        name = str(entry.get("name") or "").strip()
        script = str(entry.get("script") or "").strip().replace("\\", "/")
        tier = str(entry.get("tier") or "").strip()
        budget = entry.get("budget_seconds")
        paths = entry.get("paths")

        label = name or f"entry[{idx}]"
        if not name:
            problems.append(f"{label}: missing name")
        elif name in seen_names:
            problems.append(f"{label}: duplicate name")
        seen_names.add(name)

        if not script:
            problems.append(f"{label}: missing script")
        elif not (root / script).is_file():
            problems.append(f"{label}: script does not exist: {script}")
        registered_scripts.add(script)

        if tier not in VALID_TIERS:
            problems.append(f"{label}: invalid tier {tier!r} (valid: {sorted(VALID_TIERS)})")

        if isinstance(budget, bool) or not isinstance(budget, (int, float)) or budget <= 0:
            problems.append(f"{label}: budget_seconds must be positive number, got {budget!r}")

        if not isinstance(paths, list) or not paths:
            problems.append(f"{label}: paths must be a non-empty list")
            continue

        for raw_pat in paths:
            pat = str(raw_pat).strip().replace("\\", "/")
            if not pat:
                problems.append(f"{label}: empty path glob")
                continue
            if tier == "pr" and pat in BLANKET_GLOBS:
                problems.append(f"{label}: blanket catch-all glob {pat!r} is banned on PR tier")
            if not _glob_matches_any(root, pat):
                problems.append(f"{label}: path glob matches 0 files: {pat!r}")

    for missing in sorted(discovered - registered_scripts):
        problems.append(f"{missing}: SceneTree E2E script is not registered in {MANIFEST_REL}")

    return problems


def self_test() -> int:
    problems: list[str] = []
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        (root / "tools/e2e").mkdir(parents=True)
        (root / "scripts/sim/x").mkdir(parents=True)
        (root / "scripts/sim/x/foo.gd").write_text("extends RefCounted\n", encoding="utf-8")
        (root / "tools/e2e/ok.gd").write_text("extends SceneTree\n", encoding="utf-8")
        (root / "tools/e2e/unreg.gd").write_text("extends SceneTree\n", encoding="utf-8")
        mpath = root / "tools/e2e/e2e_manifest.toml"
        mpath.write_text(
            '[[e2e]]\n'
            'name = "ok"\n'
            'script = "tools/e2e/ok.gd"\n'
            'tier = "pr"\n'
            'budget_seconds = 60\n'
            'paths = ["scripts/sim/**", "scripts/sim/nonexistent/**"]\n',
            encoding="utf-8",
        )
        errs = validate_manifest(root, mpath)
        joined = "\n".join(errs)
        for token in ("blanket catch-all", "matches 0 files", "unreg.gd"):
            if token not in joined:
                problems.append(f"self-test missed {token!r}: {errs}")

        (root / "tools/e2e/unreg.gd").unlink()
        mpath.write_text(
            '[[e2e]]\n'
            'name = "ok"\n'
            'script = "tools/e2e/ok.gd"\n'
            'tier = "pr"\n'
            'budget_seconds = 60\n'
            'paths = ["scripts/sim/x/**"]\n',
            encoding="utf-8",
        )
        clean = validate_manifest(root, mpath)
        if clean:
            problems.append(f"self-test clean manifest failed: {clean}")

    if problems:
        print("lint-e2e-manifest self-test FAILED:", file=sys.stderr)
        for line in problems:
            print(f"  {line}", file=sys.stderr)
        return 1
    print("lint-e2e-manifest self-test OK (unregistered, blanket glob, dead glob caught).")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    manifest_path = ROOT / MANIFEST_REL
    problems = validate_manifest(ROOT, manifest_path)
    if problems:
        print(f"e2e-manifest FAIL ({len(problems)} error(s)):", file=sys.stderr)
        for line in problems:
            print(f"  {line}", file=sys.stderr)
        return 1
    entries = load_manifest(manifest_path)
    print(f"e2e-manifest OK ({len(entries)} registered E2E script(s)).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
