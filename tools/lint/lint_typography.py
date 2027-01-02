#!/usr/bin/env python3
"""Fail-closed typography gate (REQ-P1-07, RUB-P1-07).

Enforces one closed set of 11 named typography roles served through
`UiTypography`. UI scripts and scenes may not declare raw numeric font sizes,
bypass the canonical API, or name a role outside the closed set. A temporary
shrink-only allowlist records the pre-migration violations; every migrated file
must drop to zero before its entry is deleted.

Usage:
    python tools/lint/lint_typography.py
    python tools/lint/lint_typography.py --base origin/main
    python tools/lint/lint_typography.py --self-test
    python tools/lint/lint_typography.py --generate-allowlist
"""

from __future__ import annotations

import argparse
import io
import json
import re
import subprocess
import sys
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

ROLES = ("hero", "display", "headline", "title", "section", "subhead", "lead",
         "body", "meta", "label", "caption")
ROLE_SIZES = {
    "hero": 38, "display": 34, "headline": 30, "title": 22, "section": 20,
    "subhead": 17, "lead": 15, "body": 13, "meta": 12, "label": 11,
    "caption": 10,
}
BOLD_ROLES = {"hero", "display", "headline", "title", "section", "subhead",
              "lead", "label"}
BOLD_FONT = "BarlowCondensed-SemiBold"
MED_FONT = "BarlowCondensed-Medium"

THEME_REL = "ui/themes/footballsim.tres"
ALLOWLIST_REL = "data/typography_allowlist.json"
SCREENS_YAML = "tools/ux_vlm/screens.yaml"
GD_SCOPE_PREFIXES = ("scripts/ui/", "scripts/debug/", "ui/")
SCENE_SCOPE_PREFIXES = ("scenes/", "ui/")
CANONICAL = "scripts/ui/ui_typography.gd"
RULE_KEYS = ("raw_size", "bypass", "unknown_role", "scene_size")

ART_EXEMPTIONS = {
    "scripts/ui/hud_roster_band.gd": {"world_labels"},
    "scripts/ui/pre_match_pitch.gd": {"draw", "_slots"},
    "scripts/ui/logo_renderer.gd": {"_compile_layers", "_spawn_node"},
    "scripts/ui/custom_club_crest.gd": {"_rebuild"},
}

PAINTER_EXEMPTIONS: dict[str, set[str] | None] = {
    CANONICAL: None,
    "scripts/ui/hud_chrome.gd": {"text_px"},
    "scripts/ui/hud_primitives.gd": {"text_px"},
    "scripts/ui/hud_paint.gd": {"text_px"},
    "scripts/ui/ui_chrome.gd": {"text_px"},
    "scripts/ui/wiki_text.gd": {"style"},
}

RAW_PAINTER_ARGS = {"text_px": 3}
RAW_PAINTER_EXEMPT_FILES = {CANONICAL, "scripts/ui/chrome_rhythm.gd"}

HELPER_ARGS: dict[str, set[int]] = {}


def _helper(key: str, *indices: int) -> None:
    HELPER_ARGS[key] = set(indices)


for _k, _i in {
    "UiChrome.text": 3, "UiChrome.text_c": 4, "UiChrome.text_r": 4,
    "UiChrome.text_width": 2, "UiChrome.button": 6, "UiChrome.wordmark": 2,
    "UiChrome.wordmark_width": 0, "UiChrome.wordmark_c": 3,
    "HudPrimitives.text": 3, "HudPrimitives.text_c": 4, "HudPrimitives.text_r": 4,
    "HudPrimitives.wordmark": 2, "HudPrimitives.wordmark_span": 0,
    "HudPrimitives.wordmark_c": 3,
    "HudChrome.text": 3, "HudChrome.text_c": 4, "HudChrome.text_r": 4,
    "HudChrome.wordmark": 2,
    "HudPaint.text": 3, "HudPaint.text_c": 4, "HudPaint.text_r": 4,
    "HudPaint.wordmark": 2,
    "WikiText.new_label": 0, "WikiText.label": 2, "WikiText.wrapped": 2,
    "WikiText.style": 1, "WikiText.width": 2, "WikiText.fit": 2,
    "WikiText.ascent": 1,
    "WikiChrome.fit": 2,
    "LeafText.label": 1, "LeafText.place": 2, "LeafText.place_right": 2,
    "UiTypography.size": 0, "UiTypography.hud_size": 0, "UiTypography.pair": 0,
    "UiTypography.hud_pair": 0, "UiTypography.font": 0,
    "UiTypography.base_size": 0, "UiTypography.apply": 1,
    "UiTypography.has_role": 0,
    "DebugChromeKit.label": 1,
}.items():
    _helper(_k, _i)
for _k, _idx in {
    "ChromeRhythm.ascent": (1,), "ChromeRhythm.descent": (1,),
    "ChromeRhythm.box_h": (1,), "ChromeRhythm.top": (1,),
    "ChromeRhythm.bottom": (1,), "ChromeRhythm.clear": (1, 2),
    "ChromeRhythm.stack_y": (2, 3), "ChromeRhythm.pitch": (2,),
    "ChromeRhythm.row_baseline": (2,), "ChromeRhythm.stack_baselines": (3, 4),
    "ChromeRhythm.stack_pitch": (3, 4), "ChromeRhythm.width": (2,),
    "ChromeRhythm.holds": (2,), "ChromeRhythm.inscribed": (2,),
    "ChromeRhythm.plate_w": (2,), "ChromeRhythm.fit": (2,),
    "ChromeRhythm.chip": (2,),
    "UiTypography.pair": (0, 1), "UiTypography.hud_pair": (0, 1),
    "UiTypography.apply_pair": (2, 3),
}.items():
    _helper(_k, *_idx)

