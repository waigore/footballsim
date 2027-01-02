#!/usr/bin/env python3
"""Static layout-scaling lint for UI scripts.

Flags fixed-height UI containers that combine hardcoded height constants with
density-scaled text or pill sizing without deriving the height through
ChromeRhythm, UiTypography, ChromeDensity, or a content-driven height helper.
Non-text decoration constants (accents, dividers, icons, tracks, radii) are
ignored. Pre-existing violations live in a shrink-only allowlist.

    python tools/lint/lint_layout_scaling.py --base origin/main
    python tools/lint/lint_layout_scaling.py --self-test
    python tools/lint/lint_layout_scaling.py --generate-allowlist

See docs/requirements.md REQ-P1-07 and the wiki UX — Visual rubrics page.
"""

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ALLOWLIST_REL = "data/layout_scaling_allowlist.json"
SCOPE_PREFIXES = ("scripts/ui/", "ui/components/")
EXCLUDED_PATHS = frozenset({
    "scripts/ui/chrome_rhythm.gd",
    "scripts/ui/chrome_density.gd",
    "scripts/ui/ui_typography.gd",
})

RULE_HEIGHT = "fixed_height_with_scaled_text"
RULE_RECT = "fixed_container_rect_height"
RULE_KEYS = (RULE_HEIGHT, RULE_RECT)

FIXED_HEIGHT_CONSTANTS = frozenset({
    "CARD_H", "CARD_TOUCH_H", "ROW_H", "ROW_TOUCH_H", "PANEL_H", "CHIP_H",
    "ITEM_H", "STRIP_H", "HEAD_H", "HEADER_H", "BANNER_H", "PILL_H", "LINE_H",
    "BOX_H", "PLATE_H", "BADGE_H", "TILE_H", "SAVE_ROW_H", "TAP_ROW_H",
})
RECT_HEIGHT_CONSTANTS = frozenset({
    "CARD_H", "CARD_TOUCH_H", "ROW_H", "ROW_TOUCH_H", "HEAD_H", "BANNER_H",
    "PANEL_H", "STRIP_H", "CHIP_H",
})

NON_TEXT_CONST_RE = re.compile(
    r"(?:ACCENT|STRIPE|DIVIDER|RULE|FLAG|ICON|GAP|PAD|MARGIN|RADIUS|BORDER"
    r"|SLIDER|TRACK|DOT|MARK|DASH|TICK|CURSOR|SCROLLBAR|THUMB|HANDLE|KNOB|GLYPH)"
)

CONST_NUM_RE = re.compile(
    r"(?m)^[ \t]*(?:const|var)\s+([A-Z][A-Z0-9_]*)\s*(?::\s*[A-Za-z_]\w*)?\s*"
    r"(?::=|=)\s*[+-]?\d+(?:\.\d+)?\s*$"
)
FUNC_HEAD_RE = re.compile(r"(?m)^(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(")
SIMPLE_ASSIGN_RE = re.compile(
    r"(?m)^[ \t]*(?:var\s+)?([a-z_]\w*)\s*(?::\s*[A-Za-z_][\w\[\]\.]*)?\s*(?::=|=(?!>))\s*(.+)$"
)

SCALED_TEXT_RE = re.compile(
    r"\bChromeDensity\.(?:read_size|min_units)\b"
    r"|\bUiTypography\.\w+"
    r"|\bStoryPill\.height_for\b"
    r"|\bLeagueReportCompact\.name_px\b"
    r"|\bWikiText\.\w+"
    r"|\bLeafText\.\w+"
)

