#!/usr/bin/env python3
"""Prune GitHub wiki Evidence pages and unreferenced screenshots/logs.

Keeps:
- Evidence pages for the last N merged PRs (plus open PRs and open `resolved` issues).
- The last M UX playtest runs.
- All screenshots/logs under `evidence/` still referenced by any remaining wiki `.md` file
  (including non-evidence pages such as Design Records).
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

PR_REF_RE = re.compile(r"(?:/pull/|#)(\d+)\b")
PLAYTEST_DATE_RE = re.compile(r"ux-playtest-(\d{8})")
ISSUE_NUM_RE = re.compile(r"^issue-(\d+)$")
PR_NUM_RE = re.compile(r"^pr-(\d+)$")
LINK_TARGET_RE = re.compile(r"\]\(([^)\s]+)")
HTML_SRC_RE = re.compile(r"""(?:src|href)=["']([^"']+)["']""")


def run_gh_json(args: list[str]) -> list[dict]:
    proc = subprocess.run(
        ["gh", *args],
        check=True,
        capture_output=True,
        text=True,
    )
    return json.loads(proc.stdout or "[]")


def fetch_keep_sets(repo: str, keep_prs: int) -> tuple[set[int], set[int]]:
    merged = run_gh_json(
        ["pr", "list", "-R", repo, "--state", "merged", "--limit", str(keep_prs), "--json", "number"]
    )
    open_prs = run_gh_json(
        ["pr", "list", "-R", repo, "--state", "open", "--limit", "200", "--json", "number"]
    )
    open_resolved = run_gh_json(
        [
            "issue",
            "list",
            "-R",
            repo,
            "--state",
            "open",
            "--label",
            "resolved",
            "--limit",
            "200",
            "--json",
            "number",
        ]
    )
    kept_prs = {int(item["number"]) for item in merged} | {int(item["number"]) for item in open_prs}
    kept_issues = {int(item["number"]) for item in open_resolved}
    return kept_prs, kept_issues


def parse_evidence_index(index_path: Path) -> tuple[dict[str, tuple[str, str]], dict[str, list[tuple[str, str, str]]]]:
    issue_rows: dict[str, tuple[str, str]] = {}
    playtest_rows: dict[str, list[tuple[str, str, str]]] = {}
    if not index_path.exists():
        return issue_rows, playtest_rows

    for raw in index_path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        if not line.startswith("|") or not line.endswith("|"):
            continue
        cells = [c.strip() for c in line.strip("|").split("|")]
        if not cells or all(set(c) <= {"-", ":"} for c in cells):
            continue
        if cells[0].lower() in {"issue", "run"}:
            continue

        link_match = LINK_TARGET_RE.search(cells[-1])
        if not link_match:
            continue
        target = link_match.group(1).strip()
        slug = target.removesuffix(".md").removeprefix("evidence/").strip("/")

        if PLAYTEST_DATE_RE.search(slug):
            run_col = cells[0]
            scope_col = cells[1] if len(cells) >= 4 else ""
            issues_col = cells[2] if len(cells) >= 4 else (cells[1] if len(cells) >= 3 else "")
            playtest_rows.setdefault(slug, []).append((run_col, scope_col, issues_col))
        else:
            issue_col = cells[0]
            status_col = cells[1] if len(cells) >= 3 else ""
            if slug not in issue_rows or len(issue_col) > len(issue_rows[slug][0]):
                issue_rows[slug] = (issue_col, status_col)

    return issue_rows, playtest_rows


def extract_pr_numbers(text: str) -> set[int]:
    return {int(m.group(1)) for m in PR_REF_RE.finditer(text)}


def sort_key_for_slug(slug: str) -> tuple[int, str]:
    m = ISSUE_NUM_RE.match(slug) or PR_NUM_RE.match(slug)
    if m:
        return (int(m.group(1)), slug)
    return (-1, slug)


def collect_referenced_assets(wiki_dir: Path) -> set[str]:
    refs: set[str] = set()
    for md_path in wiki_dir.rglob("*.md"):
        if ".git" in md_path.parts:
            continue
        text = md_path.read_text(encoding="utf-8", errors="replace")
        for pattern in (LINK_TARGET_RE, HTML_SRC_RE):
            for match in pattern.finditer(text):
                raw = match.group(1).split("#", 1)[0].split("?", 1)[0].strip()
                if not raw or raw.startswith(("http://", "https://", "mailto:")):
                    continue
                norm = raw.lstrip("./")
                refs.add(norm)
                refs.add(Path(norm).name)
    return refs


def rebuild_evidence_md(
    kept_issue_slugs: list[str],
    kept_playtest_slugs: list[str],
    issue_rows: dict[str, tuple[str, str]],
    playtest_rows: dict[str, list[tuple[str, str, str]]],
    keep_prs: int,
    keep_playtests: int,
) -> str:
    lines = [
        "# Evidence",
        "",
        f"Proof of issue resolution and UX playtests (auto-pruned daily to the last {keep_prs} PRs and {keep_playtests} playtests).",
        "",
        "## Bug resolutions",
        "",
        "| Issue | Status | Page |",
        "|-------|--------|------|",
    ]
    for slug in sorted(kept_issue_slugs, key=sort_key_for_slug, reverse=True):
        if slug in issue_rows:
            issue_col, status_col = issue_rows[slug]
        else:
            m = ISSUE_NUM_RE.match(slug)
            issue_col = f"#{m.group(1)}" if m else slug
            status_col = "kept"
        lines.append(f"| {issue_col} | {status_col} | [evidence/{slug}](evidence/{slug}) |")

    lines.extend(
        [
            "",
            "## UX playtest runs",
            "",
            "| Run | Scope | Issues | Page |",
            "|-----|-------|--------|------|",
        ]
    )
    for slug in kept_playtest_slugs:
        rows = playtest_rows.get(slug)
        if rows:
            for run_col, scope_col, issues_col in rows:
                lines.append(f"| {run_col} | {scope_col} | {issues_col} | [evidence/{slug}](evidence/{slug}) |")
        else:
            m = PLAYTEST_DATE_RE.search(slug)
            date_str = f"{m.group(1)[:4]}-{m.group(1)[4:6]}-{m.group(1)[6:8]}" if m else slug
            lines.append(f"| {date_str} | UX playtest | | [evidence/{slug}](evidence/{slug}) |")

    lines.append("")
    return "\n".join(lines)


def prune_wiki(
    wiki_dir: Path,
    repo: str,
    keep_prs: int,
    keep_playtests: int,
    dry_run: bool,
) -> int:
    evidence_dir = wiki_dir / "evidence"
    index_path = wiki_dir / "Evidence.md"
    if not evidence_dir.is_dir():
        print("No evidence/ directory found; nothing to prune.")
        return 0

    kept_prs, open_resolved_issues = fetch_keep_sets(repo, keep_prs)
    issue_rows, playtest_rows = parse_evidence_index(index_path)

    all_md = sorted(evidence_dir.glob("*.md"))
    playtest_files: list[tuple[str, str, Path]] = []
    other_files: list[tuple[str, Path]] = []
    for path in all_md:
        slug = path.stem
        m = PLAYTEST_DATE_RE.search(slug)
        if m:
            playtest_files.append((m.group(1), slug, path))
        else:
            other_files.append((slug, path))

    playtest_files.sort(key=lambda item: (item[0], item[1]), reverse=True)
    kept_playtest_slugs = [slug for _, slug, _ in playtest_files[:keep_playtests]]
    pruned_md: list[Path] = [path for _, _, path in playtest_files[keep_playtests:]]

    kept_issue_slugs: list[str] = []
    for slug, path in other_files:
        keep = False
        issue_match = ISSUE_NUM_RE.match(slug)
        pr_match = PR_NUM_RE.match(slug)
        if issue_match and int(issue_match.group(1)) in open_resolved_issues:
            keep = True
        elif pr_match and int(pr_match.group(1)) in kept_prs:
            keep = True
        else:
            body = path.read_text(encoding="utf-8", errors="replace")
            row_text = " ".join(issue_rows.get(slug, ("", "")))
            referenced_prs = extract_pr_numbers(body) | extract_pr_numbers(row_text)
            if referenced_prs & kept_prs:
                keep = True

        if keep:
            kept_issue_slugs.append(slug)
        else:
            pruned_md.append(path)

    if not dry_run:
        for path in pruned_md:
            path.unlink(missing_ok=True)
        new_index = rebuild_evidence_md(
            kept_issue_slugs=kept_issue_slugs,
            kept_playtest_slugs=kept_playtest_slugs,
            issue_rows=issue_rows,
            playtest_rows=playtest_rows,
            keep_prs=keep_prs,
            keep_playtests=keep_playtests,
        )
        index_path.write_text(new_index, encoding="utf-8")

    # For dry-run asset GC, simulate remaining .md files by excluding pruned_md
    pruned_set = set(pruned_md)
    if dry_run:
        refs: set[str] = set()
        for md_path in wiki_dir.rglob("*.md"):
            if ".git" in md_path.parts or md_path in pruned_set:
                continue
            text = md_path.read_text(encoding="utf-8", errors="replace")
            for pattern in (LINK_TARGET_RE, HTML_SRC_RE):
                for match in pattern.finditer(text):
                    raw = match.group(1).split("#", 1)[0].split("?", 1)[0].strip()
                    if not raw or raw.startswith(("http://", "https://", "mailto:")):
                        continue
                    norm = raw.lstrip("./")
                    refs.add(norm)
                    refs.add(Path(norm).name)
    else:
        refs = collect_referenced_assets(wiki_dir)

    pruned_assets: list[Path] = []
    for asset in sorted(evidence_dir.rglob("*")):
        if not asset.is_file() or asset.suffix.lower() == ".md":
            continue
        rel_wiki = asset.relative_to(wiki_dir).as_posix()
        rel_evidence = asset.relative_to(evidence_dir).as_posix()
        if rel_wiki not in refs and rel_evidence not in refs and asset.name not in refs:
            pruned_assets.append(asset)

    if not dry_run:
        for asset in pruned_assets:
            asset.unlink(missing_ok=True)
        for subdir in sorted(evidence_dir.rglob("*"), reverse=True):
            if subdir.is_dir():
                try:
                    subdir.rmdir()
                except OSError:
                    pass

    mode = "DRY RUN" if dry_run else "PRUNED"
    print(
        f"[{mode}] kept_prs={len(kept_prs)} open_resolved_issues={len(open_resolved_issues)} "
        f"kept_issue_pages={len(kept_issue_slugs)} kept_playtests={len(kept_playtest_slugs)} "
        f"removed_md={len(pruned_md)} removed_assets={len(pruned_assets)}"
    )
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Prune wiki Evidence pages and unreferenced assets.")
    parser.add_argument("--wiki-dir", type=Path, required=True, help="Path to cloned wiki repository")
    parser.add_argument("--repo", default="waigore/footballsim", help="GitHub owner/repo")
    parser.add_argument("--keep-prs", type=int, default=40, help="Number of recent merged PRs to keep")
    parser.add_argument("--keep-playtests", type=int, default=10, help="Number of recent playtests to keep")
    parser.add_argument("--dry-run", action="store_true", help="Preview pruning without modifying files")
    args = parser.parse_args()
    return prune_wiki(
        wiki_dir=args.wiki_dir,
        repo=args.repo,
        keep_prs=args.keep_prs,
        keep_playtests=args.keep_playtests,
        dry_run=args.dry_run,
    )


if __name__ == "__main__":
    sys.exit(main())