CALL_RE = re.compile(r"\b([A-Za-z_]\w*)\.([A-Za-z_]\w*)\s*\(")
FUNC_HEAD_RE = re.compile(r"^([ \t]*)(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(")
NUM_RE = re.compile(r"^[+-]?\d+(?:\.\d+)?$")
CONST_NUM_RE = re.compile(
    r"(?m)^\s*(?:const|var)\s+([A-Za-z_]\w*)\s*(?::\s*[A-Za-z_]\w*)?\s*(?::=|=)\s*"
    r"[+-]?\d+(?:\.\d+)?\s*$"
)
BYPASS_RES = (
    re.compile(r"\bChromeDensity\.(?:read_size|read_pair|min_units|min_units_for|MIN_READ)\b"),
    re.compile(r"\bUiTheme\.font_size\b"),
    re.compile(r"\bWikiChrome\.text_size\b"),
    re.compile(r"\btheme_type_variation\s*=\s*[&\"']*(Title|Band|Body|Dim|Caption|Gold)\b"),
    re.compile(r"load\(\s*[\"']res://fonts/"),
)


def type_name(role: str) -> str:
    return "Type" + role[0].upper() + role[1:]


TYPE_TO_ROLE = {type_name(role): role for role in ROLES}


def _string_literal(text: str) -> str | None:
    m = re.fullmatch(r"&?([\"'])(.*)\1", text.strip())
    return m.group(2) if m else None


def _line_of(text: str, offset: int) -> int:
    return text.count("\n", 0, offset) + 1


def _function_ranges(text: str) -> list[tuple[str, int, int]]:
    lines = text.splitlines()
    heads: list[tuple[str, int, int]] = []
    for idx, line in enumerate(lines, start=1):
        m = FUNC_HEAD_RE.match(line)
        if m:
            heads.append((m.group(2), idx, len(m.group(1).expandtabs(4))))
    ranges: list[tuple[str, int, int]] = []
    for name, start, indent in heads:
        end = len(lines)
        for j in range(start, len(lines)):
            raw = lines[j]
            if raw.strip() == "":
                continue
            ind = len(raw[: len(raw) - len(raw.lstrip(" \t"))].expandtabs(4))
            if ind <= indent:
                end = j
                break
        ranges.append((name, start, end))
    return ranges


def _scope_index(ranges: list[tuple[str, int, int]], line: int) -> int:
    best = -1
    best_span = 0
    for idx, (_name, start, end) in enumerate(ranges):
        if start <= line <= end:
            span = end - start
            if best == -1 or span < best_span:
                best = idx
                best_span = span
    return best


ASSIGN_RE = re.compile(
    r"(?m)^[ \t]*(?:var\s+|const\s+)?([A-Za-z_]\w*)\s*(?::[^=\n]+)?(?::=|=)\s*([^\n]+)$"
)
TYPED_RECEIVER_RE = re.compile(r"\b([A-Za-z_]\w*)\s*:\s*([A-Z][A-Za-z0-9_]*)\b")
NEW_RECEIVER_RE = re.compile(
    r"\b(?:var|const)\s+([A-Za-z_]\w*)\s*(?::=|=)\s*([A-Z][A-Za-z0-9_]*)\.new\b"
)


def _extract_args(text: str, open_idx: int) -> list[tuple[str, int]]:
    args: list[tuple[str, int]] = []
    depth = 0
    i = open_idx
    n = len(text)
    quote = ""
    arg_start = open_idx + 1
    while i < n:
        ch = text[i]
        if quote:
            if ch == "\\":
                i += 2
                continue
            if ch == quote:
                quote = ""
            i += 1
            continue
        if ch in ("\"", "'"):
            quote = ch
            i += 1
            continue
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            if depth == 1 and ch == ")":
                seg = text[arg_start:i]
                if seg.strip() or args:
                    args.append((seg.strip(), arg_start))
                return args
            depth -= 1
        elif ch == "," and depth == 1:
            args.append((text[arg_start:i].strip(), arg_start))
            arg_start = i + 1
        i += 1
    return args


def _has_numeric(expr: str) -> bool:
    stripped = re.sub(r'"(?:\\.|[^"\\])*"', '""', expr)
    stripped = re.sub(r"'(?:\\.|[^'\\])*'", "''", stripped)
    return bool(re.search(r"(?<![\w.])[+-]?\d+(?:\.\d+)?(?![\w.])", stripped))


def _classify_role_arg(arg: str, numeric_names: set[str]) -> str | None:
    s = arg.strip()
    if not s or s.startswith("UiTypography."):
        return None
    literal = _string_literal(s)
    if literal is not None:
        return None if literal in ROLES else "unknown_role"
    if NUM_RE.match(s):
        return "raw_size"
    if re.fullmatch(r"[A-Za-z_]\w*", s):
        return "raw_size" if s in numeric_names else None
    if "ChromeDensity." in s:
        return "bypass"
    return "raw_size" if _has_numeric(s) else None


def _tokens(expr: str) -> set[str]:
    stripped = re.sub(r'"(?:\\.|[^"\\])*"', '""', expr)
    stripped = re.sub(r"'(?:\\.|[^'\\])*'", "''", stripped)
    return set(re.findall(r"[A-Za-z_]\w*", stripped))


