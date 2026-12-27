#!/usr/bin/env python3
"""Run a gd-tools test shard with a soft wall-clock watchdog.

When the watchdog expires the runner sends SIGTERM to gd-tools (letting it kill
its in-flight Godot processes cleanly), escalates to SIGKILL after a short
grace period, classifies completed/in-flight/unstarted suites from the native
run artifacts, writes a shard status JSON file, and exits 124.
"""

from __future__ import annotations

import argparse
import contextlib
import io
import json
import os
import re
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SHARD_WATCHDOG_SECONDS = 390
INLINE_WATCHDOG_SECONDS = 480
TERM_GRACE_SECONDS = 15
TIMEOUT_EXIT_CODE = 124
SUITE_ARG_RE = re.compile(r"^(?:res://)?tests/[^/]+\.gd$")
STATUS_FILE_RE = re.compile(r"shard-status-(\d+)\.json$")


def _suite_path(value: str) -> str:
    return value[len("res://") :] if value.startswith("res://") else value


def _run_dirs(artifacts_root: Path) -> set[str]:
    if not artifacts_root.is_dir():
        return set()
    return {
        entry.name
        for entry in artifacts_root.iterdir()
        if entry.is_dir() and not entry.name.startswith(".")
    }


def _current_run_dir(artifacts_root: Path, before: set[str]) -> Path | None:
    if not artifacts_root.is_dir():
        return None
    fresh: list[Path] = []
    for entry in artifacts_root.iterdir():
        if not entry.is_dir() or entry.name in before:
            continue
        marker = entry / ".gdtools-run"
        if marker.exists() or (entry / "artifacts.json").exists() or (entry / "native").is_dir():
            fresh.append(entry)
    if not fresh:
        return None
    fresh.sort(key=lambda path: path.stat().st_mtime, reverse=True)
    return fresh[0]


def _manifest_suite_paths(manifest_path: Path) -> list[str]:
    try:
        data = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return []
    paths: list[str] = []
    for suite in data.get("suites", []):
        raw = str(suite.get("path", ""))
        if raw:
            paths.append(_suite_path(raw))
    return paths


def classify_artifacts(
    artifacts_root: Path,
    before: set[str],
    expected_suites: list[str],
) -> dict:
    run_dir = _current_run_dir(artifacts_root, before)
    if run_dir is None:
        expected = sorted({_suite_path(item) for item in expected_suites})
        return {
            "run_id": None,
            "completed": [],
            "in_flight": [],
            "unstarted": expected,
        }
    native = run_dir / "native"
    manifests: dict[str, Path] = {}
    if native.is_dir():
        for path in sorted(native.glob("suite-*.manifest.json")):
            for suite in _manifest_suite_paths(path):
                manifests[suite] = path
    completed: list[str] = []
    in_flight: list[str] = []
    for suite, manifest_path in sorted(manifests.items()):
        result_path = manifest_path.with_name(
            manifest_path.name[: -len(".manifest.json")] + ".result.json"
        )
        if result_path.is_file():
            completed.append(suite)
        else:
            in_flight.append(suite)
    expected = list(expected_suites)
    if not expected:
        preflight = run_dir / "preflight" / "preflight.manifest.json"
        if preflight.is_file():
            expected = _manifest_suite_paths(preflight)
    expected_set = {_suite_path(item) for item in expected}
    known = set(completed) | set(in_flight)
    unstarted = sorted(expected_set - known)
    return {
        "run_id": run_dir.name,
        "completed": sorted(completed),
        "in_flight": sorted(in_flight),
        "unstarted": unstarted,
    }


def _terminate_child(proc: subprocess.Popen, grace: float) -> None:
    if proc.poll() is not None:
        return
    try:
        proc.terminate()
    except ProcessLookupError:
        return
    try:
        proc.wait(timeout=grace)
        return
    except subprocess.TimeoutExpired:
        pass
    try:
        os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
    except ProcessLookupError:
        pass
    with contextlib.suppress(subprocess.TimeoutExpired):
        proc.wait(timeout=5)


def expected_suites_from_command(command: list[str]) -> list[str]:
    return [item for item in command if SUITE_ARG_RE.match(item)]


