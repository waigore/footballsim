#!/usr/bin/env python3
"""Soft-wall watchdog for tier-1 test shards and the shard gate report.

Wraps `gd-tools test` so a hung shard fails as an explicit timeout (exit 124)
that names the suites still running instead of dying as a silent GitHub
Actions cancellation:

- `tests-shard` uses a 390s soft wall inside the 8-minute job limit.
- inline single-shard `tests` uses a 480s soft wall inside the 10-minute wall.
- On expiry the wrapper sends SIGTERM to gd-tools (which kills its in-flight
  Godot processes), waits up to 15 seconds, then SIGKILLs.
- It compares `.gd-tools/artifacts/<run_id>/native/suite-*.manifest.json`
  against `suite-*.result.json` to classify completed, in-flight, and
  unstarted suites, writes the shard status JSON, and exits 124.
- `--gate` reads downloaded `shard-status-<K>.json` files in the `tests` gate
  and reports which shard timed out and which suites were still running.

Usage:
    python tools/ci/run_test_shard.py --label 1/4 --watchdog-seconds 390 \
      --status-file .gd-tools/shard-status-1.json \
      --suites tests/test_a.gd tests/test_b.gd -- gd-tools test ...
    python tools/ci/run_test_shard.py --gate --shard-count 4 \
      --status-dir .gd-tools/shard-statuses --shard-result failure
    python tools/ci/run_test_shard.py --self-test
"""

from __future__ import annotations

import argparse
import json
import os
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SHARD_WATCHDOG_SECONDS = 390
INLINE_WATCHDOG_SECONDS = 480
SIGTERM_GRACE_SECONDS = 15
TIMEOUT_EXIT_CODE = 124
STATUS_VERSION = 1


def _read_json(path: Path) -> dict | None:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError, ValueError):
        return None
    return data if isinstance(data, dict) else None


def _normalize_suite(value: str) -> str:
    return value[len("res://"):] if value.startswith("res://") else value


def _run_dirs(artifacts_root: Path) -> dict[str, float]:
    if not artifacts_root.is_dir():
        return {}
    out: dict[str, float] = {}
    for child in artifacts_root.iterdir():
        if not child.is_dir() or child.is_symlink():
            continue
        if not ((child / ".gdtools-run").exists() or (child / "artifacts.json").exists()):
            continue
        try:
            out[child.name] = child.stat().st_mtime
        except OSError:
            break
    return out


def _pick_new_run_dir(
    artifacts_root: Path, before: dict[str, float]
) -> Path | None:
    after = _run_dirs(artifacts_root)
    fresh = [(stamp, name) for name, stamp in after.items() if name not in before]
    if not fresh:
        return None
    fresh.sort()
    return artifacts_root / fresh[-1][1]


def classify_run_dir(
    run_dir: Path | None, known_suites: list[str]
) -> dict:
    completed: list[str] = []
    in_flight: list[str] = []
    native = run_dir / "native" if run_dir is not None else None
    if native is not None and native.is_dir():
        for manifest in sorted(native.glob("suite-*.manifest.json")):
            index = manifest.name[len("suite-"):-len(".manifest.json")]
            data = _read_json(manifest)
            suite = ""
            if data is not None:
                entries = data.get("suites") or []
                if entries and isinstance(entries[0], dict):
                    suite = str(entries[0].get("path") or entries[0].get("name") or "")
            if not suite:
                suite = f"suite-{index}"
            suite = _normalize_suite(suite)
            result = native / f"suite-{index}.result.json"
            if result.is_file() and _read_json(result) is not None:
                completed.append(suite)
            else:
                in_flight.append(suite)
    known = [_normalize_suite(suite) for suite in known_suites]
    started = set(completed) | set(in_flight)
    unstarted = sorted(suite for suite in known if suite not in started)
    completed = sorted(completed)
    in_flight = sorted(in_flight)
    total = max(len(known), len(started))
    return {
        "total_suites": total,
        "completed": len(completed),
        "in_flight": len(in_flight),
        "unstarted": len(unstarted),
        "completed_suites": completed,
        "in_flight_suites": in_flight,
        "unstarted_suites": unstarted,
    }


