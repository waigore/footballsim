#!/usr/bin/env python3
"""Tier-0 collector: drive Godot 4.7's built-in script/server profiler remotely.

Stock Godot can be profiled with no custom build: launch the game with
`--remote-debug tcp://127.0.0.1:PORT`, then speak the engine's debugger wire
protocol from here. We enable the `servers` profiler (GDScript functions with
self/inclusive time and call counts), collect per-frame samples, and hand a raw
`run` dict to summarize.py.

The engine opens a remote-debugger session to a peer that must be listening
*before* the process starts, and it will stop on the first script error waiting
for a `continue`. Both are handled here so a scenario that logs an error still
profiles.

    python3 tools/profile/collect_remote.py --scenario busy-continue \
        --engine-arg --headless --godot godot --path . --out /tmp/profile -- \
        --profile-scenario=busy-continue

Anything after `--` becomes game user arguments (the scenario flag lives there);
engine flags (like `--headless`) go through repeatable `--engine-arg`. The
`--connect-wait` guard fails loudly instead of hanging when the game never dials
in; `DEVICE`/`PERF` console lines the game prints are echoed with a prefix.
"""

from __future__ import annotations

import argparse
import json
import os
import socket
import struct
import subprocess
import sys
import threading
import time
from dataclasses import dataclass, field
from pathlib import Path

from game_log import device_from, parse_line

# Variant::Type ids (core/variant/variant.h), stable across 4.x.
NIL, BOOL, INT, FLOAT, STRING = 0, 1, 2, 3, 4
VECTOR2, VECTOR2I, RECT2, RECT2I, VECTOR3, VECTOR3I, TRANSFORM2D = 5, 6, 7, 8, 9, 10, 11
VECTOR4, VECTOR4I, PLANE, QUATERNION, AABB, BASIS, TRANSFORM3D, PROJECTION = 12, 13, 14, 15, 16, 17, 18, 19
COLOR, STRING_NAME, NODE_PATH, RID, OBJECT, CALLABLE, SIGNAL, DICTIONARY, ARRAY = 20, 21, 22, 23, 24, 25, 26, 27, 28
PACKED_BYTE_ARRAY, PACKED_INT32_ARRAY, PACKED_INT64_ARRAY, PACKED_FLOAT32_ARRAY = 29, 30, 31, 32
PACKED_FLOAT64_ARRAY, PACKED_STRING_ARRAY, PACKED_VECTOR2_ARRAY = 33, 34, 35
PACKED_VECTOR3_ARRAY, PACKED_COLOR_ARRAY, PACKED_VECTOR4_ARRAY = 36, 37, 38

FLAG_64 = 1 << 16
MAIN_THREAD_ID = 1


class ProtocolError(RuntimeError):
    pass


def encode(value) -> bytes:
    """Encode a Python value as a Godot Variant (little-endian, 4-byte aligned)."""
    if value is None:
        return struct.pack("<I", NIL)
    if isinstance(value, bool):
        return struct.pack("<I", BOOL) + struct.pack("<I", 1 if value else 0)
    if isinstance(value, int):
        if -2**31 <= value < 2**31:
            return struct.pack("<I", INT) + struct.pack("<i", value)
        return struct.pack("<I", INT | FLAG_64) + struct.pack("<q", value)
    if isinstance(value, float):
        return struct.pack("<I", FLOAT | FLAG_64) + struct.pack("<d", value)
    if isinstance(value, str):
        raw = value.encode("utf-8")
        out = struct.pack("<I", STRING) + struct.pack("<I", len(raw)) + raw
        while len(out) % 4:
            out += b"\x00"
        return out
    if isinstance(value, (list, tuple)):
        out = struct.pack("<I", ARRAY) + struct.pack("<I", len(value))
        for item in value:
            out += encode(item)
        return out
    if isinstance(value, dict):
        out = struct.pack("<I", DICTIONARY) + struct.pack("<I", len(value))
        for key, item in value.items():
            out += encode(key) + encode(item)
        return out
    raise TypeError("cannot encode %r" % type(value))