def _safe_rhs(rhs: str, safe: set[str]) -> bool:
    if "UiTypography." in rhs:
        return True
    if _has_numeric(rhs):
        return False
    return bool(_tokens(rhs) & safe)


def _scope_safe_names(text: str,
                      ranges: list[tuple[str, int, int]]) -> dict[int, set[str]]:
    assigns: dict[int, list[tuple[str, str]]] = {}
    for m in ASSIGN_RE.finditer(text):
        line = _line_of(text, m.start())
        scope = _scope_index(ranges, line)
        assigns.setdefault(scope, []).append((m.group(1), m.group(2)))
    out: dict[int, set[str]] = {}
    for scope, rows in assigns.items():
        safe: set[str] = set()
        changed = True
        while changed:
            changed = False
            for name, rhs in rows:
                if name in safe:
                    continue
                if _safe_rhs(rhs, safe):
                    safe.add(name)
                    changed = True
        out[scope] = safe
    return out


def _receiver_types(text: str) -> dict[str, set[str]]:
    known = {key.split(".", 1)[0] for key in HELPER_ARGS}
    found: dict[str, set[str]] = {}

    def add(name: str, cls_name: str) -> None:
        if cls_name in known:
            found.setdefault(name, set()).add(cls_name)

    for m in TYPED_RECEIVER_RE.finditer(text):
        add(m.group(1), m.group(2))
    for m in NEW_RECEIVER_RE.finditer(text):
        add(m.group(1), m.group(2))
    return found


def _raw_size_expr(arg: str, numeric_names: set[str],
                   safe_names: set[str] | frozenset[str] = frozenset()) -> bool:
    s = arg.strip()
    if not s or "UiTypography." in s:
        return False
    if "ChromeDensity." in s:
        return False
    if NUM_RE.match(s):
        return True
    if _string_literal(s) is not None:
        return False
    if re.fullmatch(r"[A-Za-z_]\w*", s):
        return s in numeric_names or s not in safe_names
    if not _has_numeric(s) and _tokens(s) & safe_names:
        return False
    return True


def scan_gd(rel: str, text: str) -> dict[str, int]:
    counts = {key: 0 for key in RULE_KEYS}
    painter_all = rel in PAINTER_EXEMPTIONS and PAINTER_EXEMPTIONS[rel] is None
    painter_funcs = set(PAINTER_EXEMPTIONS.get(rel) or set())
    exempt_funcs = set(ART_EXEMPTIONS.get(rel, set())) | painter_funcs
    ranges = _function_ranges(text)

    def exempted(line: int) -> bool:
        if painter_all:
            return True
        if not exempt_funcs:
            return False
        for name, start, end in ranges:
            if name in exempt_funcs and start <= line <= end:
                return True
        return False

    numeric_names = {m.group(1) for m in CONST_NUM_RE.finditer(text)}
    safe_by_scope = _scope_safe_names(text, ranges)
    receivers = _receiver_types(text)

    def safe_for(line: int) -> set[str]:
        scope = _scope_index(ranges, line)
        return set(safe_by_scope.get(scope, set())) | set(safe_by_scope.get(-1, set()))

    for m in CALL_RE.finditer(text):
        method = m.group(2)
        if method in RAW_PAINTER_ARGS:
            size_idx = RAW_PAINTER_ARGS[method]
            args = _extract_args(text, m.end() - 1)
            if size_idx < len(args):
                _arg, off = args[size_idx]
                if rel not in RAW_PAINTER_EXEMPT_FILES and not exempted(_line_of(text, off)):
                    counts["raw_size"] += 1
            continue
        key = f"{m.group(1)}.{m.group(2)}"
        found = HELPER_ARGS.get(key)
        if found is None:
            candidates = [
                f"{cls_name}.{m.group(2)}"
                for cls_name in receivers.get(m.group(1), set())
                if f"{cls_name}.{m.group(2)}" in HELPER_ARGS
            ]
            if len(candidates) != 1:
                continue
            found = HELPER_ARGS[candidates[0]]
        indices = tuple(sorted(found))
        args = _extract_args(text, m.end() - 1)
        for idx in indices:
            if idx >= len(args):
                continue
            arg, off = args[idx]
            if exempted(_line_of(text, off)):
                continue
            verdict = _classify_role_arg(arg, numeric_names)
            if verdict:
                counts[verdict] += 1

    for call_re, size_idx in (
        (re.compile(r"\badd_theme_font_size_override\s*\("), 1),
        (re.compile(r"\bdraw_string(?:_outline)?\s*\("), 5),
    ):
        for m in call_re.finditer(text):
            args = _extract_args(text, m.end() - 1)
            if size_idx >= len(args):
                continue
            arg, off = args[size_idx]
            line = _line_of(text, off)
            if exempted(line):
                continue
            if _raw_size_expr(arg, numeric_names, safe_for(line)):
                counts["raw_size"] += 1

    for m in re.finditer(r"(?m)\.font_size\s*=\s*([^\n]+)", text):
        arg = m.group(1)
        line = _line_of(text, m.start())
        if exempted(line):
            continue
        if _raw_size_expr(arg, numeric_names, safe_for(line)):
            counts["raw_size"] += 1

    for line_no, line in enumerate(text.splitlines(), start=1):
        if exempted(line_no):
            continue
        for pattern in BYPASS_RES:
            if rel == CANONICAL and pattern in BYPASS_RES[:2]:
                continue
            counts["bypass"] += len(pattern.findall(line))
    return counts


def scan_scene(text: str) -> int:
    return len(re.findall(r"(?<![\w])font_size\b", text))