def _send_sigterm(proc: subprocess.Popen) -> None:
    if proc.poll() is not None:
        return
    try:
        proc.send_signal(signal.SIGTERM)
    except (OSError, ProcessLookupError):
        pass


def _kill_group(proc: subprocess.Popen) -> None:
    if proc.poll() is not None:
        return
    try:
        if hasattr(os, "killpg"):
            os.killpg(proc.pid, signal.SIGKILL)
        else:
            proc.kill()
    except (OSError, ProcessLookupError):
        try:
            proc.kill()
        except OSError:
            pass


def _write_status(path: Path | None, payload: dict) -> None:
    if path is None:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def run_with_watchdog(
    command: list[str],
    *,
    watchdog_seconds: float,
    grace_seconds: float = SIGTERM_GRACE_SECONDS,
    project_root: Path = ROOT,
    suites: list[str] | None = None,
    label: str = "",
    status_file: Path | None = None,
) -> int:
    artifacts_root = project_root / ".gd-tools" / "artifacts"
    before = _run_dirs(artifacts_root)
    started = time.monotonic()
    proc = subprocess.Popen(command, cwd=project_root, start_new_session=True)
    timed_out = False
    try:
        proc.wait(timeout=watchdog_seconds)
    except subprocess.TimeoutExpired:
        timed_out = True
        _send_sigterm(proc)
        try:
            proc.wait(timeout=grace_seconds)
        except subprocess.TimeoutExpired:
            _kill_group(proc)
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                pass
    elapsed = time.monotonic() - started
    run_dir = _pick_new_run_dir(artifacts_root, before)
    classified = classify_run_dir(run_dir, suites or [])
    raw_code = proc.returncode
    if raw_code is None:
        raw_code = TIMEOUT_EXIT_CODE if timed_out else 1
    exit_code = TIMEOUT_EXIT_CODE if timed_out else (
        raw_code if raw_code >= 0 else 128 + abs(raw_code)
    )
    payload = {
        "version": STATUS_VERSION,
        "label": label,
        "timed_out": timed_out,
        "watchdog_seconds": watchdog_seconds,
        "grace_seconds": grace_seconds,
        "exit_code": exit_code,
        "elapsed_seconds": round(elapsed, 1),
        **classified,
    }
    _write_status(status_file, payload)
    if timed_out:
        names = ", ".join(classified["in_flight_suites"]) or "(none recorded)"
        print(
            f"::error::test shard {label or 'shard'} timed out after "
            f"{elapsed:.1f}s (soft watchdog {watchdog_seconds:g}s); "
            f"in-flight suites: {names}; "
            f"completed {classified['completed']}; "
            f"unstarted {classified['unstarted']}.",
            file=sys.stderr,
        )
    return exit_code


def report_gate(status_dir: Path, shard_count: int, shard_result: str) -> int:
    problems: list[str] = []
    timed_out: list[str] = []
    for shard in range(1, shard_count + 1):
        path = status_dir / f"shard-status-{shard}.json"
        if not path.is_file():
            problems.append(
                f"::error::test shard {shard}/{shard_count} has no status file "
                "(killed externally or cancelled); failing closed."
            )
            continue
        data = _read_json(path)
        if data is None:
            problems.append(
                f"::error::test shard {shard}/{shard_count} status file is unreadable; "
                "failing closed."
            )
            continue
        label = str(data.get("label") or f"{shard}/{shard_count}")
        if data.get("timed_out"):
            timed_out.append(label)
            names = ", ".join(str(item) for item in data.get("in_flight_suites") or [])
            problems.append(
                f"::error::test shard {label} timed out after "
                f"{data.get('watchdog_seconds', SHARD_WATCHDOG_SECONDS)}s: "
                f"in-flight suites: {names or '(none recorded)'}; "
                f"completed {data.get('completed', 0)}; "
                f"unstarted {data.get('unstarted', 0)}."
            )
        elif shard_result != "success":
            exit_code = data.get("exit_code")
            if exit_code in (None, 0):
                problems.append(
                    f"::error::test shard {label} has status timed_out=false and "
                    f"exit_code={exit_code} while tests-shard is {shard_result}."
                )
            else:
                problems.append(
                    f"::error::test shard {label} failed with exit code {exit_code}."
                )
    if shard_result != "success" and not timed_out:
        problems.append(f"::error::tests-shard failed ({shard_result}).")
    if problems:
        for line in problems:
            print(line, file=sys.stderr)
        return 1
    return 0


