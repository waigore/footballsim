# Season geometry Alloy model

The Tier C proof for the season-geometry constraint registry. The model lives
here, at `tools/formal/season_geometry/`, and runs on CI tier 2 only.

## Scope

`model.als` declares these predicates and checks them at a finite scope:

| Predicate | Signature or assert |
|-----------|---------------------|
| C-GEOM-01 | `ge01`, `C_GEOM_01` |
| C-GEOM-02 | `ge02`, `C_GEOM_02` |
| C-GEOM-03 | `ge03`, `C_GEOM_03` |
| C-GEOM-04 | `ge04`, `C_GEOM_04` |
| C-GEOM-05 | `ge05`, `C_GEOM_05` (a `Cup` seats each entrant once and its rounds; an `IsraeliCup` seats its `IPL` and `IL2` clubs and `ISR` stubs disjointly in round one) |
| C-GEOM-09 | `ge09`, `C_GEOM_09` (a `SpainLink extends Link` carries the Spanish cascade's equal-size pair) |
| C-GEOM-29 | `ge29`, `C_GEOM_29` (an `ItalyLink extends Link` carries the Italian cascade's equal-size pair) |
| C-GEOM-12 | `ge12`, `C_GEOM_12` (a `SplitLeague extends League` carries the locked halves and an optional mid band; an `IsraeliSplit extends SplitLeague` carries the asymmetric 6/8 ten-and-seven-round `IPL` bands and the 8/8 seven-round `IL2` bands) |
| C-GEOM-17 | `ge17`, `C_GEOM_17` (an `AusCup extends Cup` admits no `NzClub extends Club`) |
| C-GEOM-18 | `ge18`, `C_GEOM_18` (a `Finals` series over `Tie`s crowns at most one Champion, a tie winner played it) |
| C-GEOM-19 | `ge19`, `C_GEOM_19` (a level `J2Tie` keeps the higher seed through; a `JSwap` moves three for three and never the closed floor) |
| C-GEOM-20 | `ge20`, `C_GEOM_20` (an `EmperorCup` round before its league-entry round holds only `StubClub`s; `LevainCup` byes are at most four top-flight clubs) |
| C-GEOM-21 | `ge21`, `C_GEOM_21` (an `AsianBand` has no `NzClub` holder) |
| C-GEOM-22 | `ge22`, `C_GEOM_22` (a `KTie extends Tie` opens at the lower-tier club and a level aggregate goes to the shoot-out, never away goals) |
| C-GEOM-23 | `ge23`, `C_GEOM_23` (a `KorCup extends Cup` seeds every K League 1 and K League 2 club and its stub slots once in the round of 32) |
| C-GEOM-24 | `ge24`, `C_GEOM_24` (a `Chain` seats each `League` at most once and is never empty; every `Link` sits in one chain with exactly one `SettlePath`) |
| C-GEOM-25 | `ge25`, `C_GEOM_25` (the `SplitBand`s of one `League` are disjoint and cover its members; every `SplitMatch` pairs two clubs of its band; a `SplitCarry` halves its regular points rounded up when the rules halve points, otherwise carries them whole) |
| C-GEOM-26 | `ge26`, `C_GEOM_26` (a `SourcedCup extends Cup` seats every member of its named leagues and no entrant beyond them, its invited clubs and one winner slot) |
| C-GEOM-28 | `ge28`, `C_GEOM_28` (a `SwissRef` keeps the cross-border club in the Swiss leagues, never in the Swiss Cup or a SUI place, in the Liechtenstein slot, and never Swiss champion) |
| C-GEOM-30 | `ge30`, `C_GEOM_30` (a `ScottishLower extends Link` seats the upper 9th and the lower 2nd–4th in a conditional four-club bracket and swaps one club each way only on a lower-tier final win) |

Signatures: `League` (active bit, declared and actual member sets), `Cup`
(entrants and a club-to-round relation), `Continental`, `Club` (league and
European memberships), `Round`, `Link` (a pyramid pair with its promotes and
relegates sets), `SpainLink` (a `Link` for the Spanish cascade; it inherits
`Link`, so the C-GEOM-04 fact already covers it and `ge09` restates the
equal-size pair for C-GEOM-09), `ItalyLink` (a `Link` for the Italian cascade,
covered by the same `ge29` equal-size pair for C-GEOM-29), `SplitLeague` (a `League` with its locked top
and bottom halves, plus an optional mid band, for C-GEOM-12) and `AsianBand` (a
band whose holders are never a `NzClub`, for C-GEOM-21). Raise a bound only when
a predicate needs it, and record the reason here. `KTie` and `KorCup` are
subsignatures, so they fit inside the `Tie` and `Cup` bounds every check already
names. `Chain` is new with C-GEOM-24 and `SplitBand`/`SplitMatch`/`SplitCarry` with C-GEOM-25,
so every check names their bounds. `ScottishLower extends Link` carries the
SPFL lower play-off facts (upper 9th, lower 2nd–4th, lower win) for C-GEOM-30.
`SwissRef` carries the Swiss cross-border facts (the Liechtenstein club, Swiss
Cup entrants, SUI picks, the Liechtenstein slot and the champion) for C-GEOM-28.
`IsraeliCup extends Cup` carries the Israel State Cup's 64-club round-one pool
(14 `IPL`, 16 `IL2` and 34 `ISR` stubs) for C-GEOM-05.
`IsraeliSplit extends SplitLeague` carries Israel's asymmetric `IPL` 6/8 split
(ten Championship rounds and seven Relegation rounds) and `IL2` 8/8 split
(seven rounds each) for C-GEOM-12.

## Broken variants

Each variant removes one fact. CI requires a counterexample; a variant with no
counterexample fails the job.

| Variant | Predicate |
|---------|-----------|
| `broken/membership_count.als` | C-GEOM-01 |
| `broken/double_european_entry.als` | C-GEOM-02 |
| `broken/two_league_membership.als` | C-GEOM-03 |
| `broken/unbalanced_pyramid.als` | C-GEOM-04 |
| `broken/spain_unbalanced.als` | C-GEOM-09 |
| `broken/italy_unbalanced.als` | C-GEOM-29 |
| `broken/cup_double_entry.als` | C-GEOM-05 |
| `broken/split_cross_half.als` | C-GEOM-12 |
| `broken/nz_cup_entrant.als` | C-GEOM-17 |
| `broken/two_champions.als` | C-GEOM-18 |
| `broken/j2_level_lower_seed.als` | C-GEOM-19 |
| `broken/levain_outsider_bye.als` | C-GEOM-20 |
| `broken/nz_asian_band.als` | C-GEOM-21 |
| `broken/kleague_away_goals.als` | C-GEOM-22 |
| `broken/korea_cup_outsider.als` | C-GEOM-23 |
| `broken/pyramid_link_double_seat.als` | C-GEOM-24 |
| `broken/rules_split_cross_band.als` | C-GEOM-25 |
| `broken/rules_split_bad_carry.als` | C-GEOM-25 |
| `broken/sourced_cup_outsider.als` | C-GEOM-26 |
| `broken/swiss_cross_border.als` | C-GEOM-28 |
| `broken/israel_cup_field.als` | C-GEOM-05 |
| `broken/israel_split_band.als` | C-GEOM-12 |
| `broken/scottish_lower_swap.als` | C-GEOM-30 |

## Tier B

`tests/test_season_geometry_constraints.gd` carries the seeded corpus behind the
Tier B claim for C-GEOM-01 and C-GEOM-03 as its fuzz tail: it draws balanced
membership swaps from a
fixed seed and asserts the membership count and the known-tier membership hold,
then proves an unbalanced move is caught. It runs on CI tier 2, never the merge
gate. `tests/test_finals_bracket_geometry.gd` carries the C-GEOM-18 tail: it draws
seeded ladders and results, builds the Finals Series the rules imply, asserts the
oracle reads it clean, then flips a host, seats an outsider as a winner, adds a
second Champion and moves the Premiers, and asserts each drift is caught.
`tests/test_japan_geometry.gd` carries the C-GEOM-19 and C-GEOM-20 tails: seeded
J2 play-off scores build brackets the law implies, and seeded pool mutations move
clubs across the Emperor's and Levain Cup rounds; each drift is caught.

`tests/test_afc_band_geometry.gd` carries the C-GEOM-21 tail: it draws seeded
ladders with Australian and New Zealand clubs, seats the Asian bands, asserts
the oracle reads the projection clean, then seats a band on a New Zealand club
or adds a second ACL Two place and asserts each drift is caught.
`tests/test_korea_geometry.gd` carries the C-GEOM-22 and C-GEOM-23 tail: seeded
scorelines build K League play-off brackets the oracle must read clean before a
flipped host, an away-goals winner and a moved club are caught.
`tests/test_pyramid_links.gd` carries the C-GEOM-24 tail: seeded random link
sets resolve onto random chains, the oracle reads every resolved registry clean,
then a doubled seat, an empty chain and a refused link are each caught.
`tests/test_rules_split.gd` carries the C-GEOM-25 tail: seeded band sizes,
legs and full/halved carry rules build clean post-split fields the oracle reads
clean, then a cross-band fixture, a missing fixture, a doubled seat and a wrong
halved carry are each caught.
`tests/test_sourced_cup_geometry.gd` carries the C-GEOM-26 tail: seeded source
lists resolve into pools the oracle reads clean, then a dropped league club and
an unexplained outsider are each caught.
`tests/test_scotland_pyramid.gd` carries the C-GEOM-30 tail: seeded draws build
clean SPFL lower brackets the oracle reads clean, then a drifted lower play-off
place is caught.

## Run

```bash
python tools/formal/alloy_check.py --jar /path/to/alloy.jar \
  --model tools/formal/season_geometry/model.als \
  --broken-from data/season_geometry_plants.json
```

The drift gate is
`python tools/constraints/check.py --domain season_geometry --check --alloy tools/formal/season_geometry/model.als`.
It fails when a tier-C registry ID is missing from the model, when the model
declares an ID the registry does not hold, or when a model assert carries no ID.