HEIGHT_HELPER_METHOD_RE = re.compile(
    r"\b(?!UiChrome\.tap_h\b)[A-Za-z_]\w*\.(?:[A-Za-z_]*height\w*|"
    r"[A-Za-z_]*_h|[A-Za-z_]*_pitch)\s*\("
)
LOCAL_HEIGHT_CALL_RE = re.compile(
    r"(?<![.\w])[a-z_]\w*(?:height\w*|_h|_pitch)\s*\("
)
RHYTHM_DERIVE_RE = re.compile(
    r"\bChromeRhythm\.(?:pitch|stack_pitch|box_h|ascent|descent)\b"
    r"|\bStoryPill\.height_for\b"
)
ANY_CONTENT_HELPER_RE = re.compile(
    r"\b(?:ChromeRhythm|UiTypography|ChromeDensity|WikiText|LeafText)\.\w+"
    r"|\bStoryPill\.height_for\b"
    r"|\bLeagueReportCompact\.name_px\b"
    r"|\bFont\b|\bget_height\b|\bget_ascent\b|\bget_descent\b"
    r"|\bmeasure_string\b|\bget_minimum_size\b"
)
EXPR_HELPER_RE = re.compile(
    r"\b(?:ChromeRhythm|UiTypography|ChromeDensity)\.\w+\s*\("
    r"|\b(?!UiChrome\.tap_h\b)[A-Za-z_]\w*\.[A-Za-z_]\w*"
    r"(?:height\w*|\w*_h|_pitch)\s*\("
    r"|(?<![.\w])[a-z_]\w*(?:height\w*|_h|_pitch)\s*\("
)
HEIGHT_VAR_RE = re.compile(r"(?:^|_)(?:h|height|ht)$|height", re.IGNORECASE)
CONTENT_FUNC_NAME_RE = re.compile(r"(?:height|_h$|_pitch$)")
KEYWORD_RE = re.compile(
    r"\b(?:if|else|elif|and|or|not|true|false|null|float|int|bool|string|minf|maxf|"
    r"clampi|clampf|mini|maxi|abs|absf|round|roundf|ceil|ceilf|floor|floorf|is|in|as)\b"
)

COMMENT_RE = re.compile(r"#[^\n]*")
STRING_RE = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'')


def strip_comments_and_strings(text: str) -> str:
    out = []
    for line in text.splitlines(keepends=True):
        cleaned = STRING_RE.sub('""', line)
        idx = cleaned.find("#")
        if idx >= 0:
            cleaned = cleaned[:idx] + "\n" if cleaned.endswith("\n") else cleaned[:idx]
        out.append(cleaned)
    return "".join(out)


def _call_args(text: str, start: int) -> list[str]:
    args: list[str] = []
    current: list[str] = []
    depth = 0
    i = start
    while i < len(text):
        ch = text[i]
        if ch in "([{":
            depth += 1
            current.append(ch)
        elif ch in ")]}":
            if depth == 0:
                args.append("".join(current).strip())
                break
            depth -= 1
            current.append(ch)
        elif ch == "," and depth == 0:
            args.append("".join(current).strip())
            current = []
        else:
            current.append(ch)
        i += 1
    else:
        tail = "".join(current).strip()
        if tail:
            args.append(tail)
    return args


def _func_ranges(clean: str) -> list[tuple[int, int]]:
    starts = [m.start() for m in FUNC_HEAD_RE.finditer(clean)]
    ranges: list[tuple[int, int]] = []
    for idx, start in enumerate(starts):
        end = starts[idx + 1] if idx + 1 < len(starts) else len(clean)
        ranges.append((start, end))
    return ranges


def _func_body(clean: str, start: int, end: int) -> str:
    head_end = clean.find("\n", start)
    return clean[head_end + 1:end] if head_end >= 0 else ""


def _has_helper(text: str) -> bool:
    return bool(EXPR_HELPER_RE.search(text))


def _raw_vars_in_range(clean: str, start: int, end: int,
                       constants: set[str], until: int | None = None) -> set[str]:
    scoped = clean[start:end]
    limit = (until - start) if until is not None else len(scoped)
    raw: set[str] = set()
    for match in SIMPLE_ASSIGN_RE.finditer(scoped):
        if match.start() >= limit:
            break
        name = match.group(1)
        rhs = match.group(2).strip()
        if _has_helper(rhs):
            raw.discard(name)
            continue
        refs = set(re.findall(r"\b[A-Za-z_]\w*\b", rhs))
        if (refs & constants) or (refs & raw):
            raw.add(name)
        else:
            raw.discard(name)
    return raw


