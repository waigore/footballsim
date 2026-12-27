# Jobs constraints

The managerial job market's named invariants. The machine view is
`data/jobs_constraints.json`; this page mirrors the wiki page of the same name,
so both move in the same change.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-JOB-01 | Every active club has exactly one seat state: seated with one permanent manager, or vacant with one active caretaker. | A, B |
| C-JOB-02 | No manager holds more than one live contract and no manager is seated at more than one club. | A, B |
| C-JOB-03 | Appointing a permanent manager clears the caretaker and closes that club's search. | A, B |
| C-JOB-04 | A retired manager is never employed, seated or shortlisted. | A, B |
| C-JOB-05 | Persona, levers and the preferred shape belong to the manager row and survive a move. | A, B |
| C-JOB-06 | Match stats accrue once per settled fixture, only to the manager stamped on that fixture for that club. | A, B |
| C-JOB-07 | A god block on a club and manager stops that club appointing that manager. | A |
| C-JOB-08 | Compensation and severance post through the one cash writer and every management ledger row moves cash. | A, B |
| C-JOB-09 | The dugout and lineup resolve their preferred shape through the club's seated or caretaker manager. | A |
| C-JOB-10 | Whenever the game generates a manager name for a club, the name differs from every player display name at that club (senior and academy, trimmed and case-insensitive), and a generated manager is never seated at a club holding a player with the same display name. | A, B |

## Checker

```bash
python tools/constraints/check.py --domain jobs --check --print-summary
python tools/constraints/check.py --domain jobs --plants --print-summary
python tools/constraints/check.py --domain jobs --oracle scripts/sim/jobs/jobs_constraints.gd
```

Tier A runs through `ConstraintOracles.after("settle", …)` and
`ConstraintOracles.after("rollover", …)`. Tier B is the seeded corpus in
`data/jobs_plants.json`. The Alloy tier is not declared yet; the registry keeps
the ids that the model must eventually carry.

## For agents

- Registry: `data/jobs_constraints.json`; mirror: this page.
- Tier A: `JobsConstraints.scan("world")`.
- Tier B: the plants in `data/jobs_plants.json`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