def decode(buf: bytes, off: int = 0):
    header = struct.unpack_from("<I", buf, off)[0]
    off += 4
    kind = header & 0xFF
    if kind == NIL:
        return None, off
    if kind == BOOL:
        return bool(struct.unpack_from("<I", buf, off)[0]), off + 4
    if kind == INT:
        if header & FLAG_64:
            return struct.unpack_from("<q", buf, off)[0], off + 8
        return struct.unpack_from("<i", buf, off)[0], off + 4
    if kind == FLOAT:
        if header & FLAG_64:
            return struct.unpack_from("<d", buf, off)[0], off + 8
        return struct.unpack_from("<f", buf, off)[0], off + 4
    if kind in (STRING, STRING_NAME, NODE_PATH):
        length = struct.unpack_from("<I", buf, off)[0]
        off += 4
        text = buf[off:off + length].decode("utf-8", "replace")
        off += length
        while off % 4:
            off += 1
        return text, off
    if kind == ARRAY:
        count = struct.unpack_from("<I", buf, off)[0]
        off += 4
        items = []
        for _ in range(count):
            item, off = decode(buf, off)
            items.append(item)
        return items, off
    if kind == DICTIONARY:
        count = struct.unpack_from("<I", buf, off)[0]
        off += 4
        items = {}
        for _ in range(count):
            key, off = decode(buf, off)
            item, off = decode(buf, off)
            items[key if not isinstance(key, list) else tuple(key)] = item
        return items, off
    if kind in (PACKED_BYTE_ARRAY, PACKED_INT32_ARRAY, PACKED_INT64_ARRAY,
                PACKED_FLOAT32_ARRAY, PACKED_FLOAT64_ARRAY):
        count = struct.unpack_from("<I", buf, off)[0]
        off += 4
        width, fmt = {
            PACKED_BYTE_ARRAY: (1, "B"),
            PACKED_INT32_ARRAY: (4, "i"),
            PACKED_INT64_ARRAY: (8, "q"),
            PACKED_FLOAT32_ARRAY: (4, "f"),
            PACKED_FLOAT64_ARRAY: (8, "d"),
        }[kind]
        items = list(struct.unpack_from("<%d%s" % (count, fmt), buf, off))
        off += count * width
        while off % 4:
            off += 1
        return items, off
    if kind == PACKED_STRING_ARRAY:
        count = struct.unpack_from("<I", buf, off)[0]
        off += 4
        items = []
        for _ in range(count):
            length = struct.unpack_from("<I", buf, off)[0]
            off += 4
            items.append(buf[off:off + length].decode("utf-8", "replace"))
            off += length
            while off % 4:
                off += 1
        return items, off
    raise ProtocolError("unsupported Variant type %d" % kind)


@dataclass
class Wire:
    """One framed message (4-byte length + Variant array payload)."""

    sock: socket.socket

    def send(self, message: list) -> None:
        payload = encode(message)
        self.sock.sendall(struct.pack("<I", len(payload)) + payload)

    def recv(self) -> list | None:
        header = self._exact(4)
        if header is None:
            return None
        size = struct.unpack("<I", header)[0]
        body = self._exact(size)
        if body is None:
            return None
        value, _ = decode(body)
        return value

    def _exact(self, count: int) -> bytes | None:
        chunks = bytearray()
        while len(chunks) < count:
            part = self.sock.recv(count - len(chunks))
            if not part:
                return None
            chunks.extend(part)
        return bytes(chunks)


@dataclass
class Capture:
    signatures: dict = field(default_factory=dict)
    frames: list = field(default_factory=list)
    totals: list = field(default_factory=list)
    markers: list = field(default_factory=list)
    wall_ms: float = 0.0


def _to_functions(raw: list, signatures: dict) -> list[dict]:
    out = []
    for i in range(0, len(raw) - (len(raw) % 5), 5):
        sig_id, calls, self_s, total_s, internal_s = raw[i:i + 5]
        out.append({
            "name": signatures.get(sig_id, "sig#%s" % sig_id),
            "call_count": int(calls),
            "self_ms": round(float(self_s) * 1000.0, 3),
            "total_ms": round(float(total_s) * 1000.0, 3),
            "internal_ms": round(float(internal_s) * 1000.0, 3),
        })
    return out


