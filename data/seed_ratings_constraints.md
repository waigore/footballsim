# Seed ratings constraints

The shipped seed's ratings invariants. The machine view is
`data/seed_ratings_constraints.json`; this page mirrors the wiki page of the
same name, so both move in the same change.

Unmatched players on non-stub clubs are rated from their competition's
strength band, not a Premier League default. A club anchors on its matched
squad median clamped to that band when it has at least five matched players;
a sparse club follows the band through its table place, and a club with no
table row sits at the midpoint. Every unmatched player's target is the rounded
anchor plus a deterministic −3..+3 wobble, clamped to the band, and its card
is calibrated to hit that target exactly.

These predicates are proved at seed build time by
`tools/constraints/domain_seed_ratings.py --prove` over
`data/pl_snapshot.json` and `data/pl_seed.sqlite`, and the same audit runs from
`tools/seed/pl_snapshot.py verify` in the seed CI job. There is no runtime
oracle hook or Alloy model because ratings are fixed when the seed is built.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-SEED-01 | Every non-stub club's competition declares one explicit strength band `(high, low)` in `COMPETITIONS` with whole numbers `40 <= low <= high <= 99`; `_rating_band` has no hardcoded default, and `_club_base` contains no `80.0`, `66.0` or `76.0` literal. | A |
| C-SEED-02 | Every unmatched (`ratings_matched = 0`) player on a non-stub club has an overall inside its competition band `low <= ovr <= high` and within 3 of its club anchor, and equals the clamped anchor-plus-wobble target; anchor is `clamp(median(matched club overalls), low, high)` when the matched count is at least 5, otherwise the table-rank interpolation of `[low, high]` (midpoint when there is no table row). | A |
| C-SEED-03 | For every non-stub club with at least 5 matched players, the unmatched players' mean and median are within 3 of the anchor, and within 3 of the matched median whenever the matched median is inside the band; the shipped `data/pl_snapshot.json` and `data/pl_seed.sqlite` contain no unmatched non-stub player above their competition band ceiling. | A |
| C-SEED-04 | A ratings run is deterministic and idempotent: stub clubs' authored subs and club_base are unchanged, non-stub club_base is recomputed and never reused, re-running on the same sheet gives identical subs and ovr for every player, and `db_version` changes only with `--bump-version`; the shipped SQLite `metadata.db_version` matches the snapshot and every card re-derives from its subs. | A |
| C-SEED-05 | Every `player` row in `data/pl_snapshot.json` and `data/pl_seed.sqlite` carries a non-empty trimmed `name` (≤ 32 characters) and non-empty trimmed `full_name` with no leading/trailing whitespace, no repeated internal spaces, no control/format characters and no non-Latin script characters; every real player matched to `data/fc_sheet.csv` (`ratings_matched = 1`, including `_sheet_squad` and AFC `sheet_club` rows) carries the exact sanitized `long_name` or a clean fallback; every synthesized seed player carries a full masculine nationality-conforming `{name, full_name}` pair (`full_name` ≤ 64 characters, never initial-only, no intra-club duplicate `name` or `full_name`), no seed pool file under `tools/seed/` keeps single-letter initial arrays, and re-running `remap_ratings` is deterministic and idempotent on `full_name` as well as ratings. | A |

## Checker

```bash
python tools/constraints/check.py --domain seed_ratings --check --print-summary
python tools/constraints/domain_seed_ratings.py --prove --print-summary
```

`--prove` also runs a small ratings probe to prove `db_version` moves only on
`--bump-version`, and the C-SEED-05 name sanitizer and generator unit checks.
The GDScript seed suite `tests/test_pl_seed.gd` repeats the band, anchor and
full-name checks against `res://data/pl_seed.sqlite`.

## For agents

- Registry: `data/seed_ratings_constraints.json`; mirror: this page.
- Tier A: `tools/constraints/domain_seed_ratings.py` (`audit_snapshot`);
  `tools/seed/pl_snapshot.py verify` calls the same audit.
- Seed bands: `COMPETITIONS[cid]["strength"]` in `tools/seed/pl_snapshot.py`;
  anchor: `_club_base`; target synthesis: `tools/seed/fc_ratings.py`
  `synthesize_for`.
- Related design: [Player attributes](player-attributes), [DR-20261230-03](dr-20261230-03).
