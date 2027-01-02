#!/usr/bin/env python3
"""Load UX VLM rubrics/screens and map changed paths → screen ids."""

from __future__ import annotations

import fnmatch
import re
import sys
from pathlib import Path
from typing import Any

import yaml

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_RUBRICS = Path(__file__).resolve().parent / "rubrics.yaml"
DEFAULT_SCREENS = Path(__file__).resolve().parent / "screens.yaml"

UI_PATH_PREFIXES = (
    "scenes/",
    "ui/",
    "scripts/ui/",
    "assets/ui/",
    "fonts/",
)

# Screen kinds drive the CTA rule. Flow screens (the path to a match or a
# season) must name their primary door; browse and overlay screens must not.
SCREEN_KINDS = ("flow", "browse", "overlay")
CTA_SIDES = ("left", "center", "right")


def load_yaml(path: Path) -> dict[str, Any]:
    data = yaml.safe_load(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise ValueError(f"{path}: expected a mapping at the root")
    return data


def load_catalogue(
    rubrics_path: Path = DEFAULT_RUBRICS,
    screens_path: Path = DEFAULT_SCREENS,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]], list[str], list[str]]:
    rubrics_doc = load_yaml(rubrics_path)
    screens_doc = load_yaml(screens_path)
    rubrics = list(rubrics_doc.get("rubrics") or [])
    screens = list(screens_doc.get("screens") or [])
    shared = [str(p) for p in (screens_doc.get("shared_paths") or [])]
    support = [str(p) for p in (screens_doc.get("support_paths") or [])]
    if not rubrics:
        raise ValueError(f"{rubrics_path}: no rubrics")
    if not screens:
        raise ValueError(f"{screens_path}: no screens")
    validate_screens(screens, screens_path)
    return rubrics, screens, shared, support


def validate_screens(screens: list[dict[str, Any]], path: Path) -> None:
    """Fail closed on a catalogue that cannot enforce the CTA map.

    A flow screen without `primary_cta` would silently fall back to the soft
    "obvious primary door" wording that let a hub ship without CONTINUE.
    """
    seen: set[str] = set()
    for screen in screens:
        sid = str(screen.get("id") or "").strip()
        if not sid:
            raise ValueError(f"{path}: a screen has no id")
        if sid in seen:
            raise ValueError(f"{path}: duplicate screen id {sid!r}")
        seen.add(sid)
        kind = str(screen.get("kind") or "").strip().lower()
        if kind not in SCREEN_KINDS:
            raise ValueError(
                f"{path}: screen {sid!r} has kind {kind!r}; "
                f"expected one of {', '.join(SCREEN_KINDS)}"
            )
        cta = screen.get("primary_cta")
        if cta is None:
            if kind == "flow":
                raise ValueError(
                    f"{path}: flow screen {sid!r} must declare primary_cta "
                    "(labels: [<door label>], optional side: right)"
                )
            continue
        if kind != "flow":
            raise ValueError(
                f"{path}: only flow screens declare primary_cta "
                f"({sid!r} is {kind})"
            )
        if not isinstance(cta, dict):
            raise ValueError(f"{path}: screen {sid!r} primary_cta must be a mapping")
        labels = cta.get("labels")
        if not isinstance(labels, list) or not labels:
            raise ValueError(f"{path}: screen {sid!r} primary_cta needs labels")
        for label in labels:
            if not str(label).strip():
                raise ValueError(f"{path}: screen {sid!r} has an empty CTA label")
        side = str(cta.get("side") or "").strip().lower()
        if side and side not in CTA_SIDES:
            raise ValueError(
                f"{path}: screen {sid!r} primary_cta side {side!r}; "
                f"expected one of {', '.join(CTA_SIDES)}"
            )


def mapped_script_paths(screens: list[dict[str, Any]]) -> set[str]:
    out: set[str] = set()
    for screen in screens:
        for script in screen.get("scripts") or []:
            out.add(str(script).replace("\\", "/"))
    return out


def list_ui_scripts(root: Path = ROOT) -> list[str]:
    base = root / "scripts" / "ui"
    if not base.is_dir():
        return []
    return sorted(
        str(p.relative_to(root)).replace("\\", "/")
        for p in base.rglob("*.gd")
    )


