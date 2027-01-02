# CONMEBOL access constraints

The machine view is `data/conmebol_access_constraints.json`; this page mirrors
it, so both move in the same change. The wiki page of the same name is the
source of truth: [CONMEBOL access constraints](https://github.com/waigore/footballsim/wiki/conmebol-access-constraints).

This domain reads the South American continental field and proves it. The
writers are `LeagueConmebolEntries` (the next season's fields), `LeagueGroupStage`
(the draw) and the seed (the frozen 2026 field).

| ID | Statement | Tiers |
|----|-----------|-------|
| C-CONM-01 | Fixed 2026 association places rebuilt dynamically from active tables and cup winners (inactive associations rebuild their authored order from the frozen ranking); each title holder is seated first in an extra Libertadores group-stage berth, never taking a domestic place, so the group stage keeps 28 direct entrants. Brazil, Argentina, Colombia, Uruguay, Ecuador and Chile enter real seeded clubs; Bolivia, Paraguay, Peru and Venezuela enter authored stubs. In a v29+ world save the six playable associations enter from real archived league tables and real cup winners with zero CARRIED OVER fallback while the four unshipped associations stay on their authored stub reserves. | A, B, C |
| C-CONM-02 | Libertadores F1=6, F2=16, F3=8, GS=32 (8×4), R16=16; every round even. | A, B, C |
| C-CONM-03 | Sudamericana F1=32, GS=32 (8×4), KOPO=16, R16=16. | A, B, C |
| C-CONM-04 | Pot seeding (LIB title holder pot one seed one) and same-association protection (Pot-4 exception). | A, B |
| C-CONM-05 | Recopa pairs the LIB and SUD champions, distinct, LIB hosting leg 2. | A, C |
| C-CONM-06 | No association exceeds its stub reserve; no club minted at runtime. The four non-playable associations (BOL, PAR, PER, VEN) carry nine seeded stubs each, 36 in all. | A, C |
| C-CONM-07 | Same seed and season reproduce identical draws and groups. | A, B |
| C-CONM-08 | Projecting CONMEBOL with final standings and empty overrides matches `LeagueConmebolEntries.regenerate` identically across all ten associations, cup winners, title holders, and active/inactive subsets, and is strictly read-only. Six associations are playable (BRA, ARG, COL, URU, ECU, CHI). In a v29+ world save the projection reads the same real archived league tables for the six playable associations and reports zero CARRIED OVER fallback. | A |
| C-CONM-09 | CONMEBOL prize payouts match published rules and pay exactly once per club per round, group-stage win, and champion bonus per season. In a v29+ world save a Fast-only club with no club_finance row is skipped (no club_ledger prize write), while every Full club is paid idempotently. | A, B, C |
| C-CONM-10 | Live play advances every drawn CONMEBOL round: a drawn round follows a complete predecessor, every completed round decides all its ties, and the next round is drawn (or the final names a champion). Round advancement holds the same in both Full and Fast detail. | A |

## Checker

```bash
python tools/constraints/check.py --domain conmebol-access --check --print-summary
python tools/constraints/check.py --domain conmebol-access --plants --print-summary
python tools/constraints/check.py --domain conmebol-access --alloy tools/formal/conmebol_access/model.als
python tools/constraints/check.py --domain conmebol-access --oracle scripts/sim/league/conmebol_access_constraints.gd
```

## For agents

- Domain id `conmebol-access`; family token `CONM`; owns `C-CONM-01..10`.
- Cites `C-GEOM-02` (one live continental entry per confederation, `drop:` the
  exception).
- Do not carry IDs in `.gd` comments; this registry is the machine view.