def run_shard(
    command: list[str],
    *,
    artifacts_root: Path,
    status_path: Path | None,
    watchdog: float,
    grace: float = TERM_GRACE_SECONDS,
    shard_label: str = "",
) -> int:
    before = _run_dirs(artifacts_root)
    started = time.monotonic()
    timed_out = False
    returncode = 1
    proc = subprocess.Popen(command, start_new_session=True)
    try:
        returncode = proc.wait(timeout=watchdog)
    except subprocess.TimeoutExpired:
        timed_out = True
        _terminate_child(proc, grace)
        returncode = TIMEOUT_EXIT_CODE
    elapsed = time.monotonic() - started
    expected = expected_suites_from_command(command)
    state = classify_artifacts(artifacts_root, before, expected)
    completed = state["completed"]
    in_flight = state["in_flight"]
    unstarted = state["unstarted"]
    if timed_out:
        detail = (
            f"test shard timed out after {watchdog:g}s: "
            f"completed {len(completed)}, in-flight {len(in_flight)}, "
            f"unstarted {len(unstarted)}"
        )
        if in_flight:
            detail += "; in-flight suites: " + ", ".join(in_flight)
        print(detail, file=sys.stderr)
    status = "timeout" if timed_out else ("passed" if returncode == 0 else "failed")
    payload = {
        "status": status,
        "shard": shard_label,
        "watchdog_seconds": watchdog,
        "elapsed_seconds": round(elapsed, 1),
        "exit_code": returncode,
        "timed_out": timed_out,
        "completed": len(completed),
        "in_flight": len(in_flight),
        "unstarted": len(unstarted),
        "in_flight_suites": in_flight,
        "completed_suites": completed,
        "unstarted_suites": unstarted,
        "run_id": state["run_id"],
    }
    if status_path is not None:
        status_path.parent.mkdir(parents=True, exist_ok=True)
        status_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    return TIMEOUT_EXIT_CODE if timed_out else returncode


def gate_report(status_dir: Path, shards: int) -> int:
    found: dict[int, dict] = {}
    paths: list[Path] = []
    if status_dir.is_dir():
        paths.extend(sorted(status_dir.glob("shard-status-*.json")))
        for path in sorted(status_dir.rglob("shard-status-*.json")):
            if path not in paths:
                paths.append(path)
    for path in paths:
        match = STATUS_FILE_RE.search(path.name)
        if match is None:
            continue
        try:
            found[int(match.group(1))] = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
    failed = False
    for index in range(1, max(1, shards) + 1):
        label = f"{index}/{shards}"
        data = found.get(index)
        if data is None:
            print(
                f"shard {label} has no status file (killed externally); failing closed",
                file=sys.stderr,
            )
            failed = True
            continue
        status = str(data.get("status", "failed"))
        counts = (
            f"completed {int(data.get('completed', 0))}, "
            f"in-flight {int(data.get('in_flight', 0))}, "
            f"unstarted {int(data.get('unstarted', 0))}"
        )
        if status == "timeout" or bool(data.get("timed_out", False)):
            message = (
                f"shard {label} timed out after "
                f"{int(data.get('watchdog_seconds', 0))}s: {counts}"
            )
            in_flight = data.get("in_flight_suites") or []
            if in_flight:
                message += "; in-flight suites: " + ", ".join(str(s) for s in in_flight)
            print(message, file=sys.stderr)
            failed = True
        elif status != "passed":
            print(
                f"shard {label} failed (exit code {data.get('exit_code')}): {counts}",
                file=sys.stderr,
            )
            failed = True
        else:
            print(f"shard {label} passed: {counts}")
    return 1 if failed else 0


