# Custom club simulation impacts

Plain-English map of what each choice changes in Footballsim, and the `preview`
key that quotes the real number. All numbers come from the game data and the
CLI `preview` output; when the preview and this guide disagree, trust the live JSON.

## Identity

| Field | Game impact | Preview key |
|-------|-------------|-------------|
| `name`, `short` | Shown in club lists, tables, search, fixtures and the save. Both must be non-empty. | `target.competition_id` (preview context) |
| `abbr` | 2–4 capital letters shown on compact rows, crest and search short-band matches. | — |
| `nickname`, `city` | Display copy on the club row; searchable. | — |
| `nation` | Must be a catalog code (`catalog.data.coded_codes`). Drives the default home nationality when generating a squad (about 70% home players, the rest from abroad) and the default manager association. | — |

## Colours, crest and kits

- `primary`, `shorts`, `gk` are hex colours; `pattern` is one of `solid`, `halves`,
  `stripes`, `hoops`, `sash`.
- **Derived shades** (unless you supply `dark`, `light`, `text` explicitly):
  dark is the primary shirt darkened, light is lightened, and text ink is dark on
  a bright primary and white on a dark one. `colours.derived` reports the exact
  six saved hex values (`color`, `color_dark`, `color_light`, `shorts`,
  `gk_color`, `text_color`).
- **Clash rule** (`Kits.clash`): two kits are too close when their luminance is
  close, with hue/saturation checks for bright colours; low-saturation kits use a
  tighter luminance check. `colours.home_clash` reports whether home shirt and
  shorts clash.
- **Crest**: `colours.crest_second` is the shorts colour, replaced by
  `Kits.ink(primary)` when home shirt and shorts clash.
- **Away kits** (0–3, played in order): in an away match the game wears the first
  configured away kit that does not clash with the opponent’s home shirt. If none
  is clean it tries your home kit, then an automatic change kit (yellow/black/
  dark-white fallback). With no away kits configured it uses home unless that
  clashes, then the automatic change kit. `colours.away_kits[].clashes_with_home`
  flags kits that clash with your own home shirt and its `warning` carries the
  Step 2 warning text.

## Stadium, stature and finances

- Stadium `capacity` must be 400–120000 seats. The league revenue anchor is gate
  income from capacity × home fixtures × ticket price × league revenue multiplier.
- **Stature** multiplies that anchor and sets defaults:

| Stature | Revenue scale | Default capacity | Squad target OVR | Academy defaults |
|---------|---------------|------------------|------------------|------------------|
| `minnow` | 0.65× | 6,000 | 62 | 1 |
| `modest` | 0.85× | 15,000 | 68 | 2 |
| `established` | 1.0× | 28,000 | 74 | 3 |
| `contender` | 1.15× | 45,000 | 80 | 4 |
| `giant` | 1.35× | 65,000 | 85 | 5 |

- **Finances** scale to the league the club is placed in: `finances.computed`
  reports `revenue_base`, `wage_budget` (55% of revenue), `cash` (opening share
  plus a mid-table league prize) and `reputation` (from revenue and mid-table
  position, 1–99).
- `finances.envelope` is the range produced by the league’s smallest and largest
  seeded stadium at the default stature. `finances.within_envelope` flags each
  money key. Club files (version 2) do not store finance overrides; overrides
  belong on league placement.
- Changing stature does not rewrite a customised squad or explicit academy
  grades; regenerate the squad or adjust academy grades deliberately.

## Tactics and style

- `formation` picks the 11 starting role slots (`catalog.data.formations[].roles`).
  Squad generation fills starters from those roles, then bench and youth roles.
  `second_formation` is the alternate shape. `squad.formation_groups` shows the
  formation’s need per group beside `squad.groups` (current depth).
- Style sliders (0–1): `style_possession`, `style_tempo`, `style_press`,
  `style_line`, `style_width`, `style_directness`, `style_crossing`,
  `style_aggression`. Style presets set a coherent bundle and the formation;
  manager presets set the manager personality and never touch the style.
- **Pressing tier**: `manager.pressing.tier` is `low` when `press < 0.35` and the
  trigger is not `high`, `high` when `press > 0.65` or trigger is `high`, else
  `standard`. `manager.pressing.anti_swarm_at_deep_zone` reports whether the
  anti-swarm press applies at the deep-zone element under
  `MatchPressBudget.of(...)`. Starting press trigger becomes `high` at
  `style_press` 0.72 unless explicitly set; starting marking becomes `man` at
  `style_aggression` 0.62 unless explicitly set.

