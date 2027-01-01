#!/usr/bin/env python3
"""Static audit for co-located UI action authority metadata (#3165).

Checks:
- schema of every ``const ACTION_AUTHORITY`` or ``const ACTION_AUTHORITY_OVERRIDE`` table;
- ``sim_entry`` symbols exist in ``scripts/sim`` / ``scripts/data``;
- 100% coverage of door ``ROUTES`` keys and handled action IDs (prefix-aware);
- tracked non-door surface metadata matches ``tools/arch/action_surfaces.json``;
- no untracked script adds a ``ROUTES`` table or entry handler;
- ``read_only`` handlers do not reach sim-mutating targets.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DOORS_PATH = "tools/arch/arch_doors.json"
SURFACES_PATH = "tools/arch/action_surfaces.json"

VALID_CATEGORIES = ("god", "manager", "all", "read_only")
VALID_SCOPES = ("none", "world", "club", "player_club", "loan_parent", "loan_loanee",
                "fixture_side")
ENTITY_SCOPES = ("club", "player_club", "loan_parent", "loan_loanee", "fixture_side")

ALLOW_WILDCARDS = ("Prefs.save_", "LeagueSaveCatalog.", "LeagueInterest.set_",
                   "PrefsStore.save_")
ALLOW_EXACT = {
    "LeagueSave.touch", "LeagueSave.write_copy", "LeagueSave.close", "LeagueSave.ensure_open",
    "LeagueSave.put_meta",
    "LeagueSeason.open", "LeagueSeason.set_watch", "LeagueSeason.set_interest",
    "LeagueSeason.set_player_interest",
    "LeagueInterestAlerts.set_mask", "LeagueInterestAlerts.reset", "LeagueInterestAlerts.flip",
    "LeaguePlanner.arm", "LeagueCupView.mark_draw_seen", "LeagueEuropeDraws.mark_seen",
    "NewsQuery.mark_followed_viewed", "NewsQuery.mark_viewed",
    "LeagueInterestEvent.mark_viewed", "CustomClubLoadCheck.dismiss",
    "CustomClubLoadCheck.dismiss_kind", "CustomCompetitionLoadCheck.dismiss",
    "LeaguePlayerInterest.clear_updates",
}

MUTATING_SYMBOLS = {
    "MarketDeals.force", "MarketDeals.block", "MarketDeals.rewrite",
    "MarketLoanBack.force",
    "MarketWars.force", "MarketWars.block", "MarketWars.open", "MarketWars.join",
    "MarketWars.raise", "MarketWars.withdraw", "MarketWars.collapse",
    "MarketWars.collapse_open", "MarketWars.resolve", "MarketWars.due",
    "MarketLoans.recall", "MarketLoans.exercise_option",
    "MarketRepair.repair", "MarketRepair.shed", "MarketRepair.relist",
    "MarketRepairRelease.release", "MarketSalaryCap.pin",
    "MarketFFPSanctions.clear_pending", "MarketFFPSanctions.book",
    "MarketFFPSanctions.book_breach", "MarketFFPSanctions.apply_at_table_start",
    "MarketFFPSanctions.apply_all", "MarketFFPSanctions.settle", "MarketFFPSanctions.tick",
    "MarketFFPSanctions.sync_state", "MarketFFPSanctions._void",
    "AcademyPromotion.promote", "AcademyPromotion.graduate_rollover",
    "AcademyPromotion.run_ai_month", "AcademyPromotion.run_ai_rollover",
    "AcademyPromotion._promote_club", "AcademyPromotion._release",
    "JobDoors.sack", "JobDoors.appoint", "JobDoors.block", "JobDoors.promote",
    "LeagueSeasonAdvance.begin", "LeagueSeasonAdvance.auto", "LeagueSeasonAdvance.to_date",
    "SeasonRollover.apply",
    "SimulationDetail.queue_nation_floor", "SimulationDetail.queue_competition",
    "SimulationDetail.cancel_nation", "SimulationDetail.cancel_competition",
    "SimulationDetail.cancel_all", "SimulationDetail.apply_rollover",
    "CustomClubStore.write", "CustomClubStore.duplicate_club", "CustomClubStore.delete",
    "CustomClubStore.delete_file", "CustomClubStore.delete_in",
    "CustomCompetitionStore.write", "CustomCompetitionStore.duplicate_competition",
    "CustomCompetitionStore.delete", "CustomCompetitionStore.delete_file",
    "LeagueSeasonBoot.begin_create", "LeagueSeasonBoot.create",
    "LeagueSeasonBoot.build_fixtures",
    "MatchEngine._init",
    "LeagueSeasonWatch.start", "LeagueSeasonWatch.settle_as_auto", "LeagueSeasonWatch.cancel",
    "PLDatabase.execute", "PLDatabase.transaction",
}

_CONTROL = {"if", "elif", "while", "for", "match", "return", "func", "var", "const", "not",
            "and", "or", "in", "is", "as", "assert", "await", "yield", "when", "else"}

VERB_NAMES = ("verb", "action", "id")


def strip_comments(src: str) -> str:
    out: list[str] = []
    for line in src.splitlines():
        in_str = False
        esc = False
        cut = len(line)
        for i, ch in enumerate(line):
            if in_str:
                if esc:
                    esc = False
                elif ch == "\\":
                    esc = True
                elif ch == '"':
                    in_str = False
            else:
                if ch == '"':
                    in_str = True
                elif ch == "#":
                    cut = i
                    break
        out.append(line[:cut])
    return "\n".join(out)


def blank_strings(src: str) -> str:
    out: list[str] = []
    i = 0
    n = len(src)
    while i < n:
        ch = src[i]
        if ch == '"':
            out.append('""')
            i += 1
            esc = False
            while i < n:
                c = src[i]
                if esc:
                    esc = False
                elif c == "\\":
                    esc = True
                elif c == '"':
                    i += 1
                    break
                i += 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def _blank_lambda_bodies(span: str) -> str:
    out: list[str] = []
    blank_indent: int | None = None
    for line in span.splitlines(keepends=True):
        indent = len(line) - len(line.lstrip("\t "))
        if blank_indent is not None:
            if line.strip() and indent <= blank_indent:
                blank_indent = None
            else:
                out.append("\n" if line.endswith("\n") else "")
                continue
        if re.search(r"(?<![.\w])func\s*\(", line):
            nl = "\n" if line.endswith("\n") else ""
            body = line.rstrip("\n")
            colon = body.rfind(":")
            if colon < 0:
                out.append(line)
                continue
            tail = body[colon + 1:].strip()
            if tail:
                out.append(body[:colon + 1] + nl)
            else:
                out.append(body[:colon + 1] + nl)
                blank_indent = indent
            continue
        out.append(line)
    return "".join(out)


def blank_deferred_lambdas(code: str) -> str:
    marker = "LeagueBusy.next("
    if marker not in code:
        return code
    parts: list[str] = []
    pos = 0
    while True:
        idx = code.find(marker, pos)
        if idx < 0:
            parts.append(code[pos:])
            break
        start = idx + len(marker)
        depth = 1
        i = start
        while i < len(code) and depth > 0:
            ch = code[i]
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
            i += 1
        parts.append(code[pos:start])
        parts.append(_blank_lambda_bodies(code[start:i]))
        pos = i
    return "".join(parts)


def extract_braces(src: str, start: int, open_ch: str = "{", close_ch: str = "}") -> str:
    depth = 0
    i = start
    n = len(src)
    while i < n:
        ch = src[i]
        if ch == '"':
            i += 1
            esc = False
            while i < n:
                c = src[i]
                if esc:
                    esc = False
                elif c == "\\":
                    esc = True
                elif c == '"':
                    break
                i += 1
        elif ch == open_ch:
            depth += 1
        elif ch == close_ch:
            depth -= 1
            if depth == 0:
                return src[start:i + 1]
        i += 1
    raise ValueError("unbalanced block")


class DictParser:
    def __init__(self, text: str) -> None:
        self.text = text
        self.i = 0

    def _ws(self) -> None:
        while self.i < len(self.text) and self.text[self.i] in " \t\r\n":
            self.i += 1

    def parse(self):
        self._ws()
        value = self._value()
        self._ws()
        if self.i != len(self.text):
            raise ValueError("trailing text at %d" % self.i)
        return value

    def _value(self):
        self._ws()
        if self.i >= len(self.text):
            raise ValueError("unexpected end")
        ch = self.text[self.i]
        if ch == "{":
            self.i += 1
            out = {}
            self._ws()
            if self.text[self.i] == "}":
                self.i += 1
                return out
            while True:
                self._ws()
                if self.text[self.i] == "}":
                    self.i += 1
                    return out
                if self.text[self.i] == '"':
                    key = self._string()
                else:
                    m = re.match(r"[A-Za-z_]\w*", self.text[self.i:])
                    if not m:
                        raise ValueError("bad key at %d" % self.i)
                    key = m.group(0)
                    self.i += len(key)
                self._ws()
                if self.text[self.i] != ":":
                    raise ValueError("expected : at %d" % self.i)
                self.i += 1
                if key in out:
                    raise ValueError("duplicate key %r" % key)
                out[key] = self._value()
                self._ws()
                if self.text[self.i] == ",":
                    self.i += 1
                    continue
                if self.text[self.i] == "}":
                    self.i += 1
                    return out
                raise ValueError("expected , or } at %d" % self.i)
        if ch == "[":
            self.i += 1
            out_list = []
            self._ws()
            if self.text[self.i] == "]":
                self.i += 1
                return out_list
            while True:
                self._ws()
                if self.text[self.i] == "]":
                    self.i += 1
                    return out_list
                out_list.append(self._value())
                self._ws()
                if self.text[self.i] == ",":
                    self.i += 1
                    continue
                if self.text[self.i] == "]":
                    self.i += 1
                    return out_list
                raise ValueError("expected , or ] at %d" % self.i)
        if ch == '"':
            return self._string()
        for word, val in (("true", True), ("false", False)):
            if self.text.startswith(word, self.i):
                self.i += len(word)
                return val
        num = re.match(r"-?\d+(\.\d+)?", self.text[self.i:])
        if num:
            self.i += len(num.group(0))
            return int(num.group(0)) if "." not in num.group(0) else float(num.group(0))
        raise ValueError("bad value at %d" % self.i)

    def _string(self) -> str:
        assert self.text[self.i] == '"'
        self.i += 1
        out = []
        while self.i < len(self.text):
            ch = self.text[self.i]
            if ch == "\\":
                out.append(self.text[self.i + 1])
                self.i += 2
                continue
            if ch == '"':
                self.i += 1
                return "".join(out)
            out.append(ch)
            self.i += 1
        raise ValueError("unterminated string")


def dict_entries(block: str) -> list[tuple[str, str]]:
    inner = block[1:-1]
    out: list[tuple[str, str]] = []
    i = 0
    n = len(inner)

    def skip_ws(pos: int) -> int:
        while pos < n and inner[pos] in " \t\r\n":
            pos += 1
        return pos

    def skip_string(pos: int) -> int:
        pos += 1
        esc = False
        while pos < n:
            c = inner[pos]
            if esc:
                esc = False
            elif c == "\\":
                esc = True
            elif c == '"':
                return pos + 1
            pos += 1
        return pos

    def skip_value(pos: int) -> int:
        depth = 0
        while pos < n:
            c = inner[pos]
            if c == '"':
                pos = skip_string(pos)
                continue
            if c in "([{":
                depth += 1
            elif c in ")]}":
                depth -= 1
            elif c == "," and depth == 0:
                return pos
            pos += 1
        return pos

    while True:
        i = skip_ws(i)
        if i >= n:
            break
        start = i
        if inner[i] == '"':
            i = skip_string(i)
        else:
            m = re.match(r"[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*", inner[i:])
            if not m:
                raise ValueError("bad key at %d" % i)
            i += len(m.group(0))
        key_expr = inner[start:i].strip()
        j = skip_ws(i)
        if j >= n or inner[j] != ":":
            raise ValueError("expected : after key %r" % key_expr)
        vstart = skip_ws(j + 1)
        vend = skip_value(vstart)
        out.append((key_expr, inner[vstart:vend].strip()))
        i = vend
        if i < n and inner[i] == ",":
            i += 1
    return out


def dict_key_expressions(block: str) -> list[str]:
    return [key for key, _value in dict_entries(block)]


class FileInfo:
    def __init__(self, path: str, raw: str) -> None:
        self.path = path
        self.raw = raw
        self.src = strip_comments(raw)
        self.class_name = ""
        self.extends = ""
        m = re.search(r"^class_name\s+([A-Za-z_]\w*)", self.src, re.M)
        if m:
            self.class_name = m.group(1)
        m = re.search(r"^extends\s+(.+)$", self.src, re.M)
        if m:
            self.extends = m.group(1).strip()
        self.funcs: dict[str, str] = {}
        lines = self.src.splitlines()
        i = 0
        while i < len(lines):
            line = lines[i]
            m = re.match(r"^(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(", line)
            if m:
                name = m.group(1)
                j = i + 1
                while j < len(lines):
                    nxt = lines[j]
                    if nxt.strip() == "":
                        j += 1
                        continue
                    if nxt.startswith("\t") or nxt.startswith(" "):
                        j += 1
                        continue
                    break
                self.funcs[name] = "\n".join(lines[i:j])
                i = j
                continue
            i += 1
        self.consts: dict[str, str] = {}
        for m in re.finditer(r'^const\s+([A-Za-z_]\w*)\s*(?::[^=\n]+)?:?=\s*("(?:[^"\\]|\\.)*")',
                             self.src, re.M):
            self.consts[m.group(1)] = json.loads(m.group(2))

    def action_table(self):
        m = re.search(r"^const\s+ACTION_AUTHORITY(?:_OVERRIDE)?\b[^=\n]*=\s*\{", self.src, re.M)
        if not m:
            return None
        block = extract_braces(self.src, m.end() - 1)
        return DictParser(block).parse()

    def routes_entries(self, resolver) -> dict[str, str]:
        m = re.search(r"^(?:static\s+)?(?:var|const)\s+ROUTES\b[^=\n]*=\s*\{", self.src, re.M)
        if not m:
            return {}
        block = extract_braces(self.src, m.end() - 1)
        out: dict[str, str] = {}
        for expr, value in dict_entries(block):
            val = resolver(expr.strip())
            if val is None:
                raise ValueError("%s: unresolved ROUTES key %r" % (self.path, expr))
            out[val] = value
        return out

    def routes_keys(self, resolver) -> set[str]:
        return set(self.routes_entries(resolver))

    def comparison_values(self, text: str, resolver, names=("id", "b", "rest", "verb",
                                                              "wanted")) -> set[str]:
        vals: set[str] = set()
        alt = "|".join(names)
        for m in re.finditer(
                r"(?<![.\w])(?:%s)\s*(?:==|!=)\s*"
                r'("(?:[^"\\]|\\.)*"|[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)?)' % alt, text):
            val = resolver(m.group(1))
            if val:
                vals.add(val)
        for m in re.finditer(
                r"(?<![.\w])(?:%s)\.begins_with\(\s*([^)]*)\)" % alt, text):
            arg = m.group(1)
            for lit in re.findall(r'"(?:[^"\\]|\\.)*"', arg):
                value = json.loads(lit)
                if value:
                    vals.add(value)
            for ref in re.findall(r"[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)?", arg):
                val = resolver(ref)
                if val:
                    vals.add(val)
        return vals

    def press_keys(self, resolver, const_resolver) -> set[str]:
        out: set[str] = self.comparison_values(self.src, resolver, names=("id", "b"))
        for fname in ("press", "act"):
            body = self.funcs.get(fname)
            if body is None:
                continue
            for lit in re.findall(r'"(?:[^"\\]|\\.)*"', body):
                text = json.loads(lit)
                if text.endswith(":") and len(text) > 1:
                    out.add(text)
            out |= self.match_arm_keys(body, resolver, const_resolver)
        return out

    def match_arm_keys(self, body: str, resolver, const_resolver) -> set[str]:
        out: set[str] = set()
        lines = body.splitlines()
        in_match = False
        match_indent = 0
        for line in lines:
            stripped = line.strip()
            indent = len(line) - len(line.lstrip("\t"))
            m = re.match(r"^match\s+(\w+)\s*:", stripped)
            if m and m.group(1) in ("id", "verb"):
                in_match = True
                match_indent = indent
                continue
            if in_match and stripped and indent <= match_indent and not stripped.startswith('"'):
                in_match = False
            if not in_match:
                continue
            m = re.match(r'^("(?:[^"\\]|\\.)*")\s*:', stripped)
            if m:
                out.add(json.loads(m.group(1)))
        return out

    def local_calls(self, text: str) -> set[str]:
        code = blank_strings(text)
        out: set[str] = set()
        for m in re.finditer(r"(?<![.\w])([A-Za-z_]\w*)\s*\(", code):
            name = m.group(1)
            if name in _CONTROL:
                continue
            if name in self.funcs:
                out.add(name)
        return out

    def verb_tokens(self, body: str) -> set[str]:
        out: set[str] = set()
        lines = body.splitlines()
        alt = "|".join(VERB_NAMES)
        for idx, line in enumerate(lines):
            stripped = line.strip()
            if not re.match(r"^match\s+(?:%s)\s*:" % alt, stripped):
                continue
            indent = len(line) - len(line.lstrip("\t"))
            arm_indent: int | None = None
            for j in range(idx + 1, len(lines)):
                nxt = lines[j]
                if not nxt.strip():
                    continue
                n_indent = len(nxt) - len(nxt.lstrip("\t"))
                if n_indent <= indent:
                    break
                if arm_indent is None:
                    arm_indent = n_indent
                if n_indent != arm_indent:
                    continue
                arm = re.match(r"^((?:\"(?:[^\"\\]|\\.)*\"\s*,\s*)*\"(?:[^\"\\]|\\.)*\")\s*:",
                               nxt.strip())
                if not arm:
                    continue
                for lit in re.findall(r'"(?:[^"\\]|\\.)*"', arm.group(1)):
                    value = json.loads(lit)
                    if value:
                        out.add(value)
        for m in re.finditer(r'(?<![.\w])(?:%s)\s*(?:==|!=)\s*"([^"]+)"' % alt, body):
            if m.group(1):
                out.add(m.group(1))
        return out


class Checker:
    def __init__(self, files: dict[str, FileInfo], doors: list[dict], surfaces: dict) -> None:
        self.files = files
        self.doors = doors
        self.surfaces = surfaces
        self.by_class: dict[str, FileInfo] = {}
        for info in files.values():
            if info.class_name:
                self.by_class[info.class_name] = info
        self.by_path = files
        self.surface_by_path = {s["path"]: s for s in surfaces.get("surfaces", [])}
        self.extra_keys = surfaces.get("extra_keys", {})
        self.extra_mutating: set[str] = set()

    def resolve_expr(self, expr: str, local: FileInfo):
        expr = expr.strip()
        if expr.startswith('"') and expr.endswith('"'):
            return json.loads(expr)
        m = re.match(r"^([A-Za-z_]\w*)\.([A-Za-z_]\w*)$", expr)
        if m:
            target = self.by_class.get(m.group(1))
            if target and m.group(2) in target.consts:
                return target.consts[m.group(2)]
            return None
        if re.match(r"^[A-Za-z_]\w*$", expr):
            return local.consts.get(expr)
        return None

    def resolve_method(self, cls: str, meth: str):
        seen = set()
        name = cls
        while name and name not in seen:
            seen.add(name)
            if name.endswith(".gd"):
                info = self.by_path.get(name)
            else:
                info = self.by_class.get(name)
            if info is None:
                return None
            if meth in info.funcs:
                return info, info.funcs[meth]
            ext = info.extends
            if ext.startswith('"'):
                m = re.match(r'^"res://([^"]+)"', ext)
                name = m.group(1) if m else ""
            elif ext:
                name = ext.split(".")[0].strip()
            else:
                name = ""
        return None

    def sim_entry_exists(self, symbol: str) -> bool:
        if "." not in symbol:
            return False
        cls, meth = symbol.split(".", 1)
        if cls not in self.by_class:
            return False
        info = self.by_class[cls]
        if not info.path.startswith(("scripts/sim/", "scripts/data/")):
            return False
        return self.resolve_method(cls, meth) is not None

    def calls_in(self, text: str, local: FileInfo) -> set[str]:
        code = blank_deferred_lambdas(blank_strings(text))
        calls: set[str] = set()
        sinks = {s.split(".", 1)[0] for s in MUTATING_SYMBOLS | self.extra_mutating}
        for m in re.finditer(r"\b([A-Za-z_]\w*)\.([A-Za-z_]\w*)\s*\(", code):
            cls, meth = m.group(1), m.group(2)
            if cls == "LeagueBusy" and meth == "next":
                continue
            if cls in self.by_class or cls in sinks:
                if meth == "new":
                    calls.add("%s._init" % cls)
                else:
                    calls.add("%s.%s" % (cls, meth))
        for m in re.finditer(r"(?<![.\w])([A-Za-z_]\w*)\s*\(", code):
            name = m.group(1)
            if name in _CONTROL:
                continue
            if local.class_name:
                calls.add("%s.%s" % (local.class_name, name))
        return calls

    def handled_verbs(self, info: FileInfo, value_expr: str) -> set[str]:
        verbs: set[str] = set()
        seen: set[str] = set()
        stack = list(info.local_calls(value_expr))
        while stack:
            name = stack.pop()
            if name in seen:
                continue
            seen.add(name)
            body = info.funcs.get(name)
            if not body:
                continue
            verbs |= info.verb_tokens(body)
            for callee in info.local_calls(body):
                if callee not in seen:
                    stack.append(callee)
        return verbs

    def trace(self, roots: set[str]) -> set[str]:
        bad: set[str] = set()
        seen: set[str] = set()
        stack = list(roots)
        while stack:
            sym = stack.pop()
            if sym in ALLOW_EXACT or any(sym.startswith(w) for w in ALLOW_WILDCARDS):
                continue
            if sym in MUTATING_SYMBOLS or sym in self.extra_mutating:
                bad.add(sym)
                continue
            if sym in seen:
                continue
            seen.add(sym)
            if "." not in sym:
                continue
            cls, meth = sym.split(".", 1)
            found = self.resolve_method(cls, meth)
            if found is None:
                continue
            info, body = found
            for callee in self.calls_in(body, info):
                if callee not in seen:
                    stack.append(callee)
        return bad

    def read_only_roots_for_key(self, info: FileInfo, key: str, manifest: dict) -> set[str] | None:
        handlers = manifest.get("handlers", {}) if manifest else {}
        resolver = lambda expr: self.resolve_expr(expr, info)
        if key in handlers:
            spec = handlers[key]
            if "." in spec:
                return {spec}
            body = info.funcs.get(spec)
            if body is not None:
                return self.calls_in(body, info)
            return set()
        roots: set[str] = set()
        try:
            routes = info.routes_entries(resolver)
        except ValueError:
            routes = {}
        if key in routes:
            roots |= self.calls_in(routes[key], info)
            for m in re.finditer(r'Callable\(\s*([A-Za-z_]\w*)\s*,\s*"([^"]+)"\s*\)', routes[key]):
                roots.add("%s.%s" % (m.group(1), m.group(2)))
        bodies, matched = self.key_bodies(info, key, resolver)
        roots |= bodies
        if not matched and not roots:
            for fname in ("press", "click", "hit", "confirm", "answer", "act"):
                body = info.funcs.get(fname)
                if body:
                    roots |= self.calls_in(body, info)
        return roots

    @staticmethod
    def _key_matches(val: str, key: str) -> bool:
        if val == key:
            return True
        if key.endswith(":") and val.startswith(key):
            return True
        return not key.endswith(":") and val.endswith(":") and key.startswith(val)

    def key_bodies(self, info: FileInfo, key: str, resolver) -> tuple[set[str], bool]:
        roots: set[str] = set()
        matched = False
        for body in info.funcs.values():
            lines = body.splitlines()
            for idx, line in enumerate(lines):
                stripped = line.strip()
                arm = re.match(r'^("(?:[^"\\]|\\.)*")\s*:', stripped)
                if arm:
                    val = json.loads(arm.group(1))
                    if self._key_matches(val, key):
                        matched = True
                        roots |= self.calls_in(self.block_at(lines, idx), info)
                    continue
                if "==" not in line and ".begins_with(" not in line:
                    continue
                vals = info.comparison_values(line, resolver)
                if any(self._key_matches(v, key) for v in vals):
                    matched = True
                    roots |= self.calls_in(self.block_at(lines, idx), info)
        return roots, matched

    @staticmethod
    def _colon_outside_strings(line: str) -> int:
        in_str = False
        esc = False
        for i, ch in enumerate(line):
            if in_str:
                if esc:
                    esc = False
                elif ch == "\\":
                    esc = True
                elif ch == '"':
                    in_str = False
            elif ch == '"':
                in_str = True
            elif ch == ":":
                return i
        return -1

    @classmethod
    def block_at(cls, lines: list[str], idx: int) -> str:
        line = lines[idx]
        indent = len(line) - len(line.lstrip("\t"))
        colon = cls._colon_outside_strings(line)
        tail = line[colon + 1:].strip() if colon >= 0 else ""
        if tail and not tail.startswith("#"):
            return tail
        out = [line]
        for j in range(idx + 1, len(lines)):
            nxt = lines[j]
            if nxt.strip() == "":
                out.append(nxt)
                continue
            n_indent = len(nxt) - len(nxt.lstrip("\t"))
            if n_indent <= indent:
                break
            out.append(nxt)
        return "\n".join(out)

    def check(self) -> list[str]:
        problems: list[str] = []
        tracked: dict[str, dict] = {}
        for door in self.doors:
            tracked[door["path"]] = {"kind": "door"}
        for path, manifest in self.surface_by_path.items():
            tracked[path] = {"kind": "surface", "manifest": manifest}
        for path, extra in self.extra_keys.items():
            if path not in tracked:
                problems.append("manifest extra_keys references untracked %s" % path)
        for path in tracked:
            info = self.by_path.get(path)
            if info is None:
                problems.append("%s: tracked module is missing" % path)
        all_tables = []
        for path, meta in sorted(tracked.items()):
            info = self.by_path.get(path)
            if info is None:
                continue
            try:
                table = info.action_table()
            except ValueError as err:
                problems.append("%s: unparseable ACTION_AUTHORITY (%s)" % (path, err))
                continue
            if table is None:
                problems.append("%s: missing const ACTION_AUTHORITY" % path)
                continue
            if not isinstance(table, dict) or not table:
                problems.append("%s: ACTION_AUTHORITY must be a non-empty Dictionary" % path)
                continue
            all_tables.append(table)
            problems.extend("%s: %s" % (path, f) for f in validate_schema(table))
            for key, row in table.items():
                if isinstance(row, dict) and isinstance(row.get("sim_entry"), list):
                    for sym in row["sim_entry"]:
                        if isinstance(sym, str):
                            self.extra_mutating.add(sym)
                            if not self.sim_entry_exists(sym):
                                problems.append("%s: %s sim_entry %s does not exist" % (path, key, sym))
            resolver = lambda e, info=info: self.resolve_expr(e, info)
            try:
                route_entries = info.routes_entries(resolver)
            except ValueError as err:
                problems.append(str(err))
                route_entries = {}
            routes = set(route_entries)
            if meta["kind"] == "surface":
                expected = set(meta["manifest"].get("keys", [])) | routes
                problems.extend(self._coverage_faults(path, table, expected, set()))
                for key, row in table.items():
                    if isinstance(row, dict) and row.get("category") == "read_only":
                        roots = self.read_only_roots_for_key(info, key, meta["manifest"])
                        if roots:
                            bad = self.trace(roots)
                            if bad:
                                problems.append("%s: read_only %s reaches %s"
                                                % (path, key, ", ".join(sorted(bad))))
            else:
                required, faults = self._door_required(path, info, table, route_entries)
                problems.extend(faults)
                required |= info.press_keys(resolver, resolver)
                required |= set(self.extra_keys.get(path, []))
                problems.extend(self._coverage_faults(path, table, required, set()))
                for key, row in table.items():
                    if isinstance(row, dict) and row.get("category") == "read_only":
                        roots = self.read_only_roots_for_key(info, key,
                                                             {"handlers": {}})
                        if roots:
                            bad = self.trace(roots)
                            if bad:
                                problems.append("%s: read_only %s reaches %s"
                                                % (path, key, ", ".join(sorted(bad))))
        for path, info in sorted(self.by_path.items()):
            if path in tracked:
                continue
            if not path.startswith(("scripts/ui/", "scripts/view/")):
                continue
            try:
                table = info.action_table()
            except ValueError as err:
                problems.append("%s: unparseable ACTION_AUTHORITY (%s)" % (path, err))
                continue
            if table is not None:
                if not isinstance(table, dict):
                    problems.append("%s: ACTION_AUTHORITY must be a Dictionary" % path)
                else:
                    problems.extend("%s: %s" % (path, f) for f in validate_schema(table))
                    for key, row in table.items():
                        if isinstance(row, dict) and isinstance(row.get("sim_entry"), list):
                            for sym in row["sim_entry"]:
                                if isinstance(sym, str) and not self.sim_entry_exists(sym):
                                    problems.append("%s: %s sim_entry %s does not exist"
                                                    % (path, key, sym))
            if re.search(r"^(?:static\s+)?(?:var|const)\s+ROUTES\b", info.src, re.M):
                problems.append("%s: untracked ROUTES table" % path)
            if self.surfaces.get("forwarders") and path in self.surfaces["forwarders"]:
                for fname in ("press", "click", "answer", "confirm"):
                    body = info.funcs.get(fname)
                    if not body:
                        continue
                    bad = sorted(sym for sym in self.calls_in(body, info)
                                 if sym in MUTATING_SYMBOLS or sym in self.extra_mutating)
                    if bad:
                        problems.append("%s: forwarder %s reaches %s"
                                        % (path, fname, ", ".join(bad)))
                continue
            for fname in ("press", "click", "answer", "confirm"):
                if re.search(r"^(?:static\s+)?func\s+%s\s*\(" % fname, info.src, re.M):
                    problems.append("%s: untracked top-level %s handler" % (path, fname))
        return problems

    def _door_required(self, path: str, info: FileInfo, table: dict,
                       route_entries: dict[str, str]) -> tuple[set[str], list[str]]:
        required: set[str] = set()
        faults: list[str] = []
        table_keys = {str(k) for k in table}
        route_keys = set(route_entries)
        for key, value in sorted(route_entries.items()):
            verbs = self.handled_verbs(info, value)
            compound = [k for k in table_keys
                        if k != key and k.startswith(key) and k not in route_keys]
            if key.endswith(":") and (verbs or compound):
                if key in table_keys:
                    required.add(key)
                tails: set[str] = set()
                for verb in verbs:
                    if verb.startswith(key):
                        tail = verb[len(key):]
                    elif ":" in verb:
                        continue
                    else:
                        tail = verb
                    if tail.endswith(":"):
                        tail = tail[:-1]
                    if tail:
                        tails.add(tail)
                if not tails:
                    faults.append("%s: multiplexed route %s handles no verbs" % (path, key))
                for tail in sorted(tails):
                    options = [key + tail, key + tail + ":"]
                    present = [opt for opt in options if opt in table_keys]
                    if not present:
                        faults.append("%s: missing ACTION_AUTHORITY entry for %s%s"
                                      % (path, key, tail))
                    elif len(present) > 1:
                        faults.append("%s: ambiguous ACTION_AUTHORITY entries for %s%s"
                                      % (path, key, tail))
                    else:
                        required.add(present[0])
            else:
                required.add(key)
        return required, faults

    @staticmethod
    def _coverage_faults(path: str, table: dict, required: set[str],
                         extra: set[str]) -> list[str]:
        problems: list[str] = []
        keys = {str(k) for k in table}
        for req in sorted(required | extra):
            if req not in keys:
                problems.append("%s: missing ACTION_AUTHORITY entry for %s" % (path, req))
        for key in sorted(keys):
            if key not in (required | extra):
                problems.append("%s: stale ACTION_AUTHORITY entry %s" % (path, key))
        return problems


def validate_schema(table: dict) -> list[str]:
    faults: list[str] = []
    for key, row in sorted(table.items()):
        if not isinstance(row, dict):
            faults.append("%s: entry must be a Dictionary" % key)
            continue
        for field in sorted(row):
            if field not in ("category", "scope", "sim_entry", "god_coupled"):
                faults.append("%s: unknown key %r" % (key, field))
        category = row.get("category")
        scope = row.get("scope")
        entries = row.get("sim_entry")
        if category not in VALID_CATEGORIES:
            faults.append("%s: invalid category %r" % (key, category))
        if scope not in VALID_SCOPES:
            faults.append("%s: invalid scope %r" % (key, scope))
        if not isinstance(entries, list):
            faults.append("%s: sim_entry must be an Array" % key)
            entries = []
        for item in entries:
            if not isinstance(item, str) or "." not in item or item.startswith("."):
                faults.append("%s: sim_entry %r is not Class.method" % (key, item))
        if category == "read_only":
            if scope != "none":
                faults.append("%s: read_only requires scope none" % key)
            if entries:
                faults.append("%s: read_only requires empty sim_entry" % key)
        elif category == "god":
            if scope == "none":
                faults.append("%s: god requires a non-none scope" % key)
            if not entries:
                faults.append("%s: god requires sim_entry" % key)
        elif category == "manager":
            if scope not in ENTITY_SCOPES:
                faults.append("%s: manager requires an entity scope" % key)
            if not entries:
                faults.append("%s: manager requires sim_entry" % key)
        elif category == "all":
            if scope not in ("world", "fixture_side"):
                faults.append("%s: all requires world or fixture_side scope" % key)
            if not entries:
                faults.append("%s: all requires sim_entry" % key)
        coupled = row.get("god_coupled", False)
        if not isinstance(coupled, bool):
            faults.append("%s: god_coupled must be a bool" % key)
        elif coupled and category != "manager":
            faults.append("%s: god_coupled is only valid on manager" % key)
    return faults


def load_files(root: Path) -> dict[str, FileInfo]:
    files: dict[str, FileInfo] = {}
    for base in ("scripts", "ui", "autoload"):
        directory = root / base
        if not directory.exists():
            continue
        for path in sorted(directory.rglob("*.gd")):
            rel = path.relative_to(root).as_posix()
            files[rel] = FileInfo(rel, path.read_text(encoding="utf-8"))
    return files


def load_checker(root: Path, files: dict[str, FileInfo] | None = None) -> Checker:
    if files is None:
        files = load_files(root)
    doors = json.loads((root / DOORS_PATH).read_text(encoding="utf-8"))["doors"]
    surfaces = json.loads((root / SURFACES_PATH).read_text(encoding="utf-8"))
    return Checker(files, doors, surfaces)


def self_test() -> list[str]:
    problems: list[str] = []
    base = {
        "scripts/sim/market/market_deals.gd": (
            'class_name MarketDeals\nextends RefCounted\n\n'
            'static func force(id: String) -> void:\n\tpass\n'),
        "scripts/ui/door_one.gd": (
            'class_name DoorOne\nextends RefCounted\n\n'
            'const ACTION_AUTHORITY := {\n'
            '\t"log:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},\n'
            '\t"force:": {"category": "god", "scope": "world", "sim_entry": ["MarketDeals.force"], "god_coupled": false},\n'
            '}\n\n'
            'static var ROUTES := {\n'
            '\t"log:": func(_s: Object, rest: String) -> bool: return true,\n'
            '\t"force:": func(_s: Object, _r: String) -> bool: return true,\n'
            '}\n\n'
            'static func press(_s: Object, id: String) -> bool:\n'
            '\treturn DoorRoutes.press(ROUTES, _s, id)\n'),
        "scripts/ui/surface_one.gd": (
            'class_name SurfaceOne\nextends RefCounted\n\n'
            'const ACTION_AUTHORITY := {\n'
            '\t"tap": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},\n'
            '}\n\nfunc press(_s: Object, id: String) -> bool:\n\tif id == "tap":\n\t\treturn true\n\treturn false\n'),
        "scripts/ui/forwarder_one.gd": (
            'class_name ForwarderOne\nextends RefCounted\n\n'
            'func press(screen: Object, id: String) -> bool:\n\treturn DoorOne.press(screen, id)\n'),
        "scripts/ui/helper.gd": (
            'class_name Helper\nextends RefCounted\n\nstatic func pure() -> void:\n\tpass\n'),
    }
    doors = [{"path": "scripts/ui/door_one.gd", "class_name": "DoorOne", "router": ""}]
    surfaces = {"surfaces": [{"path": "scripts/ui/surface_one.gd", "keys": ["tap"]}],
                "forwarders": ["scripts/ui/forwarder_one.gd"]}

    def check(extra: dict[str, str] | None = None, extra_doors=None):
        texts = dict(base)
        if extra:
            texts.update(extra)
        files = {p: FileInfo(p, t) for p, t in texts.items()}
        return Checker(files, doors + (extra_doors or []), surfaces).check()

    def door_only(path: str, text: str, extra: dict[str, str] | None = None):
        texts = {path: text}
        if extra:
            texts.update(extra)
        files = {p: FileInfo(p, t) for p, t in texts.items()}
        return Checker(files, [{"path": path}],
                       {"surfaces": [], "forwarders": []}).check()

    clean = check()
    if clean:
        problems.append("self-test: clean fixture reported: %s" % clean)

    bad_schema = {"x": {"category": "god", "scope": "none", "sim_entry": [], "god_coupled": True}}
    if not validate_schema(bad_schema):
        problems.append("self-test: invalid schema accepted")

    missing = check({"scripts/ui/door_one.gd": base["scripts/ui/door_one.gd"].replace(
        '\t"force:": {"category": "god", "scope": "world", "sim_entry": ["MarketDeals.force"], "god_coupled": false},\n', "")})
    if not any("missing ACTION_AUTHORITY entry for force:" in p for p in missing):
        problems.append("self-test: missing coverage not caught: %s" % missing)

    stale = check({"scripts/ui/door_one.gd": base["scripts/ui/door_one.gd"].replace(
        '\t"force:": {"category": "god"',
        '\t"extra": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},\n\t"force:": {"category": "god"')})
    if not any("stale" in p for p in stale):
        problems.append("self-test: stale entry not caught")

    mut = check({"scripts/ui/door_one.gd": base["scripts/ui/door_one.gd"].replace(
        "func(_s: Object, rest: String) -> bool: return true,",
        "func(_s: Object, rest: String) -> bool:\n\t\tMarketDeals.force(rest)\n\t\treturn true,")})
    if not any("read_only log: reaches MarketDeals.force" in p for p in mut):
        problems.append("self-test: read_only mutation not caught: %s" % mut)

    sim = check({"scripts/ui/badentry.gd": (
        'class_name BadEntry\nextends RefCounted\n\n'
        'const ACTION_AUTHORITY := {\n'
        '\t"go": {"category": "god", "scope": "world", "sim_entry": ["MarketDeals.nope"], "god_coupled": false},\n'
        '}\n')})
    if not any("does not exist" in p for p in sim):
        problems.append("self-test: missing sim_entry symbol not caught")

    rogue = check({"scripts/ui/rogue.gd": (
        'class_name Rogue\nextends RefCounted\n\nfunc press(_s: Object, id: String) -> bool:\n\treturn true\n')})
    if not any("untracked top-level press" in p for p in rogue):
        problems.append("self-test: untracked handler not caught")

    prefix = check({"scripts/ui/door_two.gd": (
        'class_name DoorTwo\nextends RefCounted\n\n'
        'const ACTION_AUTHORITY := {\n'
        '\t"log:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},\n'
        '}\n\nstatic var ROUTES := {"log:": func(_s: Object, _r: String) -> bool: return true}\n')},
        [{"path": "scripts/ui/door_two.gd"}])
    if prefix:
        problems.append("self-test: prefix expansion rejected: %s" % prefix)

    base_sim = {
        "scripts/sim/market/market_deals.gd": base["scripts/sim/market/market_deals.gd"],
        "scripts/sim/base_actor.gd": (
            'class_name BaseActor\nextends RefCounted\n\n'
            'static func adopt(_id: String) -> void:\n\tpass\n'),
        "scripts/sim/sub_actor.gd": (
            'class_name SubActor\nextends "res://scripts/sim/base_actor.gd"\n'),
    }
    allow_door = (
        'class_name AllowDoor\nextends RefCounted\n\n'
        'const ACTION_AUTHORITY := {\n'
        '\t"log": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},\n'
        '\t"all:go": {"category": "all", "scope": "world", "sim_entry": ["MarketDeals.force"], "god_coupled": false},\n'
        '\t"god:force:": {"category": "god", "scope": "world", "sim_entry": ["SubActor.adopt"], "god_coupled": false},\n'
        '\t"god:block:": {"category": "manager", "scope": "club", "sim_entry": ["MarketDeals.force"], "god_coupled": true},\n'
        '}\n\n'
        'static var ROUTES := {\n'
        '\t"log": func(_s: Object, _r: String) -> bool:\n'
        '\t\tPrefs.save_settings()\n'
        '\t\tLeagueSave.put_meta("k", "v")\n'
        '\t\tLeagueInterest.set_watched("w")\n'
        '\t\treturn true,\n'
        '\t"all:go": func(_s: Object, _r: String) -> bool: return true,\n'
        '\t"god:": func(s: Object, rest: String) -> bool:\n'
        '\t\treturn handle(s, rest),\n'
        '}\n\n'
        'static func handle(_s: Object, rest: String) -> bool:\n'
        '\tvar verb := rest.split(":")[0]\n'
        '\tmatch verb:\n'
        '\t\t"force":\n\t\t\treturn use()\n'
        '\t\t"block":\n\t\t\treturn use()\n'
        '\treturn false\n\n'
        'static func use() -> bool:\n\treturn true\n'
    )
    allow = door_only("scripts/ui/allow_door.gd", allow_door, base_sim)
    if allow:
        problems.append("self-test: compound/allowlist/inherited fixture reported: %s" % allow)

    inherited_missing = door_only(
        "scripts/ui/allow_door.gd",
        allow_door.replace('"SubActor.adopt"', '"SubActor.missing"'), base_sim)
    if not any("does not exist" in p for p in inherited_missing):
        problems.append("self-test: inherited sim_entry method not checked")

    verbs_removed = door_only(
        "scripts/ui/allow_door.gd",
        allow_door.replace('\t\t"force":\n\t\t\treturn use()\n', ""), base_sim)
    if not any("stale ACTION_AUTHORITY entry god:force:" in p for p in verbs_removed):
        problems.append("self-test: removed multiplexed verb not caught: %s" % verbs_removed)

    compound_missing = door_only(
        "scripts/ui/allow_door.gd",
        allow_door.replace(
            '\t"god:force:": {"category": "god", "scope": "world", "sim_entry": ["SubActor.adopt"], "god_coupled": false},\n',
            ""), base_sim)
    if not any("missing ACTION_AUTHORITY entry for god:force" in p for p in compound_missing):
        problems.append("self-test: missing compound verb key not caught: %s" % compound_missing)

    no_table = door_only("scripts/ui/no_table.gd", 'class_name NoTable\nextends RefCounted\n')
    if not any("missing const ACTION_AUTHORITY" in p for p in no_table):
        problems.append("self-test: missing table not caught")

    unknown = door_only("scripts/ui/bad_key.gd", (
        'class_name BadKey\nextends RefCounted\n\n'
        'const ACTION_AUTHORITY := {\n'
        '\t"tap": {"category": "read_only", "scope": "none", "sim_entry": [], "bogus": true},\n'
        '}\n\nstatic func press(_s: Object, id: String) -> bool:\n'
        '\tif id == "tap":\n\t\treturn true\n\treturn false\n'))
    if not any("unknown key" in p for p in unknown):
        problems.append("self-test: unknown key not caught: %s" % unknown)

    dup = door_only("scripts/ui/dup_key.gd", (
        'class_name DupKey\nextends RefCounted\n\n'
        'const ACTION_AUTHORITY := {\n'
        '\t"tap": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},\n'
        '\t"tap": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},\n'
        '}\n'))
    if not any("duplicate key" in p for p in dup):
        problems.append("self-test: duplicate key not caught: %s" % dup)

    ghost_class = check({"scripts/ui/badclass.gd": (
        'class_name BadClass\nextends RefCounted\n\n'
        'const ACTION_AUTHORITY := {\n'
        '\t"go": {"category": "god", "scope": "world", "sim_entry": ["GhostClass.go"], "god_coupled": false},\n'
        '}\n')})
    if not any("does not exist" in p for p in ghost_class):
        problems.append("self-test: missing sim_entry class not caught")

    helper_mut = check({"scripts/ui/door_one.gd": (
        base["scripts/ui/door_one.gd"].replace(
            "func(_s: Object, rest: String) -> bool: return true,",
            "func(_s: Object, rest: String) -> bool:\n\t\treturn danger(rest),") +
        '\n\nstatic func danger(_r: String) -> bool:\n\tMarketDeals.force("x")\n\treturn true\n')})
    if not any("read_only log: reaches MarketDeals.force" in p for p in helper_mut):
        problems.append("self-test: transitive helper mutation not caught: %s" % helper_mut)

    db_mut = check({"scripts/ui/door_one.gd": base["scripts/ui/door_one.gd"].replace(
        "func(_s: Object, rest: String) -> bool: return true,",
        "func(_s: Object, rest: String) -> bool:\n\t\tPLDatabase.execute(\"DELETE FROM x\")\n\t\treturn true,")})
    if not any("PLDatabase.execute" in p for p in db_mut):
        problems.append("self-test: PLDatabase.execute not caught: %s" % db_mut)

    rogue_routes = check({"scripts/ui/rogue_routes.gd": (
        'class_name RogueRoutes\nextends RefCounted\n\n'
        'static var ROUTES := {"go": func(_s: Object, _r: String) -> bool: return true}\n')})
    if not any("untracked ROUTES table" in p for p in rogue_routes):
        problems.append("self-test: untracked ROUTES not caught")

    return problems


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default=str(ROOT))
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        problems = self_test()
    else:
        problems = load_checker(Path(args.root)).check()
    for problem in problems:
        print(problem, file=sys.stderr)
    if problems:
        print("action-metadata: %d problem(s)" % len(problems), file=sys.stderr)
        return 1
    print("action-metadata: OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