def scan_gd(rel: str, text: str) -> dict[str, int]:
    if rel in EXCLUDED_PATHS:
        return {RULE_HEIGHT: 0, RULE_RECT: 0}
    clean = strip_comments_and_strings(text)
    declared: dict[str, str] = {}
    for match in CONST_NUM_RE.finditer(clean):
        name = match.group(1)
        if NON_TEXT_CONST_RE.search(name):
            continue
        declared[name] = match.group(0)

    height_consts = set(declared) & FIXED_HEIGHT_CONSTANTS
    rect_consts = set(declared) & RECT_HEIGHT_CONSTANTS
    counts = {RULE_HEIGHT: 0, RULE_RECT: 0}

    if height_consts:
        uses_scaled = bool(SCALED_TEXT_RE.search(clean))
        derives = bool(RHYTHM_DERIVE_RE.search(clean))
        if not derives:
            for match in FUNC_HEAD_RE.finditer(clean):
                name = match.group(1)
                if not CONTENT_FUNC_NAME_RE.search(name):
                    continue
                span = _func_ranges(clean)
                for start, end in span:
                    if start == match.start():
                        body = _func_body(clean, start, end)
                        if ANY_CONTENT_HELPER_RE.search(body) or (
                            height_consts and any(c in body for c in height_consts)
                            and re.search(r"(?:maxf|minf|maxi|mini|clampf|ceilf)\s*\(", body)
                        ):
                            derives = True
                        break
        if uses_scaled and not derives:
            counts[RULE_HEIGHT] = 1

    if rect_consts:
        func_spans = _func_ranges(clean)

        def _raw_at(pos: int) -> set[str]:
            for start, end in func_spans:
                if start <= pos < end:
                    return _raw_vars_in_range(clean, start, end, rect_consts, pos)
            return set()

        rect_hits: set[int] = set()
        for match in re.finditer(r"\b(Rect2|Vector2)\s*\(", clean):
            kind = match.group(1)
            args = _call_args(clean, match.end())
            arg_index = 3 if kind == "Rect2" else 1
            if arg_index >= len(args):
                continue
            expr = args[arg_index]
            if _has_helper(expr):
                continue
            refs = set(re.findall(r"\b[A-Za-z_]\w*\b", expr))
            raw = _raw_at(match.start())
            hit = bool(refs & rect_consts)
            if not hit and kind == "Rect2":
                hit = bool(refs & raw)
            elif not hit:
                hit = any(r in raw and HEIGHT_VAR_RE.search(r) for r in refs)
            if hit and kind == "Vector2" and (refs & rect_consts):
                others = refs - rect_consts - raw - set(KEYWORD_RE.findall(expr))
                if others and not any(HEIGHT_VAR_RE.search(r) for r in others):
                    hit = False
            if hit:
                rect_hits.add(match.start())

        for match in re.finditer(
                r"\.(?:size\.y|custom_minimum_size\.y)\s*=\s*([^\n]+)", clean):
            expr = match.group(1)
            if _has_helper(expr):
                continue
            refs = set(re.findall(r"\b[A-Za-z_]\w*\b", expr))
            raw = _raw_at(match.start())
            if (refs & rect_consts) or (refs & raw):
                rect_hits.add(match.start())
        counts[RULE_RECT] = len(rect_hits)
    return counts


def in_scope_path(rel: str) -> bool:
    if rel in EXCLUDED_PATHS:
        return False
    return rel.endswith(".gd") and any(rel.startswith(p) for p in SCOPE_PREFIXES)


def iter_scope_files() -> list[str]:
    paths: list[str] = []
    for prefix in SCOPE_PREFIXES:
        root = ROOT / prefix
        if root.is_dir():
            paths.extend(
                p.relative_to(ROOT).as_posix()
                for p in sorted(root.rglob("*.gd"))
                if in_scope_path(p.relative_to(ROOT).as_posix())
            )
    return sorted(set(paths))


