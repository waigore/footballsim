#!/usr/bin/env python3
"""Refresh the tier-1 suite duration baseline from tier-2 JUnit XML files.

The checked-in ``tools/ci/suite_durations.json`` holds per-suite durations in
seconds plus a conservative fallback (rounded 75th percentile, floored at 30
seconds) for unknown or newly added suites.
"""

from __future__ import annotations

import argparse
import json
import math
import re
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:  # Python < 3.11
    import tomli as tomllib  # type: ignore

ROOT = Path(__file__).resolve().parents[2]
DURATIONS_PATH = ROOT / "tools" / "ci" / "suite_durations.json"
FALLBACK_FLOOR_SECONDS = 30
TIER1_SUITE_MAX_SECONDS = 150
DURATION_PRECISION = 2

EXTENDS_RE = re.compile(r"^\s*extends\s+GdToolsTest(?:\s|$)", re.MULTILINE)
CLASS_NAME_RE = re.compile(r"^\s*class_name\s+([A-Za-z_][A-Za-z0-9_]*)", re.MULTILINE)


def _test_dirs(root: Path) -> list[str]:
    config = root / "gd-tools.toml"
    if config.is_file():
        try:
            data = tomllib.loads(config.read_text(encoding="utf-8"))
        except Exception:
            data = {}
        dirs = data.get("test", {}).get("test_dirs")
        if isinstance(dirs, list) and dirs:
            return [str(item) for item in dirs]
    return ["test", "tests"]


def suite_paths(root: Path = ROOT) -> dict[str, str]:
    """Return suite class/file name -> repo-relative path for gd-tools suites."""
    names: dict[str, str] = {}
    for test_dir in _test_dirs(root):
        directory = root / test_dir
        if directory.is_file() and directory.suffix == ".gd":
            candidates = [directory]
        elif directory.is_dir():
            candidates = sorted(directory.rglob("test_*.gd"))
        else:
            continue
        for path in candidates:
            if not path.name.startswith("test_") or path.suffix != ".gd":
                continue
            source = path.read_text(encoding="utf-8", errors="replace")
            if EXTENDS_RE.search(source) is None:
                continue
            match = CLASS_NAME_RE.search(source)
            name = match.group(1) if match else path.stem
            rel = path.relative_to(root).as_posix()
            if name in names and names[name] != rel:
                raise ValueError(f"duplicate suite name {name}: {names[name]} and {rel}")
            names[name] = rel
    return names


def parse_junit(path: Path) -> dict[str, float]:
    """Group JUnit testcase times by suite class name."""
    tree = ET.parse(path)
    totals: dict[str, float] = {}
    for case in tree.getroot().iter("testcase"):
        suite_name = (case.get("classname") or "").strip()
        if not suite_name:
            raise ValueError(f"{path}: testcase {case.get('name')!r} has no classname")
        duration = float(case.get("time") or 0.0)
        totals[suite_name] = totals.get(suite_name, 0.0) + duration
    return totals


def percentile_75(values: list[float]) -> float:
    if not values:
        return float(FALLBACK_FLOOR_SECONDS)
    ordered = sorted(values)
    rank = max(1, math.ceil(0.75 * len(ordered)))
    return ordered[min(rank, len(ordered)) - 1]


def compute_fallback(durations: list[float]) -> int:
    return max(FALLBACK_FLOOR_SECONDS, int(round(percentile_75(durations))))


def aggregate(xml_paths: list[Path], name_map: dict[str, str]) -> dict[str, float]:
    recorded: dict[str, float] = {}
    unknown: set[str] = set()
    for xml_path in xml_paths:
        for suite_name, total in parse_junit(xml_path).items():
            path = name_map.get(suite_name)
            if path is None:
                unknown.add(suite_name)
                continue
            value = max(recorded.get(path, 0.0), total)
            recorded[path] = round(value, DURATION_PRECISION)
    if unknown:
        raise ValueError(
            "unknown suite(s) in JUnit XML: " + ", ".join(sorted(unknown))
        )
    if not recorded:
        raise ValueError("no test suites found in the supplied JUnit XML")
    return recorded


