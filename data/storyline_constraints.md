# Storyline constraints

The storyline scorer's named invariants live in one machine-readable registry,
`data/storyline_constraints.json`, and this prose mirror. Both move together.

## Shape

```json
{"version": 1,
 "predicates": [
   {"id": "C-STORY-01", "text": "…", "tiers": ["A", "B"], "scope": "pre"}
 ]}
```

- `id` matches `^C-[A-Z]+-\d{2}$`, the family token is `STORY`, and it is unique.
- `tiers` is a subset of `A`, `B`, `C`: the runtime oracle, the seeded fuzz, and
  the Alloy model (none required for this domain).

## The predicates

| ID | Predicate |
|----|-----------|
| C-STORY-01 | Pre-match tags are unique per fixture, top of the composite headline score, fact-backed, and knockout hooks reflect the tie's leg and total legs; knockout excludes league-phase and group-stage stages. |
| C-STORY-02 | Post-match tags are unique per result, top of the composite headline score, fact-backed; UPSET needs a division-tier gap, a top-11 squad-strength gap of 9.0 or more, or a reputation gap of 25 or more only when squad strength is absent, in either direction. |
| C-STORY-03 | DERBY implies a pair in the shared derby catalogue. |
| C-STORY-04 | LATE WINNER implies a decisive winning goal at minute 85 or later. |
| C-STORY-05 | 10-MAN WIN implies a winning-side red card. |
| C-STORY-06 | HAT-TRICK implies three or more non-own goals by one player. |
| C-STORY-07 | COMEBACK implies the winner trailed in the goal sequence. |
| C-STORY-08 | GIANT-KILLING / UPSET implies a division-tier gap on known positive tiers in either direction, or a top-11 squad-strength gap of 9.0 or more, or a reputation gap of 25 or more when one squad strength is zero, with truthful underdog and giant facts. |
| C-STORY-09 | Whole-day headlines and roundup stories hold one to three distinct qualifying fixtures ordered by descending composite headline_score, matching Suggest Watches, else zero. |
| C-STORY-10 | Repeated calls and reloads keep identical tags, headline_score values, headline ordering, underdog and giant facts, and stories. |
| C-STORY-11 | Pre-season friendlies emit no tag, headline, story, or suggestion. |
| C-STORY-12 | Competitive played reports carry a truthful story; friendly, forfeit and void reports carry none. |

Table-band signals read the standings only once both clubs have played: on
matchweek one every club sits on zero, so `TITLE RACE`, `TOP-4 CLASH` and
`RELEGATION` stay quiet until a played sample exists. The pre-match STREAK
copy names the club, never its raw ID.

Knockout headline hooks reflect the tie's total legs from competition round rules
and the fixture's leg number: single-leg ties keep single-match wording,
two-legged first legs say a return leg is to come, and deciding second legs say
they settle the tie. Pre-match `FINAL`, `SEMI-FINAL` and `KNOCKOUT` facts record
the fixture `leg` and total `legs`.

## Checker

```bash
python tools/constraints/check.py --domain storyline --check --print-summary
python tools/constraints/check.py --domain storyline --oracle scripts/sim/league/storyline_constraints.gd
python tools/constraints/check.py --domain storyline --self-test
```

`--check` fails when an ID is on one side and not the other, repeats, has no
tiers, or uses the wrong family token. `--oracle` fails closed when the oracle's
`DEFERRED` table disagrees with the registry. `storyline` has no plant corpus or
Alloy model; Tier A runtime oracle and Tier B seeded property fuzz live in
`tests/test_storyline_constraints.gd`.

## Dispatch

`StorylineConstraints.scan(scope, ctx)` plus inert `after_day(date, reports)`
gated by `audit_enabled`. Facade owns registry and scope dispatch;
`StorylineChecks` evaluates the raw save facts and headline bounds.

## Wiki

The wiki page `Storyline constraints` is the prose source of truth; this data
page is its mirror so the tier-1 gate can compare them offline.
