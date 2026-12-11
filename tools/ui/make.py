#!/usr/bin/env python3
"""The one ui generator CLI: audio, league icons and the palette.

Theme and variant are a subcommand, not a separate script (#1393, part of #1389).

    python tools/ui/make.py audio
    python tools/ui/make.py league-icons
    python tools/ui/make.py palette [--check]
"""

from __future__ import annotations

import runpy
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]

SUBCOMMANDS = {
    "audio": "Render the crowd loop, kick, goal roar and ooh cues into audio/.",
    "league-icons": "Build the left-panel league season icons.",
    "palette": "Regenerate UiChrome's palette from the Theme (--check to verify).",
}


def _audio() -> int:
    sys.argv = [str(HERE / "make_audio.py")]
    import os

    os.chdir(ROOT)
    runpy.run_path(str(HERE / "make_audio.py"), run_name="__main__")
    return 0


def _league_icons() -> int:
    sys.path.insert(0, str(HERE))
    import make_league_icons  # noqa: PLC0415 - local module on demand

    make_league_icons.main()
    return 0


def _palette(argv: list[str]) -> int:
    sys.path.insert(0, str(HERE))
    import make_ui_palette  # noqa: PLC0415 - local module on demand

    return make_ui_palette.main(argv)


def main(argv: list[str] | None = None) -> int:
    argv = list(sys.argv[1:] if argv is None else argv)
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__.strip())
        print("\nSubcommands:")
        for name, about in SUBCOMMANDS.items():
            print(f"  {name:<14} {about}")
        return 0 if argv else 2
    verb, rest = argv[0], argv[1:]
    if verb == "audio":
        return _audio()
    if verb == "league-icons":
        return _league_icons()
    if verb == "palette":
        return _palette(rest)
    print(f"unknown subcommand {verb!r}; choose one of {', '.join(SUBCOMMANDS)}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