def self_test() -> int:
    failures: list[str] = []
    with tempfile.TemporaryDirectory() as scratch:
        root = Path(scratch)
        fake = root / "fake_gd_tools.py"
        fake.write_text(
            "import json, os, signal, sys, time\n"
            "from pathlib import Path\n"
            "artifacts = Path(os.environ['FAKE_ARTIFACTS'])\n"
            "mode = os.environ.get('FAKE_MODE', 'run')\n"
            "run_id = 'run123'\n"
            "run = artifacts / run_id\n"
            "native = run / 'native'\n"
            "native.mkdir(parents=True, exist_ok=True)\n"
            "(run / '.gdtools-run').write_text('', encoding='utf-8')\n"
            "suites = [arg for arg in sys.argv[1:] if arg.endswith('.gd')]\n"
            "if mode == 'timeout':\n"
            "    for index, suite in enumerate(suites[:2]):\n"
            "        manifest = native / f'suite-{index:04d}.manifest.json'\n"
            "        manifest.write_text(json.dumps({'suites': [{'path': 'res://' + suite}]}), encoding='utf-8')\n"
            "        if index == 0:\n"
            "            result = native / f'suite-{index:04d}.result.json'\n"
            "            result.write_text('{}', encoding='utf-8')\n"
            "    time.sleep(30)\n"
            "elif mode == 'ignore_term':\n"
            "    signal.signal(signal.SIGTERM, signal.SIG_IGN)\n"
            "    time.sleep(30)\n"
            "else:\n"
            "    for index, suite in enumerate(suites):\n"
            "        manifest = native / f'suite-{index:04d}.manifest.json'\n"
            "        manifest.write_text(json.dumps({'suites': [{'path': 'res://' + suite}]}), encoding='utf-8')\n"
            "        result = native / f'suite-{index:04d}.result.json'\n"
            "        result.write_text('{}', encoding='utf-8')\n"
            "    sys.exit(int(os.environ.get('FAKE_EXIT', '0')))\n",
            encoding="utf-8",
        )
        suites = [
            "tests/test_done.gd",
            "tests/test_running.gd",
            "tests/test_never.gd",
        ]
        artifacts = root / "artifacts"
        status_path = root / ".gd-tools" / "shard-status-7.json"
        os.environ["FAKE_ARTIFACTS"] = str(artifacts)
        os.environ["FAKE_MODE"] = "timeout"
        try:
            stderr = io.StringIO()
            with contextlib.redirect_stderr(stderr):
                code = run_shard(
                    [sys.executable, str(fake), *suites],
                    artifacts_root=artifacts,
                    status_path=status_path,
                    watchdog=0.5,
                    grace=1.0,
                    shard_label="7/8",
                )
            if code != TIMEOUT_EXIT_CODE:
                failures.append(f"timeout exit code {code} != {TIMEOUT_EXIT_CODE}")
            message = stderr.getvalue()
            if "tests/test_running.gd" not in message:
                failures.append("timeout message does not name the in-flight suite")
            if "completed 1" not in message or "in-flight 1" not in message or "unstarted 1" not in message:
                failures.append(f"timeout message counts wrong: {message!r}")
            if not status_path.is_file():
                failures.append("timeout did not write shard status JSON")
            else:
                data = json.loads(status_path.read_text(encoding="utf-8"))
                if data.get("status") != "timeout" or data.get("timed_out") is not True:
                    failures.append(f"status JSON did not record a timeout: {data}")
                if data.get("in_flight_suites") != ["tests/test_running.gd"]:
                    failures.append(f"status JSON in-flight suites wrong: {data}")
                if (data.get("completed"), data.get("in_flight"), data.get("unstarted")) != (1, 1, 1):
                    failures.append(f"status JSON counts wrong: {data}")
            # Success path: every expected suite has a result file.
            artifacts_ok = root / "artifacts_ok"
            ok_status = root / "ok-status.json"
            os.environ["FAKE_ARTIFACTS"] = str(artifacts_ok)
            os.environ["FAKE_MODE"] = "run"
            os.environ["FAKE_EXIT"] = "0"
            ok_code = run_shard(
                [sys.executable, str(fake), suites[0], suites[1]],
                artifacts_root=artifacts_ok,
                status_path=ok_status,
                watchdog=5.0,
                grace=1.0,
                shard_label="1/1",
            )
            if ok_code != 0:
                failures.append(f"success exit code {ok_code} != 0")
            ok_data = json.loads(ok_status.read_text(encoding="utf-8"))
            if ok_data.get("status") != "passed" or ok_data.get("completed") != 2:
                failures.append(f"success status JSON wrong: {ok_data}")
            # Non-zero child exit still propagates.
            artifacts_fail = root / "artifacts_fail"
            fail_status = root / "fail-status.json"
            os.environ["FAKE_ARTIFACTS"] = str(artifacts_fail)
            os.environ["FAKE_EXIT"] = "1"
            fail_code = run_shard(
                [sys.executable, str(fake), suites[0]],
                artifacts_root=artifacts_fail,
                status_path=fail_status,
                watchdog=5.0,
                grace=1.0,
                shard_label="2/2",
            )
            if fail_code != 1:
                failures.append(f"failure exit code {fail_code} != 1")
            fail_data = json.loads(fail_status.read_text(encoding="utf-8"))
            if fail_data.get("status") != "failed":
                failures.append(f"failure status JSON wrong: {fail_data}")
            # Escalated SIGKILL after the grace period still exits 124.
            artifacts_kill = root / "artifacts_kill"
            kill_status = root / "kill-status.json"
            os.environ["FAKE_ARTIFACTS"] = str(artifacts_kill)
            os.environ["FAKE_MODE"] = "ignore_term"
            with contextlib.redirect_stderr(io.StringIO()):
                kill_code = run_shard(
                    [sys.executable, str(fake)],
                    artifacts_root=artifacts_kill,
                    status_path=kill_status,
                    watchdog=0.3,
                    grace=0.3,
                    shard_label="3/3",
                )
            if kill_code != TIMEOUT_EXIT_CODE:
                failures.append(f"kill escalation exit code {kill_code} != 124")
            kill_data = json.loads(kill_status.read_text(encoding="utf-8"))
            if kill_data.get("unstarted") != 0:
                failures.append(f"empty command should classify 0 unstarted: {kill_data}")
        finally:
            for key in ("FAKE_ARTIFACTS", "FAKE_MODE", "FAKE_EXIT"):
                os.environ.pop(key, None)
        # Gate report: timeout names in-flight suites, missing status fails closed.
        report_dir = root / "statuses"
        report_dir.mkdir()
        for index, payload in (
            (1, {
                "status": "timeout", "timed_out": True, "watchdog_seconds": 390,
                "completed": 2, "in_flight": 1, "unstarted": 1, "exit_code": 124,
                "in_flight_suites": ["tests/test_running.gd"],
            }),
        ):
            (report_dir / f"shard-status-{index}.json").write_text(
                json.dumps(payload), encoding="utf-8"
            )
        stderr = io.StringIO()
        with contextlib.redirect_stderr(stderr):
            report_code = gate_report(report_dir, 2)
        text = stderr.getvalue()
        if report_code != 1:
            failures.append("gate report must fail when a shard failed")
        if "tests/test_running.gd" not in text or "timed out" not in text:
            failures.append(f"gate report lacks timeout details: {text!r}")
        if "no status file" not in text or "failing closed" not in text:
            failures.append(f"gate report must fail closed for a missing status: {text!r}")
    if failures:
        print("test shard runner self-test failed:", file=sys.stderr)
        for line in failures:
            print(f"  {line}", file=sys.stderr)
        return 1
    print("test shard runner self-test OK (watchdog, artifacts, status, gate).")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--watchdog", type=float, default=SHARD_WATCHDOG_SECONDS)
    parser.add_argument("--grace", type=float, default=TERM_GRACE_SECONDS)
    parser.add_argument("--root", default=str(ROOT))
    parser.add_argument("--artifacts", default="")
    parser.add_argument("--status", default="")
    parser.add_argument("--shard", default="", help="Shard label K/N (for status file)")
    parser.add_argument("--gate-status", default="", help="Directory of shard status JSONs")
    parser.add_argument("--shards", type=int, default=0)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    if args.gate_status:
        if args.shards < 1:
            print("--gate-status requires --shards N", file=sys.stderr)
            return 2
        return gate_report(Path(args.gate_status), args.shards)
    command = list(args.command)
    if command and command[0] == "--":
        command = command[1:]
    if not command:
        print("missing command after --", file=sys.stderr)
        return 2
    root = Path(args.root)
    artifacts = Path(args.artifacts) if args.artifacts else root / ".gd-tools" / "artifacts"
    status_path: Path | None
    if args.status:
        status_path = Path(args.status)
    else:
        index = "1"
        if args.shard:
            parts = args.shard.split("/")
            if len(parts) != 2 or not parts[0].isdigit():
                print(f"invalid --shard {args.shard!r}", file=sys.stderr)
                return 2
            index = parts[0]
        status_path = root / ".gd-tools" / f"shard-status-{index}.json"
    return run_shard(
        command,
        artifacts_root=artifacts,
        status_path=status_path,
        watchdog=args.watchdog,
        grace=args.grace,
        shard_label=args.shard,
    )


if __name__ == "__main__":
    raise SystemExit(main())
