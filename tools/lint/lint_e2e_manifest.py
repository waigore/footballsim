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
TIER3_REL = ".github/workflows/tier3.yml"
VALID_TIERS = frozenset({"pr", "pr_and_tier2", "pr_scoped_and_tier2", "tier2"})
PR_TIERS = frozenset({"pr", "pr_and_tier2"})
NIGHTLY_TIERS = frozenset({"pr_and_tier2", "pr_scoped_and_tier2", "tier2"})
SHARED_HELPERS = (
    "tools/e2e/e2e_runtime_gate.gd",
    "tools/e2e/e2e_scratch.gd",
)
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

        has_pr_paths = "pr_paths" in entry
        pr_paths = entry.get("pr_paths")
        if has_pr_paths and tier not in PR_TIERS:
            problems.append(f"{label}: pr_paths is only valid on PR tiers {sorted(PR_TIERS)}")

        if not isinstance(paths, list) or not paths:
            problems.append(f"{label}: paths must be a non-empty list")
            continue

        for raw_pat in paths:
            pat = str(raw_pat).strip().replace("\\", "/")
            if not pat:
                problems.append(f"{label}: empty path glob")
                continue
            if tier in PR_TIERS and not has_pr_paths and pat in BLANKET_GLOBS:
                problems.append(f"{label}: blanket catch-all glob {pat!r} is banned on PR tier")
            if not _glob_matches_any(root, pat):
                problems.append(f"{label}: path glob matches 0 files: {pat!r}")

        if has_pr_paths and tier in PR_TIERS:
            if not isinstance(pr_paths, list) or not pr_paths:
                problems.append(f"{label}: pr_paths must be a non-empty list")
            else:
                for raw_pat in pr_paths:
                    pat = str(raw_pat).strip().replace("\\", "/")
                    if not pat:
                        problems.append(f"{label}: empty pr_paths glob")
                        continue
                    if pat in BLANKET_GLOBS:
                        problems.append(f"{label}: blanket catch-all glob {pat!r} is banned in pr_paths")
                    if not _glob_matches_any(root, pat):
                        problems.append(f"{label}: pr_paths glob matches 0 files: {pat!r}")
                if tier in NIGHTLY_TIERS:
                    pr_normalized = {str(p).strip().replace("\\", "/") for p in pr_paths}
                    for helper in SHARED_HELPERS:
                        if helper not in pr_normalized:
                            problems.append(
                                f"{label}: pr_paths must list shared helper {helper!r}"
                            )

        if tier in NIGHTLY_TIERS:
            normalized = {str(p).strip().replace("\\", "/") for p in paths}
            for helper in SHARED_HELPERS:
                if helper not in normalized:
                    problems.append(
                        f"{label}: tier2 entry must list shared helper {helper!r} in paths"
                    )

    for missing in sorted(discovered - registered_scripts):
        problems.append(f"{missing}: SceneTree E2E script is not registered in {MANIFEST_REL}")

    return problems


def nightly_job_block(text: str) -> str:
    """Return the e2e-nightly job block of tier3.yml (two-space indented job)."""
    lines = text.splitlines()
    start = -1
    for idx, line in enumerate(lines):
        if line.strip() == "e2e-nightly:" and line.startswith("  "):
            start = idx
            break
    if start < 0:
        return ""
    out = [lines[start]]
    for line in lines[start + 1:]:
        if line.startswith("  ") and not line.startswith("   ") and line.strip() \
                and not line.strip().startswith("#"):
            break
        out.append(line)
    return "\n".join(out)