## Squad

- 18–35 players, at least 2 goalkeepers, unique shirt numbers 1–99, canonical roles
  (GK, RB, RCB, CB, LCB, LB, RDM, LDM, RW, CAM, LW, ST), ages 16–42, heights
  160–210 cm.
- The 34 sub-stats (1–99) are the source of truth: OVR, face stats, keeper stats
  and position come from `FCRatings`. The CLI synthesises sub-stats for a target
  OVR and recomputes everything after edits.
- `squad.count`, `squad.keepers`, `squad.groups`, `squad.average_ovr`,
  `squad.age` (min/max/average) and `squad.growth_bands` (GROWING/PEAK/DECLINING
  via `DevelopmentCurve.band(age, DevelopmentSeed.mean_peak_age(role))`) report
  the squad overview.
- **Wage split**: `MarketWages.allocate` weights each player by OVR above a floor
  of 30 and splits 96% of the annual wage budget into weekly wages rounded to
  10s. `squad.wages` reports `budget`, `weekly_total`, `weekly_min`,
  `weekly_max`, `top_earner {name, weekly}` and `by_player` rows
  `{id, name, role, ovr, weekly}`.

## Manager

| Setting | Game impact | Preview key |
|---------|-------------|-------------|
| `name`, `nation`, `date_of_birth` | Manager record, contract, board and staff pages. | — |
| `mentality` | Starting attitude (cautious/balanced/positive); in matches it moves across a wider seven-step scale. | — |
| `levers` | Preferred in-match changes; active levers unlock extra or stronger reactions on top of normal match reactions. | — |
| `reactive`, `stubborn`, `risk` | Personality controls; `stubborn` resists tactical changes and keeps the preferred line-up. | `manager.stubbornness_bar` (`clamp(4 + 16×stubborn − 4×reactive − 2×risk, 0, 24)`) |
| `patience` | Shortest wait between tactical changes: 420 s (7 min) at 0.52 or below, rising to about 17 min at 1.0. | `manager.cadence_seconds` |
| `sub_style` | How early and often he uses the bench, including multi-sub stoppages and substitution timing/batching. | — |
| `trait` | Short description shown on the manager page; cosmetic. | — |
| `press_trigger`, `marking` | Explicit starting defence settings, overriding the style thresholds. | `manager.pressing.press`, `press_trigger`, `tier`, `anti_swarm_at_deep_zone` |

## Academy

- **Facilities** and **Coaching** (1–5) add together to set how fast every player
  improves and how slowly they decline after peak. Relative to grade 3/3:
  growth multiplier is `0.70 + 0.075×(facilities−1) + 0.075×(coaching−1)` and
  decline multiplier is `1.15 − 0.0375×(facilities−1) − 0.0375×(coaching−1)`;
  `preview.academy.growth_multiplier`, `decline_multiplier` and
  `growth_speed`/`decline_after_peak` report them.
- **Mentoring** (1–5) speeds up developing players who have a mentor by 4% per
  mentoring point when a mentor is present; `preview.academy.mentor_multiplier`,
  `mentor_boost` and `players_with_mentor` report it. A mentor is a teammate aged
  26+ in the same position group rated 75+, or 3+ above the player.
- **New youth potential** uses the facilities/coaching youth gap range plus the
  rare wonderkid bonus (`preview.academy.new_youth_potential`). How many youth
  arrive each season depends on club reputation, not academy grades.

## Validation and load paths

- `validate` runs the club schema and `C-SETUP-06`/`C-SETUP-07`, grouped by
  wizard step, and returns `constraints`.
- `verify` isolates scratch store/save/cache folders and runs the real load paths:
  store list/read, editor draft and rows, league placement and rewrite,
  squad/manager/academy/finance seeding, search, save metadata, clean close/reopen
  via `CustomClubLoadCheck`, and `C-SETUP-06`, `C-SETUP-07`, `C-SETUP-09` and
  `C-SETUP-10`. It reports `stages.store`, `stages.editor`, `stages.season`,
  `stages.reload`, `constraints`, `scratch` and `untouched`; it fails non-zero on
  broken clubs and removes all scratch files on pass or fail unless `--keep`.