def check_theme(text: str) -> list[str]:
    fails: list[str] = []
    ext: dict[str, str] = {}
    for m in re.finditer(r"\[ext_resource\b([^\]]*)\]", text):
        body = m.group(1)
        path = re.search(r'path="([^"]+)"', body)
        ident = re.search(r'id="([^"]+)"', body)
        if path and ident:
            ext[ident.group(1)] = path.group(1)
    seen_base: set[str] = set()
    seen_font: set[str] = set()
    seen_size: set[str] = set()
    for m in re.finditer(r'(?m)^(\w+)/base_type\s*=\s*&"Label"\s*$', text):
        seen_base.add(m.group(1))
    for m in re.finditer(r'(?m)^(\w+)/fonts/font\s*=\s*ExtResource\("([^"]+)"\)', text):
        name, rid = m.group(1), m.group(2)
        if not name.startswith("Type"):
            continue
        seen_font.add(name)
        if name not in TYPE_TO_ROLE:
            fails.append(f"theme: non-role typography type {name}")
            continue
        role = TYPE_TO_ROLE[name]
        want_frag = BOLD_FONT if role in BOLD_ROLES else MED_FONT
        path = ext.get(rid, "")
        if want_frag not in path:
            fails.append(f"theme: {name} uses font {path!r}, expected {want_frag}")
    for m in re.finditer(r"(?m)^(\w+)/font_sizes/font_size\s*=\s*(\d+)\s*$", text):
        name, size = m.group(1), int(m.group(2))
        if not name.startswith("Type"):
            continue
        seen_size.add(name)
        if name not in TYPE_TO_ROLE:
            fails.append(f"theme: non-role typography type {name}")
            continue
        role = TYPE_TO_ROLE[name]
        if size != ROLE_SIZES[role]:
            fails.append(f"theme: {name} size {size}, expected {ROLE_SIZES[role]}")
    for role in ROLES:
        name = type_name(role)
        if name not in seen_size:
            fails.append(f"theme: missing {name}/font_sizes/font_size")
        if name not in seen_font:
            fails.append(f"theme: missing {name}/fonts/font")
        if name not in seen_base:
            fails.append(f"theme: missing {name}/base_type = Label")
    return fails


def validate_allowlist(data: object) -> list[str]:
    if not isinstance(data, dict):
        return ["allowlist is not a JSON object"]
    fails: list[str] = []
    for key in data:
        if key not in {"version", "entries", "runtime_screens"}:
            fails.append(f"unknown top-level key {key!r}")
    if data.get("version") != 1:
        fails.append("version is not 1")
    entries = data.get("entries")
    if not isinstance(entries, dict):
        fails.append("entries must be an object")
        entries = {}
    runtime = data.get("runtime_screens", [])
    if not isinstance(runtime, list):
        fails.append("runtime_screens must be a list")
    for path, counts in entries.items():
        if not isinstance(counts, dict):
            fails.append(f"{path}: counts must be an object")
            continue
        for key in counts:
            if key not in RULE_KEYS:
                fails.append(f"{path}: unknown key {key!r}")
        for key in RULE_KEYS:
            if key not in counts:
                fails.append(f"{path}: missing key {key!r}")
            elif not isinstance(counts[key], int) or isinstance(counts[key], bool) \
                    or counts[key] < 0:
                fails.append(f"{path}: {key} must be a non-negative int")
    return fails


def check_tree(tree_counts: dict[str, dict[str, int]], allowlist: object,
               valid_paths: set[str], base_allowlist: object | None = None) -> list[str]:
    fails = validate_allowlist(allowlist)
    if base_allowlist is not None:
        fails.extend(f"base allowlist: {f}" for f in validate_allowlist(base_allowlist))
    if not isinstance(allowlist, dict):
        return fails
    entries = allowlist.get("entries") if isinstance(allowlist.get("entries"), dict) else {}
    for path, counts in entries.items():
        if path not in valid_paths:
            fails.append(f"{path}: allowlist names a missing or out-of-scope file")
            continue
        if isinstance(counts, dict) and all(counts.get(k, 0) == 0 for k in RULE_KEYS):
            fails.append(f"{path}: stale all-zero allowlist entry — delete it")
    for path, counts in tree_counts.items():
        if not any(counts.get(k, 0) > 0 for k in RULE_KEYS):
            continue
        if path not in entries:
            summary = ", ".join(f"{k}={counts.get(k, 0)}" for k in RULE_KEYS if counts.get(k, 0))
            fails.append(f"{path}: typography violation outside the allowlist ({summary})")
            continue
        allowed_counts = entries[path] if isinstance(entries[path], dict) else {}
        for key in RULE_KEYS:
            if counts.get(key, 0) > allowed_counts.get(key, 0):
                fails.append(
                    f"{path}: {key} count {counts.get(key, 0)} exceeds allowlist "
                    f"{allowed_counts.get(key, 0)}"
                )
    if isinstance(base_allowlist, dict):
        base_entries = base_allowlist.get("entries")
        base_entries = base_entries if isinstance(base_entries, dict) else {}
        for path, counts in entries.items():
            if path not in base_entries:
                fails.append(f"{path}: allowlist entry is new relative to the base ref")
                continue
            base_counts = base_entries[path] if isinstance(base_entries[path], dict) else {}
            for key in RULE_KEYS:
                here = counts.get(key, 0) if isinstance(counts, dict) else 0
                if here > base_counts.get(key, 0):
                    fails.append(
                        f"{path}: allowlist {key} grew from {base_counts.get(key, 0)} "
                        f"to {here} relative to the base ref"
                    )
        base_runtime = base_allowlist.get("runtime_screens")
        here_runtime = allowlist.get("runtime_screens")
        if isinstance(base_runtime, list) and isinstance(here_runtime, list):
            grew = sorted(set(here_runtime) - set(base_runtime))
            if grew:
                fails.append(f"runtime_screens grew relative to the base ref: {', '.join(map(str, grew))}")
    return fails