def _parse_frame(data: list, signatures: dict) -> dict:
    """Decode ServersProfilerFrame.serialize(): 6 scalars, servers, functions."""
    (_, frame_s, process_s, physics_s, physics_frame_s, script_s) = data[:6]
    idx = 6
    servers: dict[str, float] = {}
    server_count = int(data[idx])
    idx += 1
    for _ in range(server_count):
        name = str(data[idx])
        pairs = int(data[idx + 1])
        idx += 2
        servers[name] = round(sum(float(data[idx + k + 1]) for k in range(0, pairs, 2)), 3)
        idx += pairs
    func_bytes = int(data[idx])
    idx += 1
    functions = _to_functions(data[idx:idx + func_bytes], signatures)
    return {
        "frame_ms": round(float(frame_s) * 1000.0, 3),
        "process_ms": round(float(process_s) * 1000.0, 3),
        "physics_ms": round(float(physics_s) * 1000.0, 3),
        "physics_frame_ms": round(float(physics_frame_s) * 1000.0, 3),
        "script_ms": round(float(script_s) * 1000.0, 3),
        "servers": servers,
        "functions": functions,
    }


def _parse_marker(line: str) -> dict | None:
    """A game DEVICE/PERF line becomes a run marker (tag + key=value fields)."""
    return parse_line(line)


def _consume_line(line: str, capture: Capture, done: threading.Event,
                  scenario: str) -> None:
    """Record a game line: markers become phases; PROFILE done stops the run."""
    line = line.replace("\x00", "").rstrip()
    if not line.strip():
        return
    print("[game] " + line, file=sys.stderr)
    if line.strip() == "PROFILE scenario=%s done" % scenario:
        done.set()
        return
    marker = _parse_marker(line)
    if marker is not None:
        capture.markers.append(marker)
        if marker.get("tag") == "PERF" and marker.get("phase") == "done":
            done.set()


def collect(wire: Wire, capture: Capture, *, max_seconds: float, max_funcs: int,
            include_native: bool, done: threading.Event, scenario: str) -> None:
    """Profile until the scenario's own PROFILE scenario=<...> done line arrives."""
    deadline = time.time() + max_seconds
    wire.send(["profiler:servers", MAIN_THREAD_ID, [True, [max_funcs, include_native]]])
    while time.time() < deadline and not done.is_set():
        try:
            message = wire.recv()
        except (socket.timeout, ProtocolError):
            continue
        if message is None:
            break
        kind = message[0] if message else None
        if kind == "servers:function_signature":
            sig = message[2]
            capture.signatures[int(sig[1])] = str(sig[0])
        elif kind == "servers:profile_frame":
            capture.frames.append(_parse_frame(message[2], capture.signatures))
        elif kind == "servers:profile_total":
            capture.totals = _parse_frame(message[2], capture.signatures)["functions"]
        elif kind == "output":
            strings = message[2][0] if message[2] else []
            for block in strings or []:
                for line in str(block).splitlines():
                    _consume_line(line, capture, done, scenario)
        elif kind == "debug_enter":
            wire.send(["continue", MAIN_THREAD_ID, []])
    wire.send(["profiler:servers", MAIN_THREAD_ID, [False]])
    drain = time.time() + 2.0
    while time.time() < drain and not capture.totals:
        try:
            message = wire.recv()
        except (socket.timeout, ProtocolError):
            continue
        if message is None:
            break
        if message and message[0] == "servers:profile_total":
            capture.totals = _parse_frame(message[2], capture.signatures)["functions"]
    capture.wall_ms = round(sum(f["frame_ms"] for f in capture.frames), 3)