def validate_tier3(root: Path) -> list[str]:
    """Fail-closed: nightly E2E must be manifest-driven so no leg is omitted."""
    path = root / TIER3_REL
    if not path.is_file():
        return [f"{TIER3_REL}: workflow missing"]
    text = path.read_text(encoding="utf-8", errors="ignore")
    block = nightly_job_block(text)
    if not block:
        return [f"{TIER3_REL}: e2e-nightly job missing"]
    problems: list[str] = []
    for token in ("select_e2e.py", "--tier tier2", "--all"):
        if token not in text:
            problems.append(f"{TIER3_REL}: nightly E2E must run the manifest ({token} missing)")
    if "fromJSON(" not in block:
        problems.append(
            f"{TIER3_REL}: e2e-nightly matrix must come from the manifest (fromJSON missing)"
        )
    if re.search(r"(?m)^\s*(?:-\s*)?script:\s*tools/e2e/", block):
        problems.append(
            f"{TIER3_REL}: e2e-nightly hard-codes a leg; nightly legs must come from the manifest"
        )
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
        (root / "tools/e2e/e2e_runtime_gate.gd").write_text("extends RefCounted\n", encoding="utf-8")
        (root / "tools/e2e/e2e_scratch.gd").write_text("extends RefCounted\n", encoding="utf-8")
        wf_dir = root / ".github/workflows"
        wf_dir.mkdir(parents=True)
        (wf_dir / "tier3.yml").write_text(
            "jobs:\n"
            "  e2e-plan:\n"
            "    steps:\n"
            "      - run: python tools/ci/select_e2e.py --tier tier2 --all --format matrix\n"
            "  e2e-nightly:\n"
            "    strategy:\n"
            "      matrix:\n"
            "        include: ${{ fromJSON(needs.e2e-plan.outputs.matrix) }}\n",
            encoding="utf-8",
        )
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

        mpath.write_text(
            '[[e2e]]\n'
            'name = "night"\n'
            'script = "tools/e2e/ok.gd"\n'
            'tier = "tier2"\n'
            'budget_seconds = 60\n'
            'paths = ["scripts/sim/x/**"]\n',
            encoding="utf-8",
        )
        helper_errs = "\n".join(validate_manifest(root, mpath))
        if "shared helper" not in helper_errs:
            problems.append(f"self-test missed shared-helper rule: {helper_errs}")

        mpath.write_text(
            '[[e2e]]\n'
            'name = "tier2_bad_pr_paths"\n'
            'script = "tools/e2e/ok.gd"\n'
            'tier = "tier2"\n'
            'budget_seconds = 60\n'
            'pr_paths = ["scripts/sim/x/**"]\n'
            'paths = ["scripts/sim/x/**", "tools/e2e/e2e_runtime_gate.gd", "tools/e2e/e2e_scratch.gd"]\n',
            encoding="utf-8",
        )
        t2_pr_errs = "\n".join(validate_manifest(root, mpath))
        if "only valid on PR tiers" not in t2_pr_errs:
            problems.append(f"self-test missed pr_paths on tier2: {t2_pr_errs}")

        mpath.write_text(
            '[[e2e]]\n'
            'name = "both_ok"\n'
            'script = "tools/e2e/ok.gd"\n'
            'tier = "pr_and_tier2"\n'
            'budget_seconds = 60\n'
            'pr_paths = ["scripts/sim/x/foo.gd", "tools/e2e/e2e_runtime_gate.gd", "tools/e2e/e2e_scratch.gd"]\n'
            'paths = ["scripts/sim/**", "tools/e2e/e2e_runtime_gate.gd", "tools/e2e/e2e_scratch.gd"]\n',
            encoding="utf-8",
        )
        both_ok_errs = validate_manifest(root, mpath)
        if both_ok_errs:
            problems.append(f"self-test valid pr_and_tier2 failed: {both_ok_errs}")

        mpath.write_text(
            '[[e2e]]\n'
            'name = "both_bad"\n'
            'script = "tools/e2e/ok.gd"\n'
            'tier = "pr_and_tier2"\n'
            'budget_seconds = 60\n'
            'pr_paths = ["scripts/sim/**", "scripts/sim/missing.gd"]\n'
            'paths = ["scripts/sim/**", "tools/e2e/e2e_runtime_gate.gd", "tools/e2e/e2e_scratch.gd"]\n',
            encoding="utf-8",
        )
        both_bad_errs = "\n".join(validate_manifest(root, mpath))
        for token in ("blanket catch-all glob", "pr_paths glob matches 0 files", "pr_paths must list shared helper"):
            if token not in both_bad_errs:
                problems.append(f"self-test missed pr_paths {token!r}: {both_bad_errs}")

        (wf_dir / "tier3.yml").write_text(
            "jobs:\n"
            "  e2e-nightly:\n"
            "    strategy:\n"
            "      matrix:\n"
            "        include:\n"
            "          - script: tools/e2e/ok.gd\n",
            encoding="utf-8",
        )
        tier3_errs = "\n".join(validate_tier3(root))
        for token in ("hard-codes a leg", "select_e2e.py", "fromJSON"):
            if token not in tier3_errs:
                problems.append(f"self-test missed tier3 {token!r}: {tier3_errs}")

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
    problems = validate_manifest(ROOT, manifest_path) + validate_tier3(ROOT)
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