def iter_scope_files() -> list[str]:
    paths: list[str] = []
    for prefix in GD_SCOPE_PREFIXES:
        root = ROOT / prefix
        if root.is_dir():
            paths.extend(p.relative_to(ROOT).as_posix() for p in sorted(root.rglob("*.gd")))
    for prefix in SCENE_SCOPE_PREFIXES:
        root = ROOT / prefix
        if root.is_dir():
            for p in sorted(root.rglob("*")):
                if p.suffix in (".tscn", ".tres"):
                    rel = p.relative_to(ROOT).as_posix()
                    if rel != THEME_REL:
                        paths.append(rel)
    paths.append(THEME_REL)
    return sorted(set(paths))


def in_scope_path(rel: str) -> bool:
    if rel == THEME_REL:
        return True
    if rel.endswith(".gd") and any(rel.startswith(p) for p in GD_SCOPE_PREFIXES):
        return True
    if rel.endswith((".tscn", ".tres")) \
            and any(rel.startswith(p) for p in SCENE_SCOPE_PREFIXES):
        return True
    return False


def base_tree_counts(base_ref: str) -> dict[str, dict[str, int]] | None:
    roots = sorted(set(GD_SCOPE_PREFIXES + SCENE_SCOPE_PREFIXES + (THEME_REL,)))
    try:
        archive = subprocess.check_output(
            ["git", "archive", base_ref, "--", *roots],
            cwd=ROOT, stderr=subprocess.DEVNULL, timeout=60,
        )
        files: dict[str, str] = {}
        with tarfile.open(fileobj=io.BytesIO(archive), mode="r:") as tar:
            for member in tar.getmembers():
                if not member.isfile() or not in_scope_path(member.name):
                    continue
                handle = tar.extractfile(member)
                if handle is not None:
                    files[member.name] = handle.read().decode("utf-8", errors="replace")
    except (OSError, subprocess.SubprocessError, tarfile.TarError):
        return None
    if not files:
        return None
    counts, _theme_fails = scan_files(files)
    return counts


def effective_base_allowlist(base_ref: str) -> object:
    base = base_allowlist(base_ref)
    if not isinstance(base, dict) or "entries" not in base:
        return base
    scanned = base_tree_counts(base_ref)
    if scanned is None:
        return base
    effective = dict(base)
    effective["entries"] = {path: dict(counts) for path, counts in scanned.items()}
    return effective


def scan_files(files: dict[str, str]) -> tuple[dict[str, dict[str, int]], list[str]]:
    counts: dict[str, dict[str, int]] = {}
    theme_fails: list[str] = []
    for rel, text in files.items():
        if rel == THEME_REL:
            theme_fails.extend(check_theme(text))
            continue
        if rel.endswith(".gd"):
            c = scan_gd(rel, text)
        elif rel.endswith((".tscn", ".tres")):
            c = {"raw_size": 0, "bypass": 0, "unknown_role": 0,
                 "scene_size": scan_scene(text)}
        else:
            continue
        if any(c[k] > 0 for k in RULE_KEYS):
            counts[rel] = c
    return counts, theme_fails


def load_screen_ids() -> list[str]:
    path = ROOT / SCREENS_YAML
    ids: list[str] = []
    if not path.is_file():
        return ids
    for line in path.read_text(encoding="utf-8").splitlines():
        m = re.match(r"^-\s+id:\s*(\S+)\s*$", line)
        if m and m.group(1) not in ids:
            ids.append(m.group(1))
    return sorted(ids)


def read_tree() -> dict[str, str]:
    files: dict[str, str] = {}
    for rel in iter_scope_files():
        path = ROOT / rel
        if path.is_file():
            files[rel] = path.read_text(encoding="utf-8")
    return files


def load_allowlist_file(path: Path) -> object:
    text = path.read_text(encoding="utf-8")
    return json.loads(text)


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


def format_allowlist(entries: dict[str, dict[str, int]], runtime_screens: list[str]) -> str:
    lines = ["{", '  "version": 1,', '  "entries": {']
    keys = sorted(entries)
    for idx, rel in enumerate(keys):
        c = entries[rel]
        tail = "," if idx < len(keys) - 1 else ""
        lines.append(
            f'    "{rel}": {{"raw_size": {c["raw_size"]}, "bypass": {c["bypass"]}, '
            f'"unknown_role": {c["unknown_role"]}, "scene_size": {c["scene_size"]}}}{tail}'
        )
    lines.append("  },")
    runtime = json.dumps(runtime_screens)
    lines.append(f'  "runtime_screens": {runtime}')
    lines.append("}")
    return "\n".join(lines) + "\n"


def generate_allowlist() -> int:
    target = ROOT / ALLOWLIST_REL
    if target.exists():
        print(f"{ALLOWLIST_REL} already exists; refusing to overwrite", file=sys.stderr)
        return 1
    files = read_tree()
    counts, _theme_fails = scan_files(files)
    entries = {path: dict(c) for path, c in counts.items()}
    text = format_allowlist(entries, load_screen_ids())
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding="utf-8")
    print(f"wrote {ALLOWLIST_REL} ({len(entries)} entries)")
    return 0


