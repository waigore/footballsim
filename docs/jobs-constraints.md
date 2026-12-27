# Jobs constraints

The managerial job market's named invariants. The machine view is
`data/jobs_constraints.json`; `data/jobs_constraints.md` mirrors the wiki page
of the same name.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-JOB-01 | One seat state per active club: seated with one manager, or vacant with one caretaker. | A, B |
| C-JOB-02 | No manager holds two live contracts or two seats. | A, B |
| C-JOB-03 | Appointing clears the caretaker and closes the search. | A, B |
| C-JOB-04 | A retired manager is never employed, seated or shortlisted. | A, B |
| C-JOB-05 | Persona, levers and preferred shape live on the manager row. | A, B |
| C-JOB-06 | Stats accrue once per fixture to the stamped manager. | A, B |
| C-JOB-07 | A god block stops that club appointing that manager. | A |
| C-JOB-08 | Compensation and severance use the one cash writer. | A, B |
| C-JOB-09 | The dugout resolves its shape through the seated manager. | A |
| C-JOB-10 | A generated manager name never matches a player's display name at the same club, and a generated manager is not seated where a player shares it. | A, B |

## Checker

```bash
python tools/constraints/check.py --domain jobs --check --print-summary
python tools/constraints/check.py --domain jobs --plants --print-summary
python tools/constraints/check.py --domain jobs --oracle scripts/sim/jobs/jobs_constraints.gd
```

`ConstraintOracles` runs the oracle on `settle` and `rollover`. The seeded
corpus is `data/jobs_plants.json`; it holds a must-miss control. Tier C is a
model-ahead gap: the registry lists the ids, but no Alloy model is declared yet.
It is unfiled and ranks 2 on [`deferred.md`](deferred.md).

## Rollover

The rollover declares `jobs_review` after `contracts`, so the end-of-season
review, expiry, retirement, close-season appointments and pool top-up all run
inside the proved step order.