def read_tree() -> dict[str, str]:
    files: dict[str, str] = {}
    for rel in iter_scope_files():
        path = ROOT / rel
        if path.is_file():
            files[rel] = path.read_text(encoding="utf-8")
    return files


def scan_files(files: dict[str, str]) -> dict[str, dict[str, int]]:
    counts: dict[str, dict[str, int]] = {}
    for rel, text in files.items():
        if not in_scope_path(rel):
            continue
        result = scan_gd(rel, text)
        if any(result.values()):
            counts[rel] = result
    return counts


def validate_allowlist(data: object) -> list[str]:
    if not isinstance(data, dict):
        return ["allowlist is not a JSON object"]
    fails: list[str] = []
    for key in data:
        if key not in {"version", "entries"}:
            fails.append(f"unknown top-level key {key!r}")
    if data.get("version") != 1:
        fails.append("version is not 1")
    entries = data.get("entries")
    if not isinstance(entries, dict):
        fails.append("entries must be an object")
        entries = {}
    for path, entry in entries.items():
        if not isinstance(entry, dict):
            fails.append(f"{path}: entry must be an object")
            continue
        for key in entry:
            if key not in (*RULE_KEYS, "issue"):
                fails.append(f"{path}: unknown key {key!r}")
        for key in RULE_KEYS:
            if key not in entry:
                fails.append(f"{path}: missing key {key!r}")
            elif not isinstance(entry[key], int) or isinstance(entry[key], bool) \
                    or entry[key] < 0:
                fails.append(f"{path}: {key} must be a non-negative int")
        issue = entry.get("issue")
        if not isinstance(issue, int) or isinstance(issue, bool) or issue <= 0:
            fails.append(f"{path}: issue must be a positive issue number")
        if not in_scope_path(path):
            fails.append(f"{path}: out-of-scope allowlist path")
    return fails


def check_tree(counts: dict[str, dict[str, int]], allowlist: object) -> list[str]:
    fails = validate_allowlist(allowlist)
    if not isinstance(allowlist, dict):
        return fails
    entries = allowlist.get("entries")
    if not isinstance(entries, dict):
        return fails
    known = {path: entry for path, entry in entries.items() if isinstance(entry, dict)}
    for path, entry in sorted(known.items()):
        total = sum(int(entry.get(k, 0)) for k in RULE_KEYS)
        if total == 0:
            fails.append(f"{path}: stale all-zero allowlist entry — delete it")
        actual = counts.get(path)
        if actual is None:
            fails.append(f"{path}: stale allowlist entry names a clean or missing file — delete it")
            continue
        for key in RULE_KEYS:
            head = int(actual.get(key, 0))
            allowed = int(entry.get(key, 0))
            if head > allowed:
                fails.append(
                    f"{path}: {key} = {head} exceeds allowlist {allowed}"
                )
    for path, actual in sorted(counts.items()):
        if path in known:
            continue
        summary = ", ".join(f"{k}={actual.get(k, 0)}" for k in RULE_KEYS if actual.get(k, 0))
        fails.append(f"{path}: layout scaling violation outside the allowlist ({summary})")
    return fails


