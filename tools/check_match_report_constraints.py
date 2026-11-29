#!/usr/bin/env python3
"""Thin CLI over the shared constraint registry checker (#676).

Usage:
    python tools/check_match_report_constraints.py --check --print-summary
    python tools/check_match_report_constraints.py --plants --print-summary
    python tools/check_match_report_constraints.py --oracle scripts/sim/league/match_report_constraints.gd
    python tools/check_match_report_constraints.py --self-test
"""

from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from constraints_registry import main_for  # noqa: E402

if __name__ == "__main__":
    sys.exit(main_for("match-report"))