def run(host: str, port: int, godot: str, project: str, game_args: list[str],
        *, connect_wait: float, max_seconds: float, max_funcs: int,
        include_native: bool, scenario: str,
        engine_args: list[str] | None = None,
        start_cmd: str | None = None) -> tuple[Capture, int]:
    """Listen first, then launch: a local Godot binary or `start_cmd` (adb)."""
    server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        server.bind((host, port))
    except OSError:
        if start_cmd:
            raise SystemExit("port %d is busy and a remote start needs a fixed port "
                             "(pass --port)" % port)
        server.bind((host, 0))
        port = server.getsockname()[1]
    server.listen(1)
    server.settimeout(connect_wait)
    if start_cmd:
        command = start_cmd.format(port=port)
        proc = subprocess.Popen(command, shell=True)
    else:
        command = [godot, "--path", project, "--remote-debug", "tcp://%s:%d" % (host, port)]
        command += list(engine_args or []) + ["--"] + game_args
        proc = subprocess.Popen(command, stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
    capture = Capture()
    try:
        conn, _ = server.accept()
    except socket.timeout:
        proc.terminate()
        raise SystemExit("the game never connected to tcp://%s:%d in %.0fs "
                         "(nothing was profiled)" % (host, port, connect_wait))
    conn.settimeout(2.0)
    wire = Wire(conn)
    done = threading.Event()
    try:
        collect(wire, capture, max_seconds=max_seconds, max_funcs=max_funcs,
                include_native=include_native, done=done, scenario=scenario)
    finally:
        conn.close()
        server.close()
        proc.terminate()
        try:
            code = proc.wait(timeout=15)
        except subprocess.TimeoutExpired:
            proc.kill()
            code = -9
    return capture, code


def _device_from(markers: list) -> dict:
    """Lift the game's DEVICE line into run meta (cpu/renderer/device)."""
    return device_from(markers)


def build_run(capture: Capture, meta: dict) -> dict:
    return {
        "meta": meta,
        "markers": capture.markers,
        "frames": capture.frames,
        "totals": capture.totals,
        "wall_ms": capture.wall_ms,
    }


def _self_test() -> int:
    # Round-trip every payload the controller sends or parses.
    for value in ([True, [512, False]], ["profiler:servers", 1, [True, [64, True]]],
                  [], [False], ["x", 1, ["a", 1, 2.5]]):
        payload = encode(value)
        assert len(payload) % 4 == 0
        assert decode(payload)[0] == value, value
    # A frame layout identical to ServersProfilerFrame.serialize().
    raw = [0, 0.016, 0.015, 0.000, 0.016, 0.012,
           1, "physics", 4, "step", 3.0, "sync", 1.5,
           5, 0, 3, 0.004, 0.005, 0.0]
    frame = _parse_frame(raw, {0: "res://a.gd:1:f"})
    assert frame["frame_ms"] == 16.0, frame
    assert frame["servers"]["physics"] == 4.5, frame
    assert frame["functions"][0]["name"] == "res://a.gd:1:f"
    assert frame["functions"][0]["self_ms"] == 4.0
    print("collect_remote self-test OK")
    return 0


def main(argv: list[str] | None = None) -> int:
    argv = sys.argv[1:] if argv is None else argv
    game_args = []
    if "--" in argv:
        split = argv.index("--")
        argv, game_args = argv[:split], argv[split + 1:]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--scenario", default="", help="label recorded in meta")
    parser.add_argument("--seed", type=int, default=None)
    parser.add_argument("--mode", default="godot", choices=("godot", "scripting"))
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    parser.add_argument("--path", default=".", help="Godot project path")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=6079)
    parser.add_argument("--out", required=False, help="directory for run.json")
    parser.add_argument("--connect-wait", type=float, default=30.0)
    parser.add_argument("--max-seconds", type=float, default=120.0,
                        help="hard cap on the profiling window")
    parser.add_argument("--max-funcs", type=int, default=64)
    parser.add_argument("--native", action="store_true",
                        help="also profile native calls (heavy)")
    parser.add_argument("--engine-arg", action="append", default=[], metavar="FLAG",
                        help="engine flag before the -- separator (e.g. --headless)")
    parser.add_argument("--start-cmd", default="",
                        help="shell command that launches an already-installed game "
                             "after the collector listens; {port} is substituted")
    parser.add_argument("--platform", default="desktop", choices=("desktop", "android"))
    args = parser.parse_args(argv)
    if args.self_test:
        return _self_test()

    capture, code = run(args.host, args.port, args.godot, args.path, game_args,
                        connect_wait=args.connect_wait, max_seconds=args.max_seconds,
                        max_funcs=args.max_funcs, include_native=args.native,
                        scenario=args.scenario, engine_args=args.engine_arg,
                        start_cmd=args.start_cmd or None)
    meta = {"scenario": args.scenario, "platform": args.platform, "backend": "remote",
            "mode": args.mode, "seed": args.seed}
    meta.update(_device_from(capture.markers))
    data = build_run(capture, meta)
    if args.out:
        out = Path(args.out)
        out.mkdir(parents=True, exist_ok=True)
        (out / "run.json").write_text(json.dumps(data, indent=2), encoding="utf-8")
    print("PROFILE backend=remote frames=%d wall=%.3fs functions=%d" % (
        len(capture.frames), capture.wall_ms / 1000.0, len(capture.totals)),
        file=sys.stderr)
    if code not in (0, -15, None):
        print("PROFILE game exited with %s" % code, file=sys.stderr)
    return 0 if capture.frames else 1


if __name__ == "__main__":
    raise SystemExit(main())