def self_test() -> int:
    problems: list[str] = []

    def expect(name: str, condition: bool) -> None:
        if not condition:
            problems.append(f"self-test: {name}")

    good_calls = (
        'UiChrome.text(self, Vector2.ZERO, "x", &"body", UiChrome.C_TEXT)\n'
        'UiTypography.size(&"lead")\n'
        'ChromeRhythm.row_baseline(10.0, UiTheme.bold(), &"body")\n'
    )
    expect("canonical calls flagged", not any(scan_gd("scripts/ui/sample.gd", good_calls).values()))

    raw_samples = {
        "override": 'label.add_theme_font_size_override("font_size", 13)\n',
        "helper": 'UiChrome.text(self, V, "x", 13)\n',
        "const": 'const S := 12\nUiChrome.text(self, V, "y", S)\n',
        "draw": 'draw_string(font, V, "x", 0, -1, 10, color)\n',
        "excess": 'ChromeRhythm.row_baseline(10.0, font, CHIP_SIZE - 3)\n',
        "hud_paint": 'func bar(p: HudPaint) -> void:\n\tp.text(c, V, "x", 30, color)\n',
        "hud_paint_alloc": 'var p := HudPaint.new()\np.text_c(c, 0.0, 0.0, "x", 12, color)\n',
        "hud_chrome_px": 'HudChrome.text_px(c, V, "x", 8)\n',
        "hud_chrome_px_var": 'func bar(px: int) -> void:\n\tHudChrome.text_px(c, V, "x", px)\n',
        "hud_paint_px": 'HudPaint.text_px(c, V, "x", 8)\n',
        "hud_paint_px_var": 'func bar(px: int) -> void:\n\tp.text_px(c, V, "x", px)\n',
        "var_override": 'func bar(px: int) -> void:\n\tlabel.add_theme_font_size_override("font_size", px)\n',
        "var_draw": 'func bar(size: int) -> void:\n\tc.draw_string(font, V, "x", 0, -1, size, color)\n',
    }
    for name, src in raw_samples.items():
        expect(f"raw_size {name} not caught", scan_gd("scripts/ui/sample.gd", src)["raw_size"] > 0)

    derived = (
        'func bar() -> void:\n'
        '\tvar px := UiTypography.size(&"body")\n'
        '\tlabel.add_theme_font_size_override("font_size", px)\n'
    )
    expect("derived variable flagged", scan_gd("scripts/ui/sample.gd", derived)["raw_size"] == 0)

    painter_body = 'func text_px(font: Font, px: int) -> void:\n\tc.draw_string(font, V, "x", 0, -1, px, color)\n'
    expect("canonical painter exemption missed",
           scan_gd("scripts/ui/hud_chrome.gd", painter_body)["raw_size"] == 0)
    expect("canonical painter exemption leaked",
           scan_gd("scripts/ui/sample.gd", painter_body)["raw_size"] == 1)
    raw_painter_call = (
        'func text_px(c: CanvasItem, pos: Vector2, s: String, px: int) -> void:\n'
        '\tHudPrimitives.text_px(c, pos, s, px, c, null)\n'
    )
    expect("painter body raw call exempt",
           scan_gd("scripts/ui/hud_paint.gd", raw_painter_call)["raw_size"] == 0)
    expect("non-painter raw call flagged",
           scan_gd("scripts/ui/sample.gd", raw_painter_call)["raw_size"] == 1)
    rhythm_call = 'func f(px: int) -> void:\n\tHudChrome.text_px(c, V, "x", px)\n'
    expect("chrome_rhythm raw painter exempt",
           scan_gd("scripts/ui/chrome_rhythm.gd", rhythm_call)["raw_size"] == 0)

    bypass_samples = {
        "density": "ChromeDensity.read_size(10)\n",
        "font_size": 'UiTheme.font_size(&"Body")\n',
        "wiki": "WikiChrome.text_size(10)\n",
        "variation": 'l.theme_type_variation = &"Caption"\n',
        "font_load": 'load("res://fonts/x.ttf")\n',
    }
    for name, src in bypass_samples.items():
        expect(f"bypass {name} not caught", scan_gd("scripts/ui/sample.gd", src)["bypass"] > 0)

    unknown_samples = {
        "api": 'UiTypography.size(&"bogus")\n',
        "helper": 'UiChrome.text(self, V, "x", &"nope")\n',
    }
    for name, src in unknown_samples.items():
        expect(f"unknown_role {name} not caught",
               scan_gd("scripts/ui/sample.gd", src)["unknown_role"] > 0)

    art = (
        "func world_labels() -> void:\n\tUiChrome.text(self, V, \"n\", 10)\n\n"
        "func other() -> void:\n\tUiChrome.text(self, V, \"n\", 10)\n"
    )
    art_counts = scan_gd("scripts/ui/hud_roster_band.gd", art)
    expect("art exemption did not skip inside function", art_counts["raw_size"] == 1)
    expect("art exemption does not cover other files",
           scan_gd("scripts/ui/other.gd", art)["raw_size"] == 2)
    pitch = "func draw() -> void:\n\tUiChrome.text(self, V, \"n\", 10)\n"
    expect("pre_match_pitch draw exempt",
           scan_gd("scripts/ui/pre_match_pitch.gd", pitch)["raw_size"] == 0)

    expect("scene_size missed", scan_scene('theme_override_font_sizes/font_size = 12\n') == 1)
    expect("scene_size false positive", scan_scene("other = 1\n") == 0)

    good_theme = ["[ext_resource type=\"FontFile\" path=\"res://fonts/BarlowCondensed-SemiBold.ttf\" id=\"2_bold\"]",
                  "[ext_resource type=\"FontFile\" path=\"res://fonts/BarlowCondensed-Medium.ttf\" id=\"3_med\"]"]
    for role in ROLES:
        name = type_name(role)
        font_id = "2_bold" if role in BOLD_ROLES else "3_med"
        good_theme.append(f'{name}/base_type = &"Label"')
        good_theme.append(f'{name}/fonts/font = ExtResource("{font_id}")')
        good_theme.append(f"{name}/font_sizes/font_size = {ROLE_SIZES[role]}")
    good_text = "\n".join(good_theme) + "\n"
    expect("good theme flagged", not check_theme(good_text))
    expect("missing TypeHero not caught", bool(check_theme(good_text.replace("TypeHero/font_sizes/font_size = 38", ""))))
    expect("wrong size not caught", bool(check_theme(good_text.replace("TypeHero/font_sizes/font_size = 38", "TypeHero/font_sizes/font_size = 39"))))
    expect("non-role Type not caught", bool(check_theme(good_text + "TypeFoo/font_sizes/font_size = 12\n")))
    expect("wrong font family not caught", bool(check_theme(good_text.replace('TypeHero/fonts/font = ExtResource("2_bold")', 'TypeHero/fonts/font = ExtResource("3_med")'))))

    c1 = {"raw_size": 1, "bypass": 0, "unknown_role": 0, "scene_size": 0}
    tree = {"scripts/ui/a.gd": dict(c1)}
    valid = {"scripts/ui/a.gd", "scripts/ui/b.gd", "scripts/ui/c.gd"}
    allow = {"version": 1, "entries": {"scripts/ui/a.gd": dict(c1)}, "runtime_screens": ["x"]}
    expect("valid allowlist rejected", not check_tree(tree, allow, valid))
    expect("new violation not caught", bool(check_tree({"scripts/ui/b.gd": dict(c1)}, allow, valid)))
    over = {"version": 1, "entries": {"scripts/ui/a.gd": {"raw_size": 0, "bypass": 0, "unknown_role": 0, "scene_size": 0}}, "runtime_screens": ["x"]}
    expect("exceeded count not caught", bool(check_tree(tree, over, valid)))
    stale = {"version": 1, "entries": {"scripts/ui/a.gd": dict(c1), "scripts/ui/c.gd": {"raw_size": 0, "bypass": 0, "unknown_role": 0, "scene_size": 0}}, "runtime_screens": ["x"]}
    expect("stale all-zero entry not caught", bool(check_tree(tree, stale, valid)))
    missing = {"version": 1, "entries": {"scripts/ui/zz.gd": dict(c1)}, "runtime_screens": ["x"]}
    expect("missing file entry not caught", bool(check_tree(tree, missing, valid)))
    bad_key = {"version": 1, "entries": {"scripts/ui/a.gd": {"raw_size": 1, "bypass": 0, "unknown_role": 0, "scene_size": 0, "oops": 1}}}
    expect("unknown key not caught", bool(validate_allowlist(bad_key)))
    expect("bad version not caught", bool(validate_allowlist({"version": 2, "entries": {}, "runtime_screens": []})))
    base = {"version": 1, "entries": {"scripts/ui/a.gd": dict(c1)}, "runtime_screens": ["x", "y"]}
    raised_tree = {"scripts/ui/a.gd": {"raw_size": 2, "bypass": 0, "unknown_role": 0, "scene_size": 0}}
    raised_allow = {"version": 1, "entries": {"scripts/ui/a.gd": {"raw_size": 2, "bypass": 0, "unknown_role": 0, "scene_size": 0}}, "runtime_screens": ["x"]}
    expect("base-ref raise not caught", bool(check_tree(raised_tree, raised_allow, valid, base)))
    new_allow = {"version": 1, "entries": {"scripts/ui/a.gd": dict(c1), "scripts/ui/b.gd": dict(c1)}, "runtime_screens": ["x"]}
    expect("base-ref new entry not caught", bool(check_tree(tree, new_allow, valid, base)))
    grow_runtime = {"version": 1, "entries": {"scripts/ui/a.gd": dict(c1)}, "runtime_screens": ["x", "z"]}
    expect("base-ref runtime_screens growth not caught", bool(check_tree(tree, grow_runtime, valid, base)))
    shrink = {"version": 1, "entries": {"scripts/ui/a.gd": dict(c1)}, "runtime_screens": ["x"]}
    expect("base-ref shrink rejected", not check_tree(tree, shrink, valid, base))
    formatted = format_allowlist({"scripts/ui/a.gd": dict(c1)}, ["x"])
    try:
        parsed = json.loads(formatted)
        ok = validate_allowlist(parsed) == []
    except json.JSONDecodeError:
        ok = False
    expect("generated allowlist invalid", ok)

    base_counts = dict(c1)
    head_counts = dict(c1)
    # Diff-local: untouched file shrunk on main must NOT fail PR mode
    if check_diff_local({"scripts/ui/a.gd": head_counts}, {"scripts/ui/a.gd": base_counts}):
        problems.append("diff-local unchanged file failed")
    if not check_diff_local({"scripts/ui/a.gd": {"raw_size": 2, "bypass": 0, "unknown_role": 0, "scene_size": 0}}, {"scripts/ui/a.gd": base_counts}):
        problems.append("diff-local regression on touched file not caught")
    if not check_diff_local({"scripts/ui/new.gd": dict(c1)}, {}):
        problems.append("diff-local violation in new file not caught")

    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print("self-test: typography rules, allowlist growth, theme and art exemptions proven")
    return 0


