#!/usr/bin/env python3
"""Refresh tools/ci/suite_durations.json from tier-2 JUnit XML results.

Tier-2 `tests-full` uploads `.gd-tools/results-<shard>.xml`; download those
artifacts and run this helper to rebuild the checked-in baseline:

    python tools/ci/update_suite_durations.py --xml-dir .gd-tools/tier2-xml

Rules:
- Each suite's recorded duration is the sum of its JUnit testcase times in one
  run, rounded to 1 decimal. When runs are combined, a suite whose test-method
  set matches the current test file keeps the fastest observed run; runs with a
  stale test set (moved or split tests) are ignored.
- Suites without a recorded entry use `fallback_seconds`, the rounded 75th
  percentile of recorded suites floored at 30 seconds.
- Output is deterministic: sorted keys, fixed indentation, trailing newline.
- A recorded suite over the tier-1 150s ceiling fails without writing.

Usage:
    python tools/ci/update_suite_durations.py --xml-dir DIR
    python tools/ci/update_suite_durations.py --xml results-1.xml results-2.xml
    python tools/ci/update_suite_durations.py --xml-dir DIR --ignore-unknown
    python tools/ci/update_suite_durations.py --xml-dir DIR --check
    python tools/ci/update_suite_durations.py --self-test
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

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "ci"))
import select_impacted_tests as impact  # noqa: E402

CLASS_NAME_RE = re.compile(
    r"^\s*class_name\s+([A-Za-z_][A-Za-z0-9_]*)", re.MULTILINE
)
TEST_FUNC_RE = re.compile(r"^\s*(?:static\s+)?func\s+(test_[A-Za-z0-9_]+)\s*\(", re.M)
BASELINE_VERSION = 1


class BaselineError(Exception):
    pass


def suite_map_for(root: Path = ROOT) -> dict[str, str]:
    mapping: dict[str, str] = {}
    tests_dir = root / "tests"
    if not tests_dir.is_dir():
        return mapping
    for path in sorted(tests_dir.glob("test_*.gd")):
        text = path.read_text(encoding="utf-8")
        match = CLASS_NAME_RE.search(text)
        name = match.group(1) if match else path.stem
        mapping[name] = path.relative_to(root).as_posix()
    return mapping


def expected_tests_for(root: Path = ROOT) -> dict[str, set[str]]:
    expected: dict[str, set[str]] = {}
    tests_dir = root / "tests"
    if not tests_dir.is_dir():
        return expected
    for path in sorted(tests_dir.glob("test_*.gd")):
        expected[path.relative_to(root).as_posix()] = set(
            TEST_FUNC_RE.findall(path.read_text(encoding="utf-8"))
        )
    return expected


def parse_xml(path: Path) -> dict[str, tuple[float, frozenset[str]]]:
    try:
        tree = ET.parse(path)
    except (OSError, ET.ParseError) as error:
        raise BaselineError(f"{path}: unreadable JUnit XML ({error})")
    totals: dict[str, float] = {}
    names: dict[str, set[str]] = {}
    for case in tree.getroot().iter("testcase"):
        classname = (case.get("classname") or "").strip()
        if not classname:
            continue
        raw = case.get("time") or "0"
        try:
            seconds = float(raw)
        except ValueError:
            raise BaselineError(f"{path}: invalid testcase time {raw!r}")
        if seconds < 0:
            raise BaselineError(f"{path}: negative testcase time {raw!r}")
        totals[classname] = totals.get(classname, 0.0) + seconds
        names.setdefault(classname, set()).add(str(case.get("name") or ""))
    return {
        classname: (total, frozenset(names[classname]))
        for classname, total in totals.items()
    }


def percentile(values: list[float], fraction: float = 0.75) -> float:
    ordered = sorted(values)
    if not ordered:
        raise BaselineError("no recorded suite durations")
    if len(ordered) == 1:
        return ordered[0]
    pos = (len(ordered) - 1) * fraction
    lo = math.floor(pos)
    hi = math.ceil(pos)
    if lo == hi:
        return ordered[lo]
    return ordered[lo] + (ordered[hi] - ordered[lo]) * (pos - lo)


def fallback_seconds(values: list[float]) -> int:
    rounded = int(math.floor(percentile(values, 0.75) + 0.5))
    return max(impact.MIN_FALLBACK_SECONDS, rounded)


def build_baseline(
    xml_paths: list[Path],
    suite_map: dict[str, str],
    expected: dict[str, set[str]] | None = None,
    ignore_unknown: bool = False,
) -> dict:
    if not xml_paths:
        raise BaselineError("no JUnit XML files given")
    observations: dict[str, list[tuple[frozenset[str], float]]] = {}
    unknown: list[str] = []
    for path in sorted(xml_paths, key=lambda item: item.as_posix()):
        parsed = parse_xml(path)
        for classname, (seconds, names) in parsed.items():
            suite = suite_map.get(classname)
            if suite is None:
                if not ignore_unknown:
                    unknown.append(f"{path.name}:{classname}")
                continue
            observations.setdefault(suite, []).append((names, seconds))
    if unknown:
        raise BaselineError(
            "unmapped suite classname(s) in JUnit XML: " + ", ".join(sorted(unknown)[:10])
        )
    if not observations:
        raise BaselineError("no testcase timings found in the JUnit XML files")
    merged: dict[str, float] = {}
    for suite, observed in sorted(observations.items()):
        wanted = expected.get(suite) if expected is not None else None
        matching = (
            [item for item in observed if item[0] == frozenset(wanted)]
            if wanted is not None
            else []
        )
        if not matching:
            matching = observed
        most_tests = max(len(item[0]) for item in matching)
        candidates = [item[1] for item in matching if len(item[0]) == most_tests]
        merged[suite] = min(candidates)
    suites = {
        suite: max(round(seconds, 1), 0.1)
        for suite, seconds in sorted(merged.items())
    }
    fallback = fallback_seconds(list(suites.values()))
    return {
        "version": BASELINE_VERSION,
        "generated_from": "tier-2 JUnit XML results",
        "fallback_seconds": fallback,
        "suites": suites,
    }


def render_baseline(baseline: dict) -> str:
    return json.dumps(baseline, indent=2, sort_keys=True) + "\n"


def ceiling_offenders(suites: dict[str, float]) -> list[str]:
    limit = impact.TIER1_SUITE_MAX_SECONDS
    return sorted(
        f"{suite} ({seconds:g}s)"
        for suite, seconds in suites.items()
        if seconds > limit
    )


def _write_xml(path: Path, rows: list[tuple[str, float]]) -> None:
    root = ET.Element("testsuites")
    suite = ET.SubElement(root, "testsuite", name="gd-tools-native")
    for index, (classname, seconds) in enumerate(rows):
        ET.SubElement(
            suite,
            "testcase",
            classname=classname,
            name=f"{classname}_case_{index}",
            time=f"{seconds:.6f}",
        )
    ET.ElementTree(root).write(path, encoding="utf-8", xml_declaration=True)


def self_test() -> int:
    problems: list[str] = []
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        one = root / "results-1.xml"
        two = root / "results-2.xml"
        _write_xml(one, [("test_a", 10.0), ("test_a", 15.0), ("test_b", 5.0)])
        _write_xml(two, [("test_a", 20.0), ("test_b", 20.0)])
        mapping = {"test_a": "tests/test_a.gd", "test_b": "tests/test_b.gd"}
        first = build_baseline([two, one], mapping)
        second = build_baseline([one, two], mapping)
        if render_baseline(first) != render_baseline(second):
            problems.append("refresh must be deterministic regardless of XML order")
        suites = first.get("suites", {})
        if suites.get("tests/test_a.gd") != 25.0 or suites.get("tests/test_b.gd") != 5.0:
            problems.append(f"per-suite duration selection wrong: {suites}")
        expected = {
            "tests/test_a.gd": {"test_a_case_0"},
            "tests/test_b.gd": {"test_b_case_0"},
        }
        filtered = build_baseline([two, one], mapping, expected)
        if filtered["suites"].get("tests/test_a.gd") != 20.0:
            problems.append("current test-method set must beat a stale observation")
        if first.get("fallback_seconds") != 30:
            problems.append(
                f"P75 fallback should round to the 30s floor, got {first.get('fallback_seconds')}"
            )
        if list(suites) != sorted(suites):
            problems.append("suite keys must be sorted")
        small = root / "small.xml"
        _write_xml(small, [("test_a", 1.0), ("test_b", 2.0)])
        small_baseline = build_baseline([small], mapping)
        if small_baseline.get("fallback_seconds") != 30:
            problems.append("fallback must floor at 30 seconds for tiny suites")
        many = root / "many.xml"
        many_rows = [
            (f"test_{value}", float(value)) for value in range(10, 90, 10)
        ]
        _write_xml(many, many_rows)
        many_map = {
            f"test_{value}": f"tests/test_{value}.gd"
            for value in range(10, 90, 10)
        }
        many_baseline = build_baseline([many], many_map)
        if many_baseline.get("fallback_seconds") != 63:
            problems.append(
                f"rounded P75 of 10..80 should be 63, got {many_baseline.get('fallback_seconds')}"
            )
        if ceiling_offenders({"tests/test_big.gd": 151.0}) == []:
            problems.append("ceiling check must flag a suite over 150s")
        if ceiling_offenders({"tests/test_ok.gd": 150.0}) != []:
            problems.append("ceiling check must allow a suite exactly at 150s")
        unknown = root / "unknown.xml"
        _write_xml(unknown, [("test_unknown", 5.0)])
        try:
            build_baseline([unknown], mapping)
        except BaselineError:
            pass
        else:
            problems.append("unknown classname must fail closed")
        bad = root / "bad.xml"
        bad.write_text("<testsuites><testsuite>", encoding="utf-8")
        try:
            build_baseline([bad], mapping)
        except BaselineError:
            pass
        else:
            problems.append("malformed XML must fail closed")
    if problems:
        print("suite durations self-test failed:", file=sys.stderr)
        for line in problems:
            print(f"  {line}", file=sys.stderr)
        return 1
    print("self-test: suite duration refresh deterministic, P75 fallback, ceiling OK")
    return 0


def _collect_xml(args_xml: list[Path], args_dirs: list[Path]) -> list[Path]:
    files: list[Path] = []
    for path in args_xml + args_dirs:
        if path.is_dir():
            files.extend(sorted(path.glob("*.xml")))
        elif path.is_file():
            files.append(path)
        else:
            raise BaselineError(f"{path}: no such XML file or directory")
    unique = sorted({path.resolve() for path in files}, key=lambda item: item.as_posix())
    if not unique:
        raise BaselineError("no JUnit XML files found")
    return unique


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--xml", nargs="*", type=Path, default=[])
    parser.add_argument("--xml-dir", nargs="*", type=Path, default=[])
    parser.add_argument("--output", type=Path, default=impact.SUITE_DURATIONS_PATH)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--ignore-unknown", action="store_true")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    try:
        xml_paths = _collect_xml(args.xml, args.xml_dir)
        baseline = build_baseline(
            xml_paths,
            suite_map_for(),
            expected_tests_for(),
            ignore_unknown=args.ignore_unknown,
        )
        offenders = ceiling_offenders(baseline["suites"])
        if offenders:
            raise BaselineError(
                f"{len(offenders)} suite(s) exceed {impact.TIER1_SUITE_MAX_SECONDS}s "
                "tier-1 ceiling; speed up or split them before refreshing: "
                + ", ".join(offenders[:10])
            )
        text = render_baseline(baseline)
        if args.check:
            existing = args.output.read_text(encoding="utf-8") if args.output.is_file() else ""
            if existing != text:
                print(f"{args.output}: out of date with the given XML files", file=sys.stderr)
                return 1
            print(f"{args.output}: matches {len(xml_paths)} JUnit XML file(s)")
            return 0
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(text, encoding="utf-8")
    except BaselineError as error:
        print(f"update-suite-durations: {error}", file=sys.stderr)
        return 1
    suites = baseline["suites"]
    print(
        f"updated {args.output}: {len(suites)} suites, fallback "
        f"{baseline['fallback_seconds']}s, max {max(suites.values()):.1f}s"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
