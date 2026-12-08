#!/usr/bin/env python3
"""Read the game's own DEVICE/PERF console lines into profiler signals.

The game prints those lines on every platform, so the same parser serves the
remote collector, a logcat dump from Android and a redirected desktop stdout.
Nothing here touches an engine process: every function is pure and covered by
`--self-test`.
"""

from __future__ import annotations

import argparse
import sys

SIGNAL_PREFIXES = ("DEVICE ", "PERF ")


def _scalar(text: str):
    try:
        return int(text)
    except ValueError:
        pass
    try:
        return float(text)
    except ValueError:
        return text


def parse_line(line: str) -> dict | None:
    """A DEVICE/PERF line, even behind a logcat or shell prefix, becomes a marker."""
    text = line.replace("\x00", "").rstrip()
    start = -1
    for prefix in SIGNAL_PREFIXES:
        idx = text.find(prefix)
        if idx >= 0 and (start < 0 or idx < start):
            start = idx
    if start < 0:
        return None
    text = text[start:]
    row: dict = {"tag": text.split(" ", 1)[0]}
    last_key = ""
    for token in text.split(" ")[1:]:
        if "=" in token:
            key, value = token.split("=", 1)
            row[key] = _scalar(value)
            last_key = key
        elif last_key:
            row[last_key] = ("%s %s" % (row[last_key], token)).strip()
    return row


def markers_from_lines(lines) -> list[dict]:
    out = []
    for line in lines:
        row = parse_line(line)
        if row is not None:
            out.append(row)
    return out


def device_from(markers: list[dict]) -> dict:
    """The scenario's DEVICE line names the phone, its renderer and the seed."""
    for marker in markers:
        if marker.get("tag") != "DEVICE":
            continue
        cpus = marker.get("cpus")
        return {
            "device": str(marker.get("model", "")),
            "cpu": ("%s cpus" % cpus) if cpus else "",
            "renderer": str(marker.get("renderer", "")),
            "seed": marker.get("seed"),
        }
    return {}


def frame_health_from(markers: list[dict]) -> dict | None:
    """The scenario's own PERF ... frames=N p50_ms=... line, ready for summary."""
    for marker in markers:
        if marker.get("tag") != "PERF" or "p50_ms" not in marker or "frames" not in marker:
            continue
        frames = int(marker.get("frames", 0))
        return {
            "frames": frames,
            "p50_ms": round(float(marker.get("p50_ms", 0.0)), 3),
            "p95_ms": round(float(marker.get("p95_ms", 0.0)), 3),
            "p99_ms": round(float(marker.get("p95_ms", 0.0)), 3),
            "max_ms": round(float(marker.get("worst_ms", 0.0)), 3),
            "over_16_6": int(marker.get("over_cap", 0)),
            "over_50": 0,
        }
    return None


def _self_test() -> int:
    plain = parse_line("PERF scenario=busy-continue phase=continue edge=end wall_ms=412")
    assert plain == {"tag": "PERF", "scenario": "busy-continue", "phase": "continue",
                     "edge": "end", "wall_ms": 412}, plain
    logcat = parse_line("12-08 00:13:00.123  1234  1234 I godot   : DEVICE model=Pixel 8 "
                        "os=14 renderer=Mali-G715 cpus=9 scenario=live seed=1200")
    assert logcat is not None and logcat["model"] == "Pixel 8", logcat
    assert logcat["cpus"] == 9 and logcat["seed"] == 1200
    assert parse_line("Godot Engine v4.7.2.stable") is None
    assert parse_line("PROFILE scenario=live done") is None

    markers = markers_from_lines([
        "godot  : DEVICE model=Pixel 8 os=14 renderer=Mali-G715 cpus=9 scenario=live seed=1200",
        "godot  : PERF scenario=live phase=boot edge=end wall_ms=900",
        "godot  : PERF scenario=live frames=120 p50_ms=8.10 p95_ms=12.40 worst_ms=61.00 over_cap=4 wall_ms=1500.0",
        "godot  : PERF scenario=live done",
    ])
    assert len(markers) == 4, markers
    device = device_from(markers)
    assert device["device"] == "Pixel 8" and device["cpu"] == "9 cpus", device
    assert device["renderer"] == "Mali-G715" and device["seed"] == 1200
    health = frame_health_from(markers)
    assert health is not None and health["frames"] == 120, health
    assert health["p95_ms"] == 12.4 and health["max_ms"] == 61.0 and health["over_16_6"] == 4
    assert frame_health_from([{"tag": "PERF", "scenario": "live"}]) is None
    print("game_log self-test OK")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--log", help="console/logcat text to read")
    args = parser.parse_args(argv)
    if args.self_test:
        return _self_test()
    if not args.log:
        parser.error("--log is required unless --self-test is given")
    with open(args.log, encoding="utf-8", errors="replace") as handle:
        for marker in markers_from_lines(handle):
            sys.stdout.write("%s\n" % marker)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())