def _git_changed_paths(base_ref: str) -> tuple[set[str], set[str]]:
    changed: set[str] = set()
    added: set[str] = set()
    try:
        out = subprocess.check_output(
            ["git", "diff", "--name-status", "--diff-filter=ACM", f"{base_ref}...HEAD"],
            cwd=ROOT, text=True, stderr=subprocess.DEVNULL,
        )
        for line in out.splitlines():
            parts = line.strip().split("\t")
            if len(parts) >= 2:
                status, rel = parts[0], parts[-1].replace("\\", "/")
                changed.add(rel)
                if status.startswith("A"):
                    added.add(rel)
    except (subprocess.CalledProcessError, FileNotFoundError):
        pass
    for cmd in (
        ["git", "diff", "--name-only", "--diff-filter=ACM", "HEAD"],
        ["git", "ls-files", "--others", "--exclude-standard"],
    ):
        try:
            out = subprocess.check_output(cmd, cwd=ROOT, text=True, stderr=subprocess.DEVNULL)
            for line in out.splitlines():
                rel = line.strip().replace("\\", "/")
                if rel:
                    changed.add(rel)
        except (subprocess.CalledProcessError, FileNotFoundError):
            pass
    return changed, added


def _git_show_file(ref: str, rel: str) -> str | None:
    try:
        return subprocess.check_output(
            ["git", "show", f"{ref}:{rel}"],
            cwd=ROOT, text=True, stderr=subprocess.DEVNULL,
        )
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None