def _auto_helper_screens(
    screens: list[dict[str, Any]],
    root: Path = ROOT,
) -> dict[str, list[dict[str, Any]]]:
    """Map transitive `scripts/ui/*.gd` helpers to catalogue screens via dep_graph."""
    if root.resolve() != ROOT.resolve():
        return {}
    ci_dir = str(ROOT / "tools" / "ci")
    if ci_dir not in sys.path:
        sys.path.insert(0, ci_dir)
    try:
        import dep_graph  # noqa: E402
        rev = dep_graph.build_graph().get("reverse") or {}
    except Exception:
        return {}
    script_to_screens: dict[str, list[dict[str, Any]]] = {}
    for screen in screens:
        for s in screen.get("scripts") or []:
            script_to_screens.setdefault(str(s).replace("\\", "/"), []).append(screen)
    resolved: dict[str, list[dict[str, Any]]] = {}
    for ui_path in list_ui_scripts(root):
        if ui_path in script_to_screens:
            continue
        seen: set[str] = set()
        stack = [ui_path]
        hits: dict[str, dict[str, Any]] = {}
        while stack:
            cur = stack.pop()
            if cur in seen:
                continue
            seen.add(cur)
            for scr in script_to_screens.get(cur, []):
                hits[str(scr["id"])] = scr
            for parent in rev.get(cur, ()):
                if parent.startswith("scripts/ui/") or parent.startswith("scenes/") or parent.startswith("ui/"):
                    if parent not in seen:
                        stack.append(parent)
        if hits:
            resolved[ui_path] = list(hits.values())
    return resolved


def unmapped_ui_scripts(
    screens: list[dict[str, Any]],
    support_paths: list[str],
    *,
    root: Path = ROOT,
) -> list[str]:
    """scripts/ui/*.gd files that are neither on a screen, auto-mapped, nor support_paths."""
    covered = mapped_script_paths(screens)
    for pat in support_paths:
        covered.add(pat.replace("\\", "/"))
    auto = _auto_helper_screens(screens, root=root)
    covered.update(auto.keys())
    return [p for p in list_ui_scripts(root) if p not in covered]


def assert_catalogue_complete(
    screens: list[dict[str, Any]],
    support_paths: list[str],
    *,
    root: Path = ROOT,
) -> None:
    missing = unmapped_ui_scripts(screens, support_paths, root=root)
    if missing:
        preview = "\n".join(f"  - {p}" for p in missing[:40])
        more = "" if len(missing) <= 40 else f"\n  … and {len(missing) - 40} more"
        raise ValueError(
            f"{len(missing)} scripts/ui path(s) are not on any catalogue screen "
            f"or support_paths:\n{preview}{more}"
        )


def cta_labels(screen: dict[str, Any]) -> list[str]:
    """Required primary-CTA labels for a screen (empty when it has none)."""
    cta = screen.get("primary_cta") or {}
    return [str(label).strip() for label in (cta.get("labels") or [])]


def cta_side(screen: dict[str, Any]) -> str:
    """Required side for the primary CTA ('', 'left', 'center', or 'right')."""
    cta = screen.get("primary_cta") or {}
    return str(cta.get("side") or "").strip().lower()


def normalise_label(text: str) -> str:
    """Upper-case, punctuation-free form so 'Kick Off' matches 'KICK OFF'."""
    return " ".join(re.sub(r"[^A-Z0-9]+", " ", str(text).upper()).split())


def label_seen(label: str, seen_text: str) -> bool:
    """True when `label` appears as whole words inside `seen_text`."""
    wanted = normalise_label(label)
    if not wanted:
        return False
    return f" {wanted} " in f" {normalise_label(seen_text)} "


def cta_requirement(screen: dict[str, Any]) -> str:
    """One plain-English line naming what the grader must see for this screen."""
    sid = str(screen.get("id") or "screen")
    title = str(screen.get("title") or sid)
    kind = str(screen.get("kind") or "").strip().lower()
    if kind == "flow":
        labels = cta_labels(screen)
        pretty = " or ".join(f"'{label}'" for label in labels)
        side = cta_side(screen)
        where = (
            f" and positioned on the {side}-hand side of the screen" if side else ""
        )
        return (
            f'This screen is {sid} ("{title}"), a flow screen. Required primary '
            f"CTA: one clear, legible control labelled {pretty}{where}. Fail the "
            "cta rubric if that exact label is missing, cut off, unreadable, or "
            "too weak to spot; another door does not stand in for it."
        )
    if kind == "browse":
        return (
            f'This screen is {sid} ("{title}"), a browse screen. Judge the cta '
            "rubric against the leave door: BACK (or an equally clear "
            "leave/dismiss door) is the screen's primary action. Pass when that "
            "door is clearly visible and readable; do not require CONTINUE. "
            "CONTINUE is a normal secondary door here, so its styling or "
            "visibility is not a cta failure and it must not stand in for BACK."
        )
    return (
        f'This screen is {sid} ("{title}"), an overlay. Do not require a '
        "CONTINUE door; judge only whether the live chrome reads clearly."
    )