def build_payload(recorded: dict[str, float]) -> dict:
    return {
        "version": 1,
        "fallback_seconds": compute_fallback(list(recorded.values())),
        "suites": {path: recorded[path] for path in sorted(recorded)},
    }


def write_payload(payload: dict, out: Path) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(payload, indent=2) + "\n"
    out.write_text(text, encoding="utf-8")


def load_durations(path: Path = DURATIONS_PATH) -> tuple[dict[str, float], float]:
    data = json.loads(path.read_text(encoding="utf-8"))
    suites = {str(key): float(value) for key, value in (data.get("suites") or {}).items()}
    fallback = float(data.get("fallback_seconds", FALLBACK_FLOOR_SECONDS))
    return suites, fallback


def check_file(path: Path = DURATIONS_PATH) -> list[str]:
    errors: list[str] = []
    if not path.is_file():
        return [f"{path}: missing suite duration baseline"]
    try:
        suites, fallback = load_durations(path)
    except (OSError, ValueError, KeyError, TypeError) as error:
        return [f"{path}: unreadable suite duration baseline ({error})"]
    if fallback < FALLBACK_FLOOR_SECONDS:
        errors.append(
            f"{path}: fallback {fallback:g}s is below {FALLBACK_FLOOR_SECONDS}s"
        )
    for suite, seconds in sorted(suites.items()):
        if seconds < 0:
            errors.append(f"{path}: {suite} duration {seconds:g}s is negative")
        elif seconds > TIER1_SUITE_MAX_SECONDS:
            errors.append(
                f"{path}: {suite} is {seconds:g}s (max {TIER1_SUITE_MAX_SECONDS}s); "
                "speed it up or split it"
            )
    return errors


