#!/usr/bin/env python3
"""Fail if a PR title/body uses GitHub closing keywords with an issue ref.

Hard ban: close|closes|closed|fix|fixes|fixed|resolve|resolves|resolved
followed by #N, owner/repo#N, or a github.com/.../issues/N URL. Squash merge
turns title+body into the commit message, so both surfaces are scanned.
Non-closing cites (Refs #N, Links #N, Part of #N, bare #N) are allowed.
See docs/pull-requests.md.
"""

from __future__ import annotations

import argparse
import re
import sys

KEYWORDS = (
    "close",
    "closes",
    "closed",
    "fix",
    "fixes",
    "fixed",
    "resolve",
    "resolves",
    "resolved",
)

_KW = "|".join(KEYWORDS)
_REF = (
    r"(?:"
    r"https?://github\.com/[\w.-]+/[\w.-]+/issues/\d+"
    r"|[\w.-]+/[\w.-]+#\d+"
    r"|#\d+"
    r")"
)
PATTERN = re.compile(
    rf"(?i)\b(?P<kw>{_KW})\b\s*:?\s*(?P<ref>{_REF})",
)

SELF_TESTS: list[tuple[str, str, bool, str]] = [
    ("Fixes #12", "", True, "body Fixes #N"),
    ("", "Closes: #99", True, "Closes with colon"),
    ("RESOLVED #3", "", True, "uppercase keyword"),
    ("fix waigore/footballsim#10", "", True, "owner/repo#N"),
    (
        "",
        "Closed https://github.com/waigore/footballsim/issues/5",
        True,
        "issue URL",
    ),
    ("feat: something (#12)", "Refs #12", False, "non-closing cite"),
    ("", "Links #12 (review-issue closes).", False, "Links"),
    ("", "Part of #12; Closes nothing on merge.", False, "Closes nothing"),
    ("", "This PR fixes them.", False, "fixes without ref"),
    ("", "fixed in #12 yesterday", False, "words between keyword and ref"),
    ("", "closing #12 soon", False, "closing is not a keyword"),
]


def find_hits(text: str) -> list[re.Match[str]]:
    if not text:
        return []
    return list(PATTERN.finditer(text))


def _load_text(raw: str | None) -> str:
    if raw is None:
        return ""
    if raw.startswith("@") and len(raw) > 1:
        path = raw[1:]
        with open(path, encoding="utf-8") as fh:
            return fh.read()
    return raw


def format_hits(surface: str, text: str) -> list[str]:
    lines: list[str] = []
    for match in find_hits(text):
        snippet = match.group(0).replace("\n", " ")
        lines.append(f"{surface}: {snippet}")
    return lines


def run_self_test() -> int:
    failed = 0
    for title, body, expect_fail, label in SELF_TESTS:
        hits = format_hits("title", title) + format_hits("body", body)
        got_fail = bool(hits)
        if got_fail != expect_fail:
            failed += 1
            print(
                f"FAIL {label}: expected_fail={expect_fail} got={got_fail} hits={hits}",
                file=sys.stderr,
            )
    if failed:
        print(f"{failed} self-test case(s) failed.", file=sys.stderr)
        return 1
    print(f"All {len(SELF_TESTS)} self-test cases passed.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--title", default="", help="PR title, or @path")
    parser.add_argument("--body", default="", help="PR body, or @path")
    parser.add_argument(
        "--self-test",
        action="store_true",
        help="Run embedded samples and exit",
    )
    args = parser.parse_args()

    if args.self_test:
        return run_self_test()

    title = _load_text(args.title)
    body = _load_text(args.body)
    hits = format_hits("title", title) + format_hits("body", body)
    if hits:
        print("PR closing-keyword failures:", file=sys.stderr)
        for line in hits:
            print(f"  {line}", file=sys.stderr)
        print(
            "\nHard ban: do not use GitHub closing keywords "
            "(close/closes/closed/fix/fixes/fixed/resolve/resolves/resolved) "
            "with an issue ref in the PR title or body. "
            "Cite with Refs #N / Links #N / Part of #N; "
            "review-issue-agent closes issues. "
            "Do not use the Development sidebar link for auto-close either.",
            file=sys.stderr,
        )
        return 1

    print("PR title and body have no GitHub closing keywords.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