def is_ui_path(path: str) -> bool:
    norm = path.replace("\\", "/").lstrip("./")
    return any(norm == p[:-1] or norm.startswith(p) for p in UI_PATH_PREFIXES)


def companion_path(path: str) -> str:
    """A Godot-written `<script>.gd.uid` maps as the script it names.

    Godot writes a `.uid` beside every new script, so a PR that adds a UI
    module carries both files. Mapping the companion as the script keeps the
    catalogue's completeness and screen rules honest instead of calling the
    `.uid` an orphan (and a `.uid` for a script that is not on a screen would
    still fail through its own name).
    """
    norm = path.replace("\\", "/").lstrip("./")
    if norm.endswith(".gd.uid"):
        return norm[: -len(".uid")]
    return norm


def _match_glob(path: str, pattern: str) -> bool:
    norm = path.replace("\\", "/").lstrip("./")
    pat = pattern.replace("\\", "/")
    if "**" in pat:
        # fnmatch does not treat ** as recursive; approximate.
        parts = pat.split("**/")
        if len(parts) == 2 and parts[0] == "":
            return fnmatch.fnmatch(norm, parts[1]) or f"/{parts[1]}" in f"/{norm}"
        if len(parts) == 2:
            prefix, rest = parts
            if not norm.startswith(prefix):
                return False
            remainder = norm[len(prefix) :]
            return fnmatch.fnmatch(remainder, rest) or fnmatch.fnmatch(
                remainder, "*/" + rest
            )
    return fnmatch.fnmatch(norm, pat)


def is_support_path(path: str, support_paths: list[str]) -> bool:
    norm = path.replace("\\", "/").lstrip("./")
    return any(_match_glob(norm, pat) or norm == pat for pat in support_paths)


def screens_for_paths(
    changed_paths: list[str],
    screens: list[dict[str, Any]],
    shared_paths: list[str],
    support_paths: list[str] | None = None,
) -> list[dict[str, Any]]:
    """Return unique catalogue screens affected by changed paths."""
    support_paths = support_paths or []
    ui_paths = [p for p in changed_paths if is_ui_path(p)]
    if not ui_paths:
        return []

    hit_shared = any(
        _match_glob(p, pat) for p in ui_paths for pat in shared_paths
    )
    if hit_shared:
        return list(screens)

    # Support-only helpers are completeness-covered but not graded alone.
    gradeable = [p for p in ui_paths if not is_support_path(p, support_paths)]
    if not gradeable:
        return []

    script_to_screens: dict[str, list[dict[str, Any]]] = {}
    for screen in screens:
        for script in screen.get("scripts") or []:
            script_to_screens.setdefault(str(script), []).append(screen)

    found: dict[str, dict[str, Any]] = {}
    auto_helpers = _auto_helper_screens(screens)
    for path in gradeable:
        norm = companion_path(path)
        for screen in script_to_screens.get(norm, []):
            found[str(screen["id"])] = screen
        for screen in auto_helpers.get(norm, []):
            found[str(screen["id"])] = screen
        if norm.startswith("scripts/ui/"):
            for script, bucket in script_to_screens.items():
                if norm == script or norm.endswith("/" + script):
                    for screen in bucket:
                        found[str(screen["id"])] = screen

    return list(found.values())


def unmapped_changed_paths(
    changed_paths: list[str],
    screens: list[dict[str, Any]],
    shared_paths: list[str],
    support_paths: list[str],
) -> list[str]:
    """UI paths that are not shared, not support, not auto-mapped, and hit no catalogue screen."""
    mapped = mapped_script_paths(screens)
    auto_helpers = _auto_helper_screens(screens)
    out: list[str] = []
    for path in changed_paths:
        if not is_ui_path(path):
            continue
        norm = companion_path(path)
        if any(_match_glob(norm, pat) for pat in shared_paths):
            continue
        if is_support_path(norm, support_paths):
            continue
        if norm in mapped or norm in auto_helpers:
            continue
        # ui/components etc. under shared ui/** already handled; leftover scripts/ui
        if norm.startswith("scripts/ui/"):
            out.append(path.replace("\\", "/").lstrip("./"))
    return out


def screen_by_id(
    screens: list[dict[str, Any]], screen_id: str
) -> dict[str, Any] | None:
    for screen in screens:
        if str(screen.get("id")) == screen_id:
            return screen
    return None


def format_failure_scripts(screen: dict[str, Any]) -> str:
    scripts = screen.get("scripts") or []
    return ", ".join(str(s) for s in scripts) if scripts else "(no scripts)"


