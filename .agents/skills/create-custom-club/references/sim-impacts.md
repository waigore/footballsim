# Custom club simulation impacts

Plain-English map of what each choice changes in Footballsim. All numbers come
from the game data and the CLI `preview` output; when the preview and this guide
disagree, trust the live JSON.

## Identity

| Field | Game impact |
|-------|-------------|
| `name`, `short` | Shown in club lists, tables, search, fixtures and the save. Both must be non-empty. |
| `abbr` | 2–4 capital letters shown on compact rows, crest and search short-band matches. |
| `nickname`, `city` | Display copy on the club row; searchable. |
| `nation` | Must be a catalog 3-letter code. Drives the default home nationality when generating a squad (about 70% home players, the rest from abroad) and the default manager association. |

## Colours, crest and kits

- `primary`, `shorts`, `gk` are hex colours; `pattern` is one of `solid`, `halves`,
  `stripes`, `hoops`, `sash`.
- **Derived shades** (unless you supply `dark`, `light`, `text` explicitly):
  dark is the primary shirt darkened, light is lightened, and text ink is dark on
  a bright primary and white on a dark one. `preview.kits.derived_colours` reports
  the exact saved hex values.
- **Clash rule** (`Kits.clash`): two kits are too close when their luminance is
  close, with hue/saturation checks for bright colours; low-saturation kits use a
  tighter luminance check.
- **Crest**: the second colour is the shorts colour; if it clashes with the
  primary, the crest uses ink instead (`kits.crest_secondary`).
- **Away kits** (0–3, played in order): in an away match the game wears the first
  configured away kit that does not clash with the opponent’s home shirt. If none
  is clean it tries your home kit, then an automatic change kit
  (yellow/black/dark-white fallback). With no away kits configured it uses home
  unless that clashes, then the automatic change kit.
  `kits.away_kits[].clashes_home` flags kits that clash with your own home shirt;
  `kits.automatic_change_kit` is true when no away kit is configured.

## Stadium and stature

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

- **Finances** scale to the league the club is placed in: `revenue_base` is the
  league anchor × stature scale; `wage_budget` is the wage share (55%) of revenue;
  `cash` is the opening share (15% of revenue) plus a mid-table league prize;
  `reputation` comes from revenue and mid-table position (1–99).
- `preview.finances.envelope` is the range produced by the league’s smallest and
  largest seeded stadium at the default stature. `in_envelope` flags each money
  key. Club files (version 2) do not store finance overrides; overrides belong on
  league placement.
- Changing stature does not rewrite a customised squad or explicit academy
  grades; regenerate the squad or adjust academy grades deliberately.

## Tactics and style

- `formation` picks the 11 starting role slots (`catalog.formations[].roles`).
  Squad generation fills starters from those roles, then bench and youth roles.
  `second_formation` is the alternate shape.
- Style sliders (0–1): `style_possession`, `style_tempo`, `style_press`,
  `style_line`, `style_width`, `style_directness`, `style_crossing`,
  `style_aggression`. Presets set a coherent bundle plus a manager personality.
- **Pressing tier**: press below 0.35 is low (single presser), above 0.65 is high
  (anti-swarm presses), otherwise standard. A high press trigger or explicit
  `press_trigger: high` raises the tier. Starting press trigger becomes high when
  `style_press` reaches 0.72 unless explicitly set; starting marking becomes man
  when `style_aggression` reaches 0.62 unless explicitly set.
- `preview.manager` reports the active `press_trigger`, `marking`, `press_tier`
  and the two thresholds.

## Squad

- 18–35 players, at least 2 goalkeepers, unique shirt numbers 1–99, canonical roles
  (GK, RB, RCB, CB, LCB, LB, RDM, LDM, RW, CAM, LW, ST), ages 16–42, heights
  160–210 cm.
- The 34 sub-stats (1–99) are the source of truth: OVR, face stats, keeper stats
  and position come from `FCRatings`. The CLI synthesises sub-stats for a target
  OVR and recomputes everything after edits.
- Generated squads use 24 players (starters, bench, youth), tiered OVR bands around
  the stature strength, ages, heights and nationality pools. `extras.potential`
  is the development ceiling; `extras.international_reputation` at 4+ can add a
  small OVR bonus.
- **Wage split**: `MarketWages.allocate` weights each player by OVR above a floor
  of 30 and splits 96% of the annual wage budget into weekly wages rounded to
  10s. `preview.wages` shows the budget, weekly total, share used and per-player
  weekly amounts.

## Manager

| Setting | Game impact |
|---------|-------------|
| `name`, `nation`, `date_of_birth` | Manager record, contract, board and staff pages. |
| `mentality` | Starting attitude (cautious/balanced/positive); in matches it moves across a wider seven-step scale. |
| `levers` | Preferred in-match changes; active levers unlock extra or stronger reactions on top of normal match reactions. |
| `reactive` | How readily the manager responds to goals, red cards and the opponent’s changes. |
| `stubborn` | Resists tactical changes; also keeps his preferred line-up when another looks stronger. The stubbornness bar is `clamp(4 + 16×stubborn − 4×reactive − 2×risk, 0, 24)`. |
| `risk` | Above the middle he chases games with attacking shapes, high press and man marking; below it he plays safe. |
| `patience` | Shortest wait between tactical changes: 420 s (7 min) at 0.52 or below, rising to about 17 min at 1.0. `preview.manager.cadence_gap_seconds/minutes` reports the exact value. |
| `sub_style` | How early and how often he uses the bench, including multi-sub stoppages and substitution timing/batching. |
| `trait` | Short description shown on the manager page; cosmetic. |
| `press_trigger`, `marking` | Explicit starting defence settings, overriding the style thresholds above. |

## Academy

- **Facilities** and **Coaching** (1–5) add together to set how fast every player
  improves and how slowly they decline after peak. Relative to grade 3/3:
  growth multiplier is 0.70 + 0.075×(facilities−1) + 0.075×(coaching−1); decline
  multiplier is 1.15 − 0.0375×(facilities−1) − 0.0375×(coaching−1).
- **Mentoring** (1–5) speeds up developing players who have a mentor by 4% per
  mentoring point when a mentor is present. A mentor is a teammate aged 26+ in the
  same position group rated 75+, or 3+ above the player.
- **New youth potential** uses the facilities/coaching youth gap range plus the
  rare wonderkid bonus. The number and quality of youth arriving each season
  depend on club reputation, not academy grades.
- `preview.academy.effects` lists growth speed, decline after peak, new youth
  potential, mentor boost and players with a mentor now; `multipliers` gives the
  raw values and baseline comparisons.

## Validation and load paths

- `validate` runs the club schema and the existing `league-setup` predicates
  `C-SETUP-06` and `C-SETUP-07`, grouped by wizard step.
- `verify` isolates a scratch save/cache/club folder and runs the real load paths:
  store list/read, editor draft and rows, crest/kit/stature preview, league
  placement and rewrite, squad/manager/academy/finance seeding, search, save metadata,
  clean close/reopen via `CustomClubLoadCheck`, and the `league-setup` predicates
  `C-SETUP-06`, `C-SETUP-07`, `C-SETUP-09`, `C-SETUP-10`. It fails non-zero on
  broken clubs and removes all scratch files on pass or fail.
