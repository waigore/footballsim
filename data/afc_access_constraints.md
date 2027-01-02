# AFC access constraints

The machine view is `data/afc_access_constraints.json`; this page mirrors it,
so both move in the same change. The wiki page of the same name is the source
of truth: [AFC access constraints](https://github.com/waigore/footballsim/wiki/afc-access-constraints).

This domain reads the Asian continental field and proves it. The writers are
the seed (the frozen 2026/27 field), `LeagueAfcEntries` (the next season's
fields), the AFC draws (`LeagueAfcKnockout`, `LeagueAfcLeaguePhase`,
`LeagueAfcGroups`) and `LeagueAfcPrize`.

| ID | Statement | Tiers |
|----|-----------|-------|
| C-AFC-01 | ACL Elite seats 36 entrants: 28 league stage (14 West + 14 East) and 8 preliminary (4 + 4); each zone's league stage holds 16 clubs playing eight games each. | A, B, C |
| C-AFC-02 | ACL Two seats 35 entrants: 25 group stage (12 West + 13 East), 6 preliminary (4 + 2) and 4 ACL Elite preliminary losers (2 per zone); the group stage is 32 clubs, 16 per zone, in 8 groups of 4. | A, B, C |
| C-AFC-03 | Zones stay apart through the ACL Elite Round of 16 and the ACL Two semi-finals; groups A-D are West, E-H East. | A, B, C |
| C-AFC-04 | Every ACL Elite quarter-final is East v West; the ACL Two final is West v East. | A, B, C |
| C-AFC-05 | No New Zealand club ever enters or plays; Australia fills exactly its own places with Australian clubs. | A, B, C |
| C-AFC-06 | Regeneration seats no duplicate entrant (`drop:` from the ACL Elite preliminary stage excepted), only seeded AFC clubs, each association's access total save the holder borrow, both holders, and every inactive association's authored clubs. Tier B fuzzes `LeagueAfcEntries.plan` across seeded ladders, cups and holders. In a v29+ world save the three fully-assessed associations (Japan, Korea, Australia) draw their ACLE and ACL2 entrants from real archived league tables and remembered cup winners with zero authored fallback while the archive exists, and every unshipped association keeps its authored list. | A, B, C |
| C-AFC-07 | Asian prizes come from the published tables and pay once per club, per payment, per season. In a v29+ world save a Fast-only club with no club_finance row is skipped (no club_ledger prize write), while every Full club is paid idempotently. | A, B, C |

## Checker

```bash
python tools/constraints/check.py --domain afc-access --check --print-summary
python tools/constraints/check.py --domain afc-access --plants --print-summary
python tools/constraints/check.py --domain afc-access --alloy tools/formal/afc_access/model.als
python tools/constraints/check.py --domain afc-access --oracle scripts/sim/league/afc_access_constraints.gd
python tools/formal/alloy_check.py --jar .gd-tools/alloy.jar --model tools/formal/afc_access/model.als --broken-from data/afc_access_plants.json
```

Tier A runs `AfcAccessConstraints.audit()` after every AFC draw
(`LeagueAfcState.draw_stage`), including the draws after the 1 August
regeneration. Tier B is `tests/test_afc_access_constraints.gd`.
Tier C runs in the tier-2 `alloy` job.

## For agents

- Domain id `afc-access`; family token `AFC`; owns `C-AFC-01..07`.
- Cites `C-GEOM-02` (one live continental entry per confederation) and
  `C-GEOM-21` (no New Zealand club in an AFC band).
- Do not carry IDs in `.gd` comments; this registry is the machine view.
