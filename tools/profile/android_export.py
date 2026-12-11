#!/usr/bin/env python3
"""Export the game with a profiling APK template without touching the repo.

The committed `Android Debug` preset is what CI ships. For a Perfetto or remote
run we need a different template plus the scenario flags, so this script writes a
patched copy of `export_presets.cfg`, exports, and restores the original even if
the export fails or the run is interrupted.

    python3 tools/profile/android_export.py --template /cache/android_debug.perfetto.apk \
        --extra-args "--profile-scenario=busy-continue" --export-path /tmp/out/app.apk

`--dry-run --print` shows the patched preset and leaves the file alone.
"""

from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

PRESETS = "export_presets.cfg"


def _section_bounds(lines: list[str], header: str) -> tuple[int, int]:
    start = -1
    for i, line in enumerate(lines):
        if line.strip() == header:
            start = i
            continue
        if start >= 0 and line.startswith("["):
            return start, i
    return start, len(lines)


def patch(text: str, preset: str, template: str, extra_args: str, export_path: str) -> str:
    """Point one preset at a custom template and bake in the scenario flags."""
    lines = text.splitlines()
    index = 0
    while True:
        head = "[preset.%d]" % index
        start, end = _section_bounds(lines, head)
        if start < 0:
            break
        name = ""
        for line in lines[start:end]:
            if line.startswith("name="):
                name = line.split("=", 1)[1].strip().strip('"')
        if name == preset:
            for i in range(start, end):
                if lines[i].startswith("advanced_options="):
                    lines[i] = "advanced_options=true"
            _set_or_insert(lines, start, end, {"export_path": export_path})
            opt_header = "[preset.%d.options]" % index
            opt_start, opt_end = _section_bounds(lines, opt_header)
            if opt_start < 0:
                raise SystemExit("preset %r has no options section" % preset)
            _set_or_insert(lines, opt_start, opt_end, {
                "custom_template/debug": template,
                "custom_template/release": template,
                "command_line/extra_args": extra_args,
            })
            return "\n".join(lines) + "\n"
        index += 1
    raise SystemExit("preset %r not found in %s" % (preset, PRESETS))


def _set_or_insert(lines: list[str], start: int, end: int, wanted: dict[str, str]) -> None:
    """Replace a key inside a section, or add it when the key is absent."""
    for key, value in wanted.items():
        if not value:
            continue
        for i in range(start, end):
            if lines[i].startswith(key + "="):
                lines[i] = '%s="%s"' % (key, value)
                break
        else:
            lines.insert(end, '%s="%s"' % (key, value))
            end += 1


def export(godot: str, project: str, preset: str, template: str, extra_args: str,
           export_path: str, dry_run: bool = False) -> int:
    presets = Path(project) / PRESETS
    original = presets.read_text(encoding="utf-8")
    patched = patch(original, preset, template, extra_args,
                    str(Path(export_path).resolve()))
    if dry_run:
        sys.stdout.write(patched)
        return 0
    backup = presets.with_suffix(".cfg.profile-backup")
    shutil.copyfile(presets, backup)
    try:
        presets.write_text(patched, encoding="utf-8")
        result = subprocess.run([godot, "--headless", "--path", project,
                                 "--export-debug", preset, export_path],
                                capture_output=True, text=True)
        if result.returncode != 0:
            tail = (result.stdout + result.stderr).strip().splitlines()[-15:]
            sys.stderr.write("\n".join(tail) + "\n")
            raise SystemExit("export failed (%d); the original preset was restored"
                             % result.returncode)
    finally:
        presets.write_text(original, encoding="utf-8")
        backup.unlink(missing_ok=True)
    if presets.read_text(encoding="utf-8") != original:
        raise SystemExit("%s was not restored; check it by hand" % presets)
    return 0


def _self_test() -> int:
    sample = """[preset.0]

name="Android Debug"
platform="Android"
runnable=true
advanced_options=false

[preset.0.options]

custom_template/debug=""
gradle_build/use_gradle_build=false
command_line/extra_args=""
export_path="build/android/footballsim-debug.apk"

[preset.1]

name="Other"
advanced_options=false

[preset.1.options]

command_line/extra_args=""
"""
    out = patch(sample, "Android Debug", "/cache/perfetto.apk",
                "--profile-scenario=live --profile-seed=7", "/tmp/out/app.apk")
    assert 'name="Android Debug"' in out
    assert "advanced_options=true" in out.split("[preset.1]")[0]
    assert 'custom_template/debug="/cache/perfetto.apk"' in out
    assert 'command_line/extra_args="--profile-scenario=live --profile-seed=7"' in out
    assert 'export_path="/tmp/out/app.apk"' in out
    other = out.split("[preset.1]")[1]
    assert 'command_line/extra_args=""' in other
    assert 'custom_template/debug' not in other
    try:
        patch(sample, "Missing", "x", "", "")
    except SystemExit:
        pass
    else:
        raise AssertionError("an unknown preset must fail loudly")
    print("android_export self-test OK")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--preset", default="Android Debug")
    parser.add_argument("--template", default="")
    parser.add_argument("--extra-args", default="")
    parser.add_argument("--export-path", default="build/android/footballsim-debug.apk")
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--path", default=".")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return _self_test()
    return export(args.godot, args.path, args.preset, args.template,
                  args.extra_args, args.export_path, args.dry_run)


if __name__ == "__main__":
    raise SystemExit(main())