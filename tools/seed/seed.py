#!/usr/bin/env python3
"""The one seed generator CLI: a generator is a subcommand, not a separate script.

Libraries in this folder (the seed data modules) are imported, never invoked;
these two generators keep their own verbs (#1393, part of #1389).

    python tools/seed/seed.py pl-snapshot fetch --source espn --season 2026
    python tools/seed/seed.py pl-snapshot verify
    python tools/seed/seed.py spain-lower
"""

from __future__ import annotations

import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

SUBCOMMANDS = {
    "pl-snapshot": "The multi-competition seed snapshot: seed/fetch/remap/cups/build/verify.",
    "spain-lower": "Regenerate tools/seed/spain_lower_seed.py from the 2026-27 pages.",
}


def main(argv: list[str] | None = None) -> int:
    argv = list(sys.argv[1:] if argv is None else argv)
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__.strip())
        print("\nGenerators:")
        for name, about in SUBCOMMANDS.items():
            print(f"  {name:<14} {about}")
        return 0 if argv else 2
    verb, rest = argv[0], argv[1:]
    if verb == "pl-snapshot":
        import pl_snapshot  # noqa: PLC0415 - local module on demand

        return pl_snapshot.main(rest)
    if verb == "spain-lower":
        import gen_spain_lower_seed  # noqa: PLC0415 - local module on demand

        return gen_spain_lower_seed.main()
    print(f"unknown generator {verb!r}; choose one of {', '.join(SUBCOMMANDS)}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
