# Constraint registries

One schema, one checker, one owner per shared fact (#676). The market stack is
the template; the six season domains reuse it, interest adds the follow
rule, knockout adds the watched decider, match-phase the phase machine,
match-clock the end-of-period penalty extension, match-shape the held
defensive line and live-attrs the watched sub-stat blends.

## Files

| Path | Role |
|------|------|
| `data/<domain>_constraints.json` | Machine view, one per domain |
| `data/<domain>_constraints.md` | Offline mirror of the wiki page |
| `data/<domain>_plants.json` | Known-defect corpus |
| `data/constraint_ownership.json` | One owner and its citing domains per fact |
| `tools/constraints/constraints_registry.py` | The validation rules |
| `tools/constraints/check_<domain>_constraints.py` | Thin CLIs (generated) |
| `tools/constraints/make_shims.py` | Generates the thin CLIs from the registry |
| `tools/constraints/check_constraints_all.py` | Cross-domain pass |
| `tools/constraints/run_constraints_lint.py` | Parallel tier-1 runner (one PR check) |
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

```bash
python tools/constraints/run_constraints_lint.py
python tools/constraints/make_shims.py --check
python tools/constraints/make_shims.py
python tools/constraints/check_constraints_all.py --check
python tools/constraints/check_constraints_all.py --check --strict
python tools/constraints/check_constraints_all.py --self-test
python tools/constraints/check_constraints_all.py --bench
```

The 21 plain `check_<domain>_constraints.py` CLIs are emitted by
`make_shims.py`; adding a registry domain regenerates its stub instead of
hand-copying one. Four domains keep bespoke logic and stay hand-written:
`market` (consumer check), `availability` (citation pass), `season-geometry`
(standalone oracle) and `league-setup` (`--prove` data proof). `--check` fails
when any generated shim drifts from the generator.

CI tier 1: one `constraints-lint` job runs every landed domain CLI in parallel,
then the cross-domain pass. Alloy model *proving* stays tier 2; `--alloy` drift
gates still run in that PR job.

Do not carry predicate IDs in `.gd` comments; the registry is the machine view.