def check_diff_local(counts: dict[str, dict[str, int]],
                     base_counts: dict[str, dict[str, int]],
                     allowlist: object, base_al: object | None) -> list[str]:
    fails = validate_allowlist(allowlist)
    entries = allowlist.get("entries") if isinstance(allowlist, dict) else {}
    if not isinstance(entries, dict):
        entries = {}
    for path, head in sorted(counts.items()):
        entry = entries.get(path)
        base = base_counts.get(path)
        if entry is None:
            summary = ", ".join(f"{k}={head.get(k, 0)}" for k in RULE_KEYS if head.get(k, 0))
            fails.append(f"{path}: layout scaling violation outside the allowlist ({summary})")
            continue
        for key in RULE_KEYS:
            allowed = int(entry.get(key, 0))
            if int(head.get(key, 0)) > allowed:
                fails.append(f"{path}: {key} = {head.get(key, 0)} exceeds allowlist {allowed}")
            if base is not None and int(head.get(key, 0)) > int(base.get(key, 0)):
                fails.append(
                    f"{path}: {key} grew from {base.get(key, 0)} to {head.get(key, 0)} "
                    "relative to base ref"
                )
    if isinstance(allowlist, dict) and isinstance(base_al, dict):
        base_entries = base_al.get("entries") if isinstance(base_al.get("entries"), dict) else {}
        for path, entry in sorted(entries.items()):
            if not isinstance(entry, dict):
                continue
            prev = base_entries.get(path)
            if prev is None:
                fails.append(f"{path}: allowlist entry is new relative to the base ref")
                continue
            if not isinstance(prev, dict):
                continue
            for key in RULE_KEYS:
                if int(entry.get(key, 0)) > int(prev.get(key, 0)):
                    fails.append(
                        f"{path}: allowlist {key} grew from {prev.get(key, 0)} "
                        f"to {entry.get(key, 0)}"
                    )
            if int(entry.get("issue", 0)) != int(prev.get("issue", 0)):
                fails.append(f"{path}: allowlist issue changed relative to the base ref")
    return fails


def load_allowlist_file(path: Path) -> object:
    return json.loads(path.read_text(encoding="utf-8"))


def base_allowlist(base_ref: str) -> object | None:
    try:
        out = subprocess.check_output(
            ["git", "show", f"{base_ref}:{ALLOWLIST_REL}"],
            cwd=ROOT, text=True, stderr=subprocess.DEVNULL,
        )
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None
    try:
        return json.loads(out)
    except json.JSONDecodeError as error:
        return {"error": str(error)}


def _git_changed_paths(base_ref: str) -> tuple[set[str], set[str]]:
    changed: set[str] = set()
    added: set[str] = set()
    commands = [
        ["git", "diff", "--name-status", "--diff-filter=ACM", f"{base_ref}...HEAD"],
        ["git", "diff", "--name-status", "--diff-filter=ACM", "HEAD"],
    ]
    for cmd in commands:
        try:
            out = subprocess.check_output(cmd, cwd=ROOT, text=True, stderr=subprocess.DEVNULL)
        except (subprocess.CalledProcessError, FileNotFoundError):
            continue
        for line in out.splitlines():
            parts = line.strip().split("\t")
            if len(parts) >= 2:
                status, rel = parts[0], parts[-1].replace("\\", "/")
                changed.add(rel)
                if status.startswith("A"):
                    added.add(rel)
    return changed, added


def _git_show_file(ref: str, rel: str) -> str | None:
    try:
        return subprocess.check_output(
            ["git", "show", f"{ref}:{rel}"],
            cwd=ROOT, text=True, stderr=subprocess.DEVNULL,
        )
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None


def format_allowlist_entries(entries: dict[str, dict], default_issue: int = 0) -> str:
    lines = ["{", '  "version": 1,', '  "entries": {']
    keys = sorted(entries)
    for idx, rel in enumerate(keys):
        c = entries[rel]
        tail = "," if idx < len(keys) - 1 else ""
        issue = int(c.get("issue") or default_issue)
        lines.append(
            f'    "{rel}": {{"fixed_height_with_scaled_text": '
            f'{int(c.get(RULE_HEIGHT, 0))}, "fixed_container_rect_height": '
            f'{int(c.get(RULE_RECT, 0))}, "issue": {issue}}}{tail}'
        )
    lines.append("  }")
    lines.append("}")
    return "\n".join(lines) + "\n"


def format_allowlist(entries: dict[str, dict[str, int]], issue: int) -> str:
    return format_allowlist_entries(entries, issue)


