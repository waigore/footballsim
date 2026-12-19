# Constraint registries

One schema, one checker, one owner per shared fact (#676). The market stack is
the template; the six season domains reuse it, interest adds the follow
rule, knockout adds the watched decider, match-phase the phase machine,
match-contact the save and block stretch, match-clock the end-of-period
penalty extension, match-shape the held defensive line and live-attrs the
watched sub-stat blends.

## Files

| Path | Role |
|------|------|
| `data/<domain>_constraints.json` | Machine view, one per domain |
| `data/<domain>_constraints.md` | Offline mirror of the wiki page |
| `data/<domain>_plants.json` | Known-defect corpus |
| `data/constraint_ownership.json` | One owner and its citing domains per fact |
| `tools/constraints/constraints_registry.py` | The validation rules |
| `tools/constraints/check.py` | The one family CLI |
| `tools/constraints/domain_*.py` | Bespoke modules: `market`, `availability`, `season-geometry`, `league-setup` |
| `tools/constraints/run_constraints_lint.py` | Parallel tier-1 runner (one PR check) |
| `tools/formal/alloy_check.py` | The Alloy model prover (tier 2) |
| `scripts/sim/constraint_oracles.gd` | The one dispatch hook |
| `scripts/sim/shared/constraint_registry.gd` | Counts, report shape and log merge every oracle shares |

## Registry shape

```json
{"version": 1,
 "predicates": [
   {"id": "C-ROLL-01", "text": "…", "tiers": ["A", "C"], "scope": "rollover",
    "owner": "rollover", "cites": ["C-AVAIL-05"]}
 ]}
```

- `id` matches `^C-[A-Z]+-\d{2}$`; the family token is the domain's.
- `owner` defaults to the domain of the file and must equal it.
- `cites` names a fact another domain owns. It resolves against the ownership
  map, never against another registry, so a domain never blocks a sibling.
- Empty `tiers` needs `deferred.unblocked_by`.
- Tier `C` without `A` needs the same deferred block (model-ahead gap).
- Every live tier-C id needs a non-miss plant with `alloy.broken`.

## Citations

A citation whose owner registry has not landed is reported `pending` while the
owner issue is open; `--check` exits 0 and `--strict` exits 1. The theme closes
at zero pending. A citation to an absent id, a deferred predicate, or a
self-owned fact is a failure.

## Oracle dispatch

`ConstraintOracles.after(commit, ctx)` is the only hook in the settle and
rollover commits. A domain registers a check in `ConstraintOracles.REGISTRY`
instead of editing a commit site; the checker fails a commit module that names a
domain oracle directly. The breaker records once per `<domain>:<C-ID>` under
`save_meta['constraint_breaches']`, capped at 64 per domain, and never aborts a
release match.

The rollover writes one row per declared step under
`save_meta['rollover_trace']`; `data/rollover_constraints.json` declares the
order.

## Commands

One CLI dispatches every landed domain. A domain is config, not a script.

```bash
python tools/constraints/check.py --domain lineup --check --plants --print-summary
python tools/constraints/check.py --domain lineup --alloy tools/formal/lineup/model.als
python tools/constraints/check.py --domain league-setup --prove
python tools/constraints/check.py --all --check
python tools/constraints/check.py --all --check --strict
python tools/constraints/check.py --fuzz --fail-file .gd-tools/fuzz-ci.json
python tools/constraints/run_constraints_lint.py
```

`--domain` accepts the domain key or its slug and passes the rest of the flags
through to that domain's checker: the shared `constraints_registry.main_for` for
most domains, a bespoke `domain_*.py` module for `market` (consumer check),
`availability` (citation pass), `season-geometry` (standalone oracle) and
`league-setup` (`--prove` data proof). `--all` is the cross-domain pass and
`--fuzz` the Tier B determinism/replay gate (keeping `--fail-file`).

CI tier 1: one `constraints-lint` job runs every landed domain through
`check.py --domain` in parallel, then the cross-domain pass. Alloy model
*proving* stays tier 2; `--alloy` drift gates still run in that PR job.

Do not carry predicate IDs in `.gd` comments; the registry is the machine view.