def check_diff_local(
    head_counts: dict[str, dict[str, int]],
    base_counts: dict[str, dict[str, int]],
) -> list[str]:
    fails: list[str] = []
    zero = {k: 0 for k in RULE_KEYS}
    for path, h_counts in sorted(head_counts.items()):
        b_counts = base_counts.get(path, zero)
        for key in RULE_KEYS:
            hv = h_counts.get(key, 0)
            bv = b_counts.get(key, 0)
            if hv > bv:
                if path not in base_counts:
                    fails.append(f"{path}: new file has {key}={hv} typography violation(s)")
                else:
                    fails.append(f"{path}: {key} grew from {bv} to {hv} relative to base ref")
    return fails


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", default="", help="Git ref for diff-local PR comparison.")
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--generate-allowlist", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    if args.generate_allowlist:
        return generate_allowlist()

    if args.base:
        changed, added = _git_changed_paths(args.base)
        scoped = sorted(p for p in changed if in_scope_path(p) and (ROOT / p).is_file())
        head_files = {rel: (ROOT / rel).read_text(encoding="utf-8") for rel in scoped}
        head_counts, theme_fails = scan_files(head_files)
        fails = [f"{THEME_REL}: {line}" for line in theme_fails]
        base_files: dict[str, str] = {}
        for rel in scoped:
            if rel in added or rel == THEME_REL:
                continue
            prev = _git_show_file(args.base, rel)
            if prev is not None:
                base_files[rel] = prev
        base_counts, _ = scan_files(base_files)
        fails.extend(check_diff_local(head_counts, base_counts))
        if ALLOWLIST_REL in changed and (ROOT / ALLOWLIST_REL).is_file():
            try:
                allow = load_allowlist_file(ROOT / ALLOWLIST_REL)
                fails.extend(validate_allowlist(allow))
                base_al = base_allowlist(args.base)
                if isinstance(allow, dict) and isinstance(base_al, dict):
                    a_entries = allow.get("entries") or {}
                    b_entries = base_al.get("entries") or {}
                    for path, counts in sorted(a_entries.items()):
                        if path not in changed or not isinstance(counts, dict):
                            continue
                        prev_c = b_entries.get(path) if isinstance(b_entries.get(path), dict) else {}
                        for key in RULE_KEYS:
                            if counts.get(key, 0) > prev_c.get(key, 0):
                                fails.append(
                                    f"{ALLOWLIST_REL}: {path} {key} grew from {prev_c.get(key, 0)} to {counts.get(key, 0)}"
                                )
            except json.JSONDecodeError as error:
                fails.append(f"{ALLOWLIST_REL}: invalid JSON ({error})")
        if fails:
            print("typography lint failures (diff-local):", file=sys.stderr)
            for line in fails:
                print(f"  {line}", file=sys.stderr)
            print("Use UiTypography roles; see docs/requirements.md REQ-P1-07 and the wiki UX page.",
                  file=sys.stderr)
            return 1
        print(f"typography: OK (diff-local, {len(scoped)} changed UI file(s))")
        return 0

    files = read_tree()
    counts, theme_fails = scan_files(files)
    fails = [f"{THEME_REL}: {line}" for line in theme_fails]
    allow_path = ROOT / ALLOWLIST_REL
    if allow_path.is_file():
        try:
            allow = load_allowlist_file(allow_path)
        except json.JSONDecodeError as error:
            allow = {"error": str(error)}
    else:
        allow = {"version": 1, "entries": {}, "runtime_screens": []}
    fails.extend(check_tree(counts, allow, set(files.keys()), None))
    if fails:
        print("typography lint failures:", file=sys.stderr)
        for line in fails:
            print(f"  {line}", file=sys.stderr)
        print("Use UiTypography roles; see docs/requirements.md REQ-P1-07 and the wiki UX page.",
              file=sys.stderr)
        return 1
    total = sum(sum(c.values()) for c in counts.values())
    print(f"typography: OK ({len(counts)} allowlisted file(s), {total} outstanding violation(s))")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