def generate_allowlist(issue: int) -> int:
    target = ROOT / ALLOWLIST_REL
    if target.exists():
        print(f"{ALLOWLIST_REL} already exists; refusing to overwrite", file=sys.stderr)
        return 1
    known_issue = subprocess.run(
        ["gh", "issue", "view", str(issue), "--json", "number"],
        cwd=ROOT, capture_output=True, text=True,
    )
    if known_issue.returncode != 0:
        print(f"issue #{issue} not found", file=sys.stderr)
        return 1
    files = read_tree()
    counts = scan_files(files)
    entries = {path: dict(c) for path, c in counts.items()}
    text = format_allowlist(entries, issue)
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding="utf-8")
    print(f"wrote {ALLOWLIST_REL} ({len(entries)} entries, tracking issue #{issue})")
    return 0


def self_test() -> int:
    problems: list[str] = []

    def expect(name: str, condition: bool) -> None:
        if not condition:
            problems.append(f"self-test: {name}")

    clean_rhythm = (
        "const INFO_H := 16.0\n"
        "static func info_height() -> float:\n"
        "\treturn ChromeRhythm.pitch(INFO_H, UiTheme.bold(), UiTypography.resolve(&\"body\"))\n"
        "static func layout(vp: Vector2) -> Rect2:\n"
        "\tvar h := info_height()\n"
        "\treturn Rect2(0.0, 0.0, vp.x, h)\n"
    )
    expect("rhythm-derived height flagged", scan_gd("scripts/ui/a.gd", clean_rhythm)[RULE_HEIGHT] == 0)
    expect("rhythm-derived rect flagged", scan_gd("scripts/ui/a.gd", clean_rhythm)[RULE_RECT] == 0)

    fixed_text = (
        "const CARD_H := 84.0\n"
        "func build(lbl: Label) -> void:\n"
        "\tUiTypography.apply(lbl, &\"body\")\n"
        "\tlbl.size = Vector2(100.0, CARD_H)\n"
    )
    expect("fixed height + scaled text missed", scan_gd("scripts/ui/b.gd", fixed_text)[RULE_HEIGHT] == 1)

    raw_rect = (
        "const CARD_H := 84.0\n"
        "static func layout(vp: Vector2, touch: bool) -> Rect2:\n"
        "\tvar card_h: float = CARD_H\n"
        "\treturn Rect2(0.0, 0.0, vp.x, card_h)\n"
    )
    expect("raw Rect2 height missed", scan_gd("scripts/ui/c.gd", raw_rect)[RULE_RECT] == 1)

    tap_only = (
        "const CHIP_H := 26.0\n"
        "static func layout() -> Rect2:\n"
        "\tvar chip_h: float = UiChrome.tap_h(CHIP_H, true)\n"
        "\treturn Rect2(0.0, 0.0, 10.0, chip_h)\n"
    )
    expect("tap-floor-only height missed", scan_gd("scripts/ui/d.gd", tap_only)[RULE_RECT] == 1)

    delegated = (
        "const CARD_H := 84.0\n"
        "static func layout(w: float, touch: bool) -> Rect2:\n"
        "\tvar card_h: float = HeadlineCard.card_height(false, touch)\n"
        "\treturn Rect2(0.0, 0.0, w, card_h)\n"
    )
    expect("delegated helper flagged", scan_gd("scripts/ui/e.gd", delegated)[RULE_RECT] == 0)

    min_size = (
        "const ROW_H := 44.0\n"
        "func build(row: Control) -> void:\n"
        "\trow.custom_minimum_size = Vector2(0.0, ROW_H)\n"
        "\tUiTypography.apply(row, &\"body\")\n"
    )
    expect("custom_minimum_size raw height missed",
           scan_gd("scripts/ui/f.gd", min_size)[RULE_RECT] == 1)

    size_y = (
        "const ROW_H := 44.0\n"
        "func build(row: Control) -> void:\n"
        "\trow.size.y = ROW_H\n"
        "\tUiTypography.apply(row, &\"body\")\n"
    )
    expect("size.y raw height missed", scan_gd("scripts/ui/g.gd", size_y)[RULE_RECT] == 1)

    decorative = (
        "const ACCENT_H := 3.0\n"
        "const DIVIDER_H := 1.0\n"
        "const TRACK_H := 6.0\n"
        "func build(c: Control) -> void:\n"
        "\tUiTypography.apply(c, &\"body\")\n"
        "\tc.custom_minimum_size = Vector2(0.0, ACCENT_H)\n"
        "\tvar r := Rect2(0.0, 0.0, 10.0, DIVIDER_H)\n"
        "\tvar t := Vector2(0.0, TRACK_H)\n"
    )
    dec = scan_gd("scripts/ui/h.gd", decorative)
    expect("non-text decoration flagged", dec[RULE_HEIGHT] == 0 and dec[RULE_RECT] == 0)

    mixed = (
        "const STRIP_H := 40.0\n"
        "static func layout(vp: Vector2) -> Rect2:\n"
        "\treturn Rect2(0.0, 0.0, vp.x, STRIP_H)\n"
    )
    expect("rect-only file missed", scan_gd("scripts/ui/i.gd", mixed)[RULE_RECT] == 1)

    vec_size = (
        "const ROW_H := 44.0\n"
        "func build(row: Control) -> void:\n"
        "\trow.size = Vector2(120.0, ROW_H)\n"
    )
    expect("Vector2 size feed missed", scan_gd("scripts/ui/j.gd", vec_size)[RULE_RECT] == 1)
    vec_pos = (
        "const ROW_H := 44.0\n"
        "func build(row: Control, y0: float) -> void:\n"
        "\trow.position = Vector2(0.0, y0 + ROW_H)\n"
    )
    expect("Vector2 position feed flagged", scan_gd("scripts/ui/k.gd", vec_pos)[RULE_RECT] == 0)

    zero = {RULE_HEIGHT: 0, RULE_RECT: 0}
    ok_allow = {
        "version": 1,
        "entries": {
            "scripts/ui/b.gd": {RULE_HEIGHT: 1, RULE_RECT: 1, "issue": 3101},
        },
    }
    expect("valid allowlist rejected", not validate_allowlist(ok_allow))
    expect("baseline violation outside allowlist missed",
           bool(check_tree({"scripts/ui/b.gd": {RULE_HEIGHT: 1, RULE_RECT: 1}}, {"version": 1, "entries": {}})))
    expect("allowlisted violation rejected",
           not check_tree({"scripts/ui/b.gd": {RULE_HEIGHT: 1, RULE_RECT: 1}}, ok_allow))
    expect("allowlist growth missed",
           bool(check_tree({"scripts/ui/b.gd": {RULE_HEIGHT: 2, RULE_RECT: 1}}, ok_allow)))
    expect("stale allowlist entry missed",
           bool(check_tree({}, ok_allow)))
    expect("all-zero allowlist entry missed",
           bool(check_tree({"scripts/ui/b.gd": zero},
                           {"version": 1, "entries": {
                               "scripts/ui/b.gd": {RULE_HEIGHT: 0, RULE_RECT: 0, "issue": 3101}}})))
    expect("missing issue missed",
           bool(validate_allowlist({"version": 1, "entries": {
               "scripts/ui/b.gd": {RULE_HEIGHT: 1, RULE_RECT: 0}}})))
    expect("new allowlist entry missed",
           bool(check_diff_local(
               {"scripts/ui/b.gd": {RULE_HEIGHT: 1, RULE_RECT: 0}},
               {},
               {"version": 1, "entries": {
                   "scripts/ui/b.gd": {RULE_HEIGHT: 1, RULE_RECT: 0, "issue": 3101}}},
               {"version": 1, "entries": {}})))
    expect("allowlist growth on diff missed",
           bool(check_diff_local(
               {"scripts/ui/b.gd": {RULE_HEIGHT: 1, RULE_RECT: 0}},
               {"scripts/ui/b.gd": {RULE_HEIGHT: 1, RULE_RECT: 0}},
               {"version": 1, "entries": {
                   "scripts/ui/b.gd": {RULE_HEIGHT: 1, RULE_RECT: 0, "issue": 3101}}},
               {"version": 1, "entries": {
                   "scripts/ui/b.gd": {RULE_HEIGHT: 0, RULE_RECT: 0, "issue": 3101}}})))
    expect("base violation growth missed",
           bool(check_diff_local(
               {"scripts/ui/b.gd": {RULE_HEIGHT: 2, RULE_RECT: 0}},
               {"scripts/ui/b.gd": {RULE_HEIGHT: 1, RULE_RECT: 0}},
               {"version": 1, "entries": {
                   "scripts/ui/b.gd": {RULE_HEIGHT: 2, RULE_RECT: 0, "issue": 3101}}},
               None)))
    same_allow = {"version": 1, "entries": {
        "scripts/ui/b.gd": {RULE_HEIGHT: 1, RULE_RECT: 0, "issue": 3101}}}
    expect("unchanged allowlisted violation rejected",
           not check_diff_local(
               {"scripts/ui/b.gd": {RULE_HEIGHT: 1, RULE_RECT: 0}},
               {"scripts/ui/b.gd": {RULE_HEIGHT: 1, RULE_RECT: 0}},
               same_allow, same_allow))
    if problems:
        for line in problems:
            print(line, file=sys.stderr)
        return 1
    print("self-test: layout scaling rules, shrink-only allowlist, and exemptions proven")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", default="", help="Git ref for diff-local PR comparison.")
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--generate-allowlist", action="store_true")
    parser.add_argument("--issue", type=int, default=0,
                        help="Tracking issue for --generate-allowlist entries.")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    if args.generate_allowlist:
        if args.issue <= 0:
            print("--generate-allowlist needs --issue N", file=sys.stderr)
            return 1
        return generate_allowlist(args.issue)

    allow_path = ROOT / ALLOWLIST_REL
    if allow_path.is_file():
        try:
            allow = load_allowlist_file(allow_path)
        except json.JSONDecodeError as error:
            allow = {"error": str(error)}
    else:
        allow = {"version": 1, "entries": {}}

    if args.base:
        changed, added = _git_changed_paths(args.base)
        scoped = sorted(p for p in changed if in_scope_path(p) and (ROOT / p).is_file())
        head_files = {rel: (ROOT / rel).read_text(encoding="utf-8") for rel in scoped}
        head_counts = scan_files(head_files)
        base_files: dict[str, str] = {}
        for rel in scoped:
            if rel in added:
                continue
            prev = _git_show_file(args.base, rel)
            if prev is not None:
                base_files[rel] = prev
        base_counts = scan_files(base_files)
        fails = check_diff_local(head_counts, base_counts, allow, base_allowlist(args.base))
        if fails:
            print("layout scaling lint failures (diff-local):", file=sys.stderr)
            for line in fails:
                print(f"  {line}", file=sys.stderr)
            print("Derive fixed-height containers through ChromeRhythm or a content height helper; "
                  "see the wiki UX — Visual rubrics page.", file=sys.stderr)
            return 1
        print(f"layout-scaling: OK (diff-local, {len(scoped)} changed UI file(s))")
        return 0

    counts = scan_files(read_tree())
    fails = check_tree(counts, allow)
    if fails:
        print("layout scaling lint failures:", file=sys.stderr)
        for line in fails:
            print(f"  {line}", file=sys.stderr)
        print("Derive fixed-height containers through ChromeRhythm or a content height helper; "
              "see the wiki UX — Visual rubrics page.", file=sys.stderr)
        return 1
    total = sum(sum(int(c.get(k, 0)) for k in RULE_KEYS) for c in counts.values())
    print(f"layout-scaling: OK ({len(counts)} allowlisted file(s), {total} outstanding violation(s))")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
