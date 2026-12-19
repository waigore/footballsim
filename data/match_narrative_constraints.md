# Match narrative constraints

The watched-match narrative layer's named invariants: what the read-once
Match Narrative Context and its broadcast commentary must always hold true over
a pre-match season snapshot. The machine view is
`data/match_narrative_constraints.json`; this page mirrors the wiki page, so
both move in the same change.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-NARR-01 | For any match seed, the event stream's structural fields (type, team, player, minute, clock, position and card/goal flags), the goal sheet, both teams' stats, the final score, the shootout score and the final RNG state are identical with the narrative context attached or absent; only commentary text may differ. | A, B |
| C-NARR-02 | Every narrative claim (milestone count, provisional table place, aggregate state, shootout winner, club streak, ban trigger) equals the season ledger's own computation for the same state, and Half-Time never emits a settled claim. | A, B |
| C-NARR-03 | The stake priority is a total order: aggregate or knockout swing, then live-table swing, then season-goal milestone, then Golden Boot lead change, then former club, then manager lifeline, then ban-triggering booking; the chosen subplot line is the highest-priority applicable distinct stake and never repeats the News headline, a category, or a player. | A |
| C-NARR-04 | Standalone friendlies, season pre-season friendlies and abandoned matches emit no competitive narrative stakes, subplots, consequence takeaways or season commentary, and a live shootout emits no consequence line. | A, B |

## Checker

```bash
python tools/constraints/check.py --domain match-narrative --check --print-summary
python tools/constraints/check.py --domain match-narrative --oracle scripts/sim/commentary/commentary_constraints.gd
```

Tier A is the runtime oracle in `scripts/sim/commentary/commentary_constraints.gd`.
It compares the plain and narrative engines structurally for `C-NARR-01`, checks
half-time and full-time claims against the session ledger for `C-NARR-02`,
checks subplot ordering and de-duplication for `C-NARR-03`, and checks friendly,
abandoned and live-shootout boundaries for `C-NARR-04`. Tier B is the seeded
sweep in `tests/test_match_narrative_constraints.gd`, which re-runs the
comparisons across seeds and a pre-season friendly.

The commentary wrapper never draws from the match RNG: `_narrate` still draws
each event's `pick` before the narrator is called, and the narrative layer only
reuses that pick or selects copy from non-RNG state. The match engine stays
unaware of SQLite and season tables.

## For agents

- Registry: `data/match_narrative_constraints.json`; mirror: this page.
- Tier A / B: `CommentaryConstraints.scan("rng" | "truth" | "priority" | "boundary", ctx)`.
- Context builder: `scripts/data/match_narrative_context.gd`, facts in
  `scripts/data/match_narrative_facts.gd`, pre-match selection in
  `scripts/data/match_narrative_lines.gd`.
- Commentary wrapper: `scripts/sim/commentary/commentary_context.gd` and
  `commentary_consequences.gd`.
