#!/usr/bin/env python3
"""Run the Tier C Alloy model and prove every broken variant is caught.

The main model must have no counterexample at its stated scope and its facts
must be satisfiable. Each broken variant must produce a counterexample; a
variant that yields none fails the job.

Usage:
    python tools/formal/alloy_check.py --model tools/formal/market/model.als \\
        --broken-from data/market_plants.json

Defaults: jar at .gd-tools/alloy.jar (or ALLOY_JAR); Java 21 via JAVA_BIN /
/opt/homebrew/opt/openjdk@21/bin/java / PATH. Refresh the jar with
tools/formal/setup_alloy.sh.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TIMEOUT_S = 600
BROKEN_DIR = ROOT / "tools" / "formal" / "market" / "broken"
DEFAULT_JAR = ROOT / ".gd-tools" / "alloy.jar"
HOMEBREW_JAVA_21 = Path("/opt/homebrew/opt/openjdk@21/bin/java")


def _broken_dir(model: Path | None) -> Path:
    """The broken/ folder beside a model; market's when no model is given."""
    if model is not None:
        candidate = model.parent / "broken"
        if candidate.is_dir():
            return candidate
    return BROKEN_DIR


def broken_from_corpus(path: Path, model: Path | None = None) -> list[str]:
    try:
        document = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise SystemExit(f"{path}: the plant corpus is missing")
    except json.JSONDecodeError as error:
        raise SystemExit(f"{path}: not valid JSON ({error})")
    out: list[str] = []
    seen: set[str] = set()
    broken_dir = _broken_dir(model)
    plants = document.get("plants", []) if isinstance(document, dict) else []
    for plant in plants:
        alloy = plant.get("alloy") if isinstance(plant, dict) else None
        stem = str(alloy.get("broken", "")) if isinstance(alloy, dict) else ""
        if not stem or stem in seen:
            continue
        seen.add(stem)
        variant = broken_dir / f"{stem}.als"
        if not variant.is_file():
            raise SystemExit(f"{path}: {stem} names no {variant}")
        out.append(f"{stem}={variant}")
    return out


def _java() -> str:
    override = os.environ.get("JAVA_BIN")
    if override:
        return override
    if HOMEBREW_JAVA_21.is_file():
        return str(HOMEBREW_JAVA_21)
    return "java"


def _default_jar() -> Path | None:
    override = os.environ.get("ALLOY_JAR")
    if override:
        return Path(override)
    if DEFAULT_JAR.is_file():
        return DEFAULT_JAR
    return None


def _solve(jar: Path, model: Path, command: str | None = None) -> tuple[int, list, str]:
    call = [
        _java(), "-Djava.awt.headless=true", "-jar", str(jar), "exec",
        "-q", "-t", "json", "-o", "-",
    ]
    if command is not None:
        call.extend(["-c", command])
    call.append(str(model))
    try:
        process = subprocess.run(call, cwd=ROOT, text=True, capture_output=True,
                                 timeout=TIMEOUT_S)
    except FileNotFoundError:
        return 1, [], f"java not found ({_java()})"
    except subprocess.TimeoutExpired:
        return 1, [], f"alloy timed out after {TIMEOUT_S}s"
    if process.returncode != 0:
        return process.returncode, [], process.stderr.strip()
    text = process.stdout.strip()
    if not text:
        return 0, [], ""
    try:
        payload = json.loads(text)
    except json.JSONDecodeError as error:
        return 1, [], f"alloy printed no JSON ({error})"
    return 0, payload.get("instances") or [], ""


def _fail(problems: list[str], payload: dict, fail_file: Path | None) -> int:
    for problem in problems:
        print(f"FAIL alloy: {problem}", file=sys.stderr)
    if fail_file is not None:
        fail_file.parent.mkdir(parents=True, exist_ok=True)
        fail_file.write_text(json.dumps(payload | {"tier": "C", "ok": False}, indent=2),
                             encoding="utf-8")
    return 1


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--jar", type=Path, default=_default_jar())
    parser.add_argument("--model", type=Path, required=True)
    parser.add_argument("--broken", action="append", default=[],
                        help="name=path; each must produce a counterexample")
    parser.add_argument("--broken-from", type=Path, default=None,
                        help="a plant corpus whose alloy maps name the broken variants")
    parser.add_argument("--fail-file", type=Path, default=None)
    args = parser.parse_args(argv)
    if args.jar is None or not args.jar.exists():
        return _fail(
            ["the Alloy jar is missing (run tools/formal/setup_alloy.sh or set ALLOY_JAR)"],
            {"assert": "alloy"},
            args.fail_file,
        )
    if not args.model.exists():
        return _fail([f"{args.model} is missing"], {"assert": "model"}, args.fail_file)
    broken = list(args.broken)
    if args.broken_from is not None:
        broken.extend(broken_from_corpus(args.broken_from, args.model))

    problems: list[str] = []
    code, instances, detail = _solve(args.jar, args.model, "C_*")
    if code != 0:
        problems.append(f"model.als did not run: {detail}")
    elif instances:
        problems.append("model.als produced a counterexample")
    if problems:
        return _fail(problems, {"assert": "C_*", "detail": detail}, args.fail_file)

    code, instances, detail = _solve(args.jar, args.model, "sanity")
    if code != 0:
        problems.append(f"the sanity run did not run: {detail}")
    elif not instances:
        problems.append("the model facts are unsatisfiable (sanity found no instance)")
    if problems:
        return _fail(problems, {"assert": "sanity", "detail": detail}, args.fail_file)

    for spec in broken:
        if "=" not in spec:
            problems.append(f"malformed --broken {spec!r} (expected name=path)")
            continue
        name, raw_path = spec.split("=", 1)
        path = Path(raw_path)
        if not path.exists():
            problems.append(f"{name}: {path} is missing")
            continue
        code, instances, detail = _solve(args.jar, path)
        if code != 0:
            problems.append(f"{name}: did not run: {detail}")
        elif not instances:
            problems.append(f"{name}: produced no counterexample")
    if problems:
        return _fail(problems, {"assert": problems[0]}, args.fail_file)

    if args.fail_file is not None:
        args.fail_file.parent.mkdir(parents=True, exist_ok=True)
        args.fail_file.write_text(json.dumps({"tier": "C", "ok": True}), encoding="utf-8")
    print(f"alloy: model.als clean and satisfiable; {len(broken)} broken variant(s) caught")
    return 0


if __name__ == "__main__":
    sys.exit(main())
