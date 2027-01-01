#!/usr/bin/env python3
"""Fail if the local gd-tools CLI or vendored addons differ from the CI pin.

Reads ``gd-tools-cli==X.Y.Z`` from ``.github/gd-tools-requirements.txt`` and
compares it with ``gd-tools --version`` plus the three addon ``_version.txt``
files. CI already installs that pin; this gate is for local shells.

Usage:
    python tools/ci/check_gd_tools_version.py
    python tools/ci/check_gd_tools_version.py --self-test
"""

from __future__ import annotations

import argparse
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PIN_FILE = Path(".github") / "gd-tools-requirements.txt"
ADDON_VERSION_FILES = (
    Path("addons") / "gd-tools-test" / "_version.txt",
    Path("addons") / "gd-tools-coverage" / "_version.txt",
    Path("addons") / "gd-tools-editor" / "_version.txt",
)
PIN_RE = re.compile(r"^gd-tools-cli==([0-9]+\.[0-9]+\.[0-9]+)\s*$")
VERSION_RE = re.compile(r"\b([0-9]+\.[0-9]+\.[0-9]+)\b")
CLI_TIMEOUT_SECONDS = 15


def read_pin(root: Path) -> str:
    path = root / PIN_FILE
    try:
        lines = path.read_text(encoding="utf-8").splitlines()
    except OSError as exc:
        raise ValueError(f"cannot read {PIN_FILE}: {exc}") from exc
    pins = [match.group(1) for line in lines if (match := PIN_RE.match(line.strip()))]
    if len(pins) != 1:
        raise ValueError(
            f"{PIN_FILE} must contain exactly one gd-tools-cli==X.Y.Z pin"
        )
    return pins[0]


def parse_cli_version(text: str) -> str | None:
    match = VERSION_RE.search(text)
    return match.group(1) if match else None


def read_addon_version(root: Path, rel: Path) -> str:
    path = root / rel
    try:
        version = path.read_text(encoding="utf-8").strip()
    except OSError as exc:
        raise ValueError(f"cannot read {rel}: {exc}") from exc
    if not VERSION_RE.fullmatch(version):
        raise ValueError(f"{rel} is not a X.Y.Z version: {version!r}")
    return version


def local_cli_version(cli: str = "gd-tools") -> str:
    binary = shutil.which(cli)
    if binary is None:
        raise ValueError(f"{cli} is not on PATH")
    try:
        proc = subprocess.run(
            [binary, "--quiet", "--version"],
            check=False,
            capture_output=True,
            text=True,
            timeout=CLI_TIMEOUT_SECONDS,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise ValueError(f"cannot run {cli} --version: {exc}") from exc
    text = f"{proc.stdout}\n{proc.stderr}"
    version = parse_cli_version(text)
    if proc.returncode != 0 or version is None:
        raise ValueError(
            f"{cli} --version failed (exit {proc.returncode}): {text.strip()!r}"
        )
    return version


def install_hint(pin: str) -> str:
    return (
        f'Install the repo pin with: pipx install --force "gd-tools-cli=={pin}"\n'
        f"or: pip install -r {PIN_FILE}"
    )


def check(root: Path, cli_version: str | None = None) -> list[str]:
    problems: list[str] = []
    try:
        pin = read_pin(root)
    except ValueError as exc:
        return [str(exc)]

    if cli_version is None:
        try:
            cli_version = local_cli_version()
        except ValueError as exc:
            problems.append(str(exc))
            cli_version = ""

    if cli_version and cli_version != pin:
        problems.append(f"local gd-tools {cli_version} != pin {pin}")

    for rel in ADDON_VERSION_FILES:
        try:
            addon = read_addon_version(root, rel)
        except ValueError as exc:
            problems.append(str(exc))
            continue
        if addon != pin:
            problems.append(f"{rel} {addon} != pin {pin}")
    return problems


def self_test() -> int:
    problems: list[str] = []
    if parse_cli_version("gd-tools 1.0.0") != "1.0.0":
        problems.append("self-test: --version output was not parsed")
    if parse_cli_version("no version here") is not None:
        problems.append("self-test: missing version was accepted")

    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        pin_path = root / PIN_FILE
        pin_path.parent.mkdir(parents=True)
        pin_path.write_text("gd-tools-cli==1.0.0\nPyYAML>=6.0.5\n", encoding="utf-8")
        for rel in ADDON_VERSION_FILES:
            path = root / rel
            path.parent.mkdir(parents=True)
            path.write_text("1.0.0\n", encoding="utf-8")

        if read_pin(root) != "1.0.0":
            problems.append("self-test: pin file was not parsed")
        if check(root, cli_version="1.0.0"):
            problems.append("self-test: matching pin was rejected")
        mismatch = check(root, cli_version="0.10.0")
        if not any("0.10.0" in item and "1.0.0" in item for item in mismatch):
            problems.append("self-test: CLI mismatch was not reported")
        (root / ADDON_VERSION_FILES[0]).write_text("0.10.0\n", encoding="utf-8")
        addon_mismatch = check(root, cli_version="1.0.0")
        if not any(str(ADDON_VERSION_FILES[0]) in item for item in addon_mismatch):
            problems.append("self-test: addon mismatch was not reported")
        pin_path.write_text("gd-tools-cli>=1.0.0\n", encoding="utf-8")
        if not check(root, cli_version="1.0.0"):
            problems.append("self-test: unpinned requirement was accepted")

    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print("self-test: pin, CLI, and addon version checks passed")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        return self_test()

    problems = check(ROOT)
    if problems:
        print("gd-tools version gate failed:", file=sys.stderr)
        for item in problems:
            print(f"  {item}", file=sys.stderr)
        try:
            pin = read_pin(ROOT)
        except ValueError:
            pin = ""
        if pin:
            print(install_hint(pin), file=sys.stderr)
        return 1

    pin = read_pin(ROOT)
    print(f"gd-tools {pin} matches the CI pin and vendored addons")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