def self_test() -> int:
    problems: list[str] = []
    if SHARD_WATCHDOG_SECONDS != 390:
        problems.append("shard watchdog must be 390s inside the 8-minute job")
    if INLINE_WATCHDOG_SECONDS != 480:
        problems.append("inline watchdog must be 480s inside the 10-minute job")
    if SIGTERM_GRACE_SECONDS != 15:
        problems.append("SIGTERM grace must be 15s")
    if TIMEOUT_EXIT_CODE != 124:
        problems.append("timeout exit code must be 124")

    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        artifacts = root / ".gd-tools" / "artifacts" / "run1"
        native = artifacts / "native"
        native.mkdir(parents=True)
        (native / "suite-0000.manifest.json").write_text(
            json.dumps({"suites": [{"name": "test_a", "path": "res://tests/test_a.gd"}]}),
            encoding="utf-8",
        )
        (native / "suite-0001.manifest.json").write_text(
            json.dumps({"suites": [{"name": "test_b", "path": "res://tests/test_b.gd"}]}),
            encoding="utf-8",
        )
        (native / "suite-0000.result.json").write_text(
            json.dumps({"status": "passed", "tests": []}), encoding="utf-8"
        )
        classified = classify_run_dir(
            artifacts,
            ["tests/test_a.gd", "tests/test_b.gd", "tests/test_c.gd"],
        )
        if classified["completed_suites"] != ["tests/test_a.gd"]:
            problems.append(f"completed classification wrong: {classified}")
        if classified["in_flight_suites"] != ["tests/test_b.gd"]:
            problems.append(f"in-flight classification wrong: {classified}")
        if classified["unstarted_suites"] != ["tests/test_c.gd"]:
            problems.append(f"unstarted classification wrong: {classified}")
        if (classified["completed"], classified["in_flight"], classified["unstarted"]) != (1, 1, 1):
            problems.append(f"classification counts wrong: {classified}")

        status_path = root / "status-ok.json"
        code = run_with_watchdog(
            [sys.executable, "-c", "raise SystemExit(0)"],
            watchdog_seconds=5,
            project_root=root,
            suites=["tests/test_a.gd"],
            label="ok",
            status_file=status_path,
        )
        ok_payload = _read_json(status_path)
        if code != 0 or ok_payload is None or ok_payload.get("timed_out") is not False:
            problems.append(f"clean child should pass and write status: {code} {ok_payload}")

        fake_run = root / ".gd-tools" / "artifacts" / "fake-run"
        fake_native = fake_run / "native"
        child = (
            "import json, pathlib, time\n"
            f"run = pathlib.Path({str(fake_run)!r})\n"
            "native = run / 'native'\n"
            "native.mkdir(parents=True, exist_ok=True)\n"
            "(run / '.gdtools-run').write_text('', encoding='utf-8')\n"
            "for idx, suite in enumerate(('test_a', 'test_b')):\n"
            "    (native / f'suite-000{idx}.manifest.json').write_text("
            "json.dumps({'suites': [{'name': suite, 'path': f'res://tests/{suite}.gd'}]}), "
            "encoding='utf-8')\n"
            "(native / 'suite-0000.result.json').write_text("
            "json.dumps({'status': 'passed', 'tests': []}), encoding='utf-8')\n"
            "time.sleep(30)\n"
        )
        timeout_status = root / "status-timeout.json"
        result = subprocess.run(
            [
                sys.executable,
                str(Path(__file__).resolve()),
                "--watchdog-seconds",
                "0.5",
                "--grace-seconds",
                "1",
                "--project-root",
                str(root),
                "--label",
                "1/2",
                "--status-file",
                str(timeout_status),
                "--suites",
                "tests/test_a.gd",
                "tests/test_b.gd",
                "tests/test_c.gd",
                "--",
                sys.executable,
                "-c",
                child,
            ],
            capture_output=True,
            text=True,
            timeout=20,
        )
        timed_payload = _read_json(timeout_status)
        if result.returncode != TIMEOUT_EXIT_CODE:
            problems.append(f"timeout exit code {result.returncode} != 124")
        if timed_payload is None or timed_payload.get("timed_out") is not True:
            problems.append(f"timeout status missing timed_out: {timed_payload}")
        elif timed_payload.get("in_flight_suites") != ["tests/test_b.gd"]:
            problems.append(f"timeout in-flight suites wrong: {timed_payload}")
        elif timed_payload.get("completed") != 1 or timed_payload.get("unstarted") != 1:
            problems.append(f"timeout counts wrong: {timed_payload}")
        if "tests/test_b.gd" not in result.stderr:
            problems.append("timeout error must name the in-flight suite")
        if "completed 1" not in result.stderr or "unstarted 1" not in result.stderr:
            problems.append("timeout error must report completed and unstarted counts")

        gate_dir = root / "gate"
        gate_dir.mkdir()
        (gate_dir / "shard-status-1.json").write_text(
            json.dumps(
                {
                    "label": "1/3",
                    "timed_out": True,
                    "watchdog_seconds": SHARD_WATCHDOG_SECONDS,
                    "in_flight_suites": ["tests/test_b.gd"],
                    "completed": 4,
                    "unstarted": 2,
                }
            ),
            encoding="utf-8",
        )
        (gate_dir / "shard-status-2.json").write_text(
            json.dumps({"label": "2/3", "timed_out": False, "exit_code": 2}),
            encoding="utf-8",
        )
        report = subprocess.run(
            [
                sys.executable,
                str(Path(__file__).resolve()),
                "--gate",
                "--status-dir",
                str(gate_dir),
                "--shard-count",
                "3",
                "--shard-result",
                "failure",
            ],
            capture_output=True,
            text=True,
            timeout=10,
        )
        if report.returncode != 1:
            problems.append("gate CLI must fail closed on a missing shard status")
        if "shard 1/3 timed out" not in report.stderr or "tests/test_b.gd" not in report.stderr:
            problems.append("gate report must name the timed-out shard and in-flight suite")
        if "shard 3/3 has no status file" not in report.stderr:
            problems.append("gate report must fail closed on a missing status file")

    if problems:
        print("shard watchdog self-test failed:", file=sys.stderr)
        for line in problems:
            print(f"  {line}", file=sys.stderr)
        return 1
    print("self-test: shard watchdog timeout, status JSON, and gate report OK")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--watchdog-seconds", type=float, default=SHARD_WATCHDOG_SECONDS)
    parser.add_argument("--grace-seconds", type=float, default=SIGTERM_GRACE_SECONDS)
    parser.add_argument("--project-root", type=Path, default=ROOT)
    parser.add_argument("--label", default="")
    parser.add_argument("--status-file", type=Path, default=None)
    parser.add_argument("--suites", nargs="*", default=[])
    parser.add_argument("--gate", action="store_true")
    parser.add_argument("--status-dir", type=Path, default=None)
    parser.add_argument("--shard-count", type=int, default=0)
    parser.add_argument("--shard-result", default="failure")
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    if args.gate:
        if args.status_dir is None or args.shard_count < 1:
            parser.error("--gate requires --status-dir and --shard-count")
        return report_gate(args.status_dir, args.shard_count, args.shard_result)
    command = list(args.command)
    if command and command[0] == "--":
        command = command[1:]
    if not command:
        parser.error("a command to run is required (use -- <command ...>)")
    return run_with_watchdog(
        command,
        watchdog_seconds=args.watchdog_seconds,
        grace_seconds=args.grace_seconds,
        project_root=args.project_root,
        suites=list(args.suites),
        label=args.label,
        status_file=args.status_file,
    )


if __name__ == "__main__":
    raise SystemExit(main())