def self_test() -> int:
    failures: list[str] = []
    with tempfile.TemporaryDirectory() as scratch:
        root = Path(scratch)
        tests = root / "tests"
        tests.mkdir()
        (tests / "test_alpha.gd").write_text(
            "extends GdToolsTest\n\nfunc test_a() -> void:\n\tpass\n",
            encoding="utf-8",
        )
        (tests / "test_classname.gd").write_text(
            "extends GdToolsTest\nclass_name NamedSuite\n",
            encoding="utf-8",
        )
        (tests / "test_gamma.gd").write_text(
            "extends GdToolsTest\n",
            encoding="utf-8",
        )
        (tests / "test_delta.gd").write_text(
            "extends GdToolsTest\n",
            encoding="utf-8",
        )
        xml_one = root / "one.xml"
        xml_one.write_text(
            "<testsuites><testsuite name='gd-tools-native'>"
            "<testcase classname='test_alpha' name='a' time='10.0'/>"
            "<testcase classname='test_alpha' name='b' time='20.0'/>"
            "<testcase classname='NamedSuite' name='a' time='40.0'/>"
            "</testsuite></testsuites>",
            encoding="utf-8",
        )
        xml_two = root / "two.xml"
        xml_two.write_text(
            "<testsuites><testsuite name='gd-tools-native'>"
            "<testcase classname='test_gamma' name='a' time='60.0'/>"
            "<testcase classname='test_delta' name='a' time='45.0'/>"
            "<testcase classname='test_alpha' name='a' time='11.0'/>"
            "</testsuite></testsuites>",
            encoding="utf-8",
        )
        names = suite_paths(root)
        expected_map = {
            "test_alpha": "tests/test_alpha.gd",
            "NamedSuite": "tests/test_classname.gd",
            "test_gamma": "tests/test_gamma.gd",
            "test_delta": "tests/test_delta.gd",
        }
        if names != expected_map:
            failures.append(f"suite name map mismatch: {names}")
        recorded = aggregate([xml_one, xml_two], names)
        expected_durations = {
            "tests/test_alpha.gd": 30.0,
            "tests/test_classname.gd": 40.0,
            "tests/test_gamma.gd": 60.0,
            "tests/test_delta.gd": 45.0,
        }
        if recorded != expected_durations:
            failures.append(f"aggregate mismatch: {recorded}")
        payload = build_payload(recorded)
        if payload["fallback_seconds"] != 45:
            failures.append(f"p75 fallback {payload['fallback_seconds']} != 45")
        if list(payload["suites"]) != sorted(expected_durations):
            failures.append("suite keys are not sorted")
        out = root / "durations.json"
        write_payload(payload, out)
        first_text = out.read_text(encoding="utf-8")
        write_payload(build_payload(recorded), out)
        if out.read_text(encoding="utf-8") != first_text:
            failures.append("writing the baseline twice is not deterministic")
        suites, fallback = load_durations(out)
        if suites != expected_durations or fallback != 45.0:
            failures.append("load_durations round-trip mismatch")
        try:
            aggregate([root / "unknown.xml"], names)
            failures.append("unknown.xml unexpectedly parsed")
        except FileNotFoundError:
            pass
        unknown = root / "unknown.xml"
        unknown.write_text(
            "<testsuites><testsuite name='x'>"
            "<testcase classname='test_missing' name='a' time='1.0'/>"
            "</testsuite></testsuites>",
            encoding="utf-8",
        )
        try:
            aggregate([unknown], names)
            failures.append("an unknown suite classname must fail")
        except ValueError:
            pass
        small = build_payload({"tests/test_alpha.gd": 2.0})
        if small["fallback_seconds"] != FALLBACK_FLOOR_SECONDS:
            failures.append("fallback must be floored at 30 seconds")
        slow = root / "slow.json"
        write_payload({"version": 1, "fallback_seconds": 40,
                       "suites": {"tests/test_slow.gd": 151.0}}, slow)
        if not check_file(slow):
            failures.append("a recorded suite over 150s must fail the ceiling check")
        if check_file(out):
            failures.append("a valid baseline failed the ceiling check")
    if DURATIONS_PATH.is_file():
        for error in check_file(DURATIONS_PATH):
            failures.append(error)
    if failures:
        print("suite duration self-test failed:", file=sys.stderr)
        for line in failures:
            print(f"  {line}", file=sys.stderr)
        return 1
    print("suite duration self-test OK (JUnit parse, p75 fallback, ceiling).")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--xml", action="append", default=[], help="JUnit XML file")
    parser.add_argument("--xml-dir", default="", help="Directory of JUnit XML files")
    parser.add_argument("--out", default=str(DURATIONS_PATH))
    parser.add_argument("--root", default=str(ROOT))
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    if args.check:
        errors = check_file(Path(args.out))
        if errors:
            for line in errors:
                print(f"FAIL {line}", file=sys.stderr)
            return 1
        print("suite durations within the 150s tier-1 ceiling")
        return 0
    xml_paths = [Path(item) for item in args.xml]
    if args.xml_dir:
        xml_paths.extend(sorted(Path(args.xml_dir).glob("*.xml")))
    if not xml_paths:
        print("provide at least one --xml or --xml-dir", file=sys.stderr)
        return 2
    root = Path(args.root)
    try:
        recorded = aggregate(xml_paths, suite_paths(root))
    except (OSError, ValueError, ET.ParseError) as error:
        print(f"FAIL {error}", file=sys.stderr)
        return 1
    payload = build_payload(recorded)
    out = Path(args.out)
    write_payload(payload, out)
    errors = check_file(out)
    if errors:
        for line in errors:
            print(f"FAIL {line}", file=sys.stderr)
        return 1
    print(
        f"wrote {len(payload['suites'])} suite durations "
        f"(fallback {payload['fallback_seconds']}s) to {out}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
