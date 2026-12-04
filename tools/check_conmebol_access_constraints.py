#!/usr/bin/env python3
"""Constraint lint for the CONMEBOL access domain."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from constraints_registry import main_for  # noqa: E402

if __name__ == "__main__":
    sys.exit(main_for("conmebol-access"))
