# Season geometry constraints

The season's membership and access invariants: which clubs belong to which
league, which enter Europe and which cup pools they fill. This page is the prose
view; the machine view is `data/season_geometry_constraints.json`, and this file
is the wiki page's mirror, so both move in the same change. The checker
`python tools/constraints/domain_season_geometry.py --check --print-summary`
fails when an ID is on one side and not the other, when an ID repeats, when an
entry has neither tiers nor a deferral, or when a tier is not A, B or C.

The geometry reads club membership and competition entries but it does not own
them: the pyramid swap, the European entry regeneration and the cup pool rebuild
are the writers, and this domain only proves their result.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-GEOM-01 | Every active league competition holds exactly the club count its rules declare. Colombia (Primera A 20, Primera B 16), Uruguay (16, 14), Ecuador (16, 10) and Chile (16, 16) are calendar-year tiers held to the same count. | A, B, C |
| C-GEOM-02 | A club holds at most one live continental entry per confederation; a `drop:` row is the named exception. | A, C |
| C-GEOM-03 | A club relegated out of the deepest active tier keeps its membership: no club sits outside a known league tier. The Portuguese reserve side sent out of the closed LP2 floor is the named exception: it reads RELEGATED and lives in the lower-tier cup pool. | A, B, C |
| C-GEOM-04 | A promotion and relegation pair swaps equal sizes, and every branch of a conditional swap is equal: a direct promotion against a direct relegation, and a play-off winner against the conditional relegation (the Dutch nacompetitie, the French Ligue 2 stepladder plus Ligue 1 barrage, the Portuguese two-leg 16th-vs-eligible-LP2 play-off, the Belgian Challenger Pro League two-leg semi-finals plus two-leg final, the Scottish four-club SPFL ladder, the Norwegian OBOS-ligaen step ladder against Eliteserien's 14th, and the two independent Czech two-leg barrages (Chance Liga 15th against the second eligible Chance Národní Liga club, 14th against the third, so one, two or three clubs swap each way) are the conditional cases; a Belgian U23 side never takes a promotion or play-off place, and a senior relegated into the U23's tier stamps RELEGATED · SENIOR ARRIVES; a Greek reserve B side never takes a promotion place and a senior relegated into Super League 2 stamps RELEGATED · SENIOR ENTERED THE TIER). The Colombian, Uruguayan, Ecuadorian and Chilean calendar-year pairs swap two clubs each way directly at season end. | A, C |
| C-GEOM-05 | Cup pool membership matches the designed seeding rules: per-round counts, no double entry, real clubs (the Coupe de France's staggered Round 8 of 92 and Round of 64 of 18, the Taça de Portugal's 24/16/18 stagger, the Croky Cup's 32/16 stagger with the U23 exclusion, the Scottish Cup's 40/12 stagger and the Scottish League Cup's 22/5 UEFA-bye fields, the Greek Football Cup's 50-club stagger (14 Super League 1 clubs at the round of 32 and 36 round-one entrants including 13 eligible Super League 2 clubs, with no reserve B side), the MOL Cup's 48-club stagger (16 Chance Liga clubs at the round of 32 and 32 round-one entrants: the 14 eligible Chance Národní Liga clubs and 18 stub slots, with neither reserve B side; Czechia plays no super cup), the ÖFB-Cup's 64-club round one (12 Austrian Bundesliga clubs, the 12 eligible 2. Liga clubs and 40 Regionalliga stub slots, with none of the four reserve sides; Austria plays no super cup), the Puchar Polski's 64-club round one (18 Ekstraklasa clubs, 18 I liga clubs and 28 II/III liga stub slots), the Copa Colombia's 36-club stagger (the bottom 8 Primera B clubs at round one; 20 Primera A and 8 Primera B clubs at the round of 32), the Copa AUF Uruguay's 32-club round one (16 Primera, 14 Segunda and 2 interior stub slots), the Copa Ecuador's 32-club round one (16 Serie A, 10 Serie B and 6 Segunda Categoría stub slots), the Copa Chile's 32-club round one (16 Primera División and 16 Primera B clubs; Colombia, Uruguay, Ecuador and Chile play no super cup), and the Trophée des Champions, Supertaça, Taça da Liga, Belgian Super Cup and Superpuchar Polski two-club fields are such pools). | A, C |
| C-GEOM-06 | Cup hosting follows the round's rule: a draw round keeps the first club drawn at home whatever the tiers, only a lower round moves the lower-tier club home, a `lower_two` round moves it only when the second club drawn is two divisions lower, a `champion` round (the Superpuchar Polski) puts the club that entered as league champion at home whichever club is drawn first, and the FA Cup's first five proper rounds are marked draw. | A, B |
| C-GEOM-07 | The six nacompetitie entrants are exactly four period places plus two by place, with no ineligible, duplicate or Jong club, and every period place is substituted inside its own period. | A, B |
| C-GEOM-08 | Each association's entrants fill its access shape once each, the `playoff` slot kind is filled from the play-off winner only for the Netherlands and Austria (so a Portuguese rank-6, Belgian rank-8, Scottish live-rank, Greek rank-12 or Polish rank-15 fill reads the league table), each association reads its own cup, the UEL cup slot is unique per association (so every shipped nation's cup winner holds one slot), the Dutch cup fallback names the 5th (citing C-GEOM-02 for no double entry), and the Austrian play-off field never holds the ÖFB-Cup winner: the bye is the best Championship Group club from 4th down, the semi-final is the next Championship Group club away at the best Qualification Group club over one leg, and the bye club hosts the first leg of the two-leg final. | A |
| C-GEOM-09 | Spain is a four-tier cascade. La Liga 2 sends four down to Primera Federación and Primera Federación promotes four up (two group champions plus two cross-group ladder winners); Primera Federación sends five per group (ten) down to Segunda Federación and Segunda Federación promotes ten up (five group champions plus five ladder winners). Each adjacent pair swaps equal sizes, and a save may run any contiguous run. | A, B, C |
| C-GEOM-10 | A reserve side never shares its senior's tier and never holds a promotion or play-off place: Spain auto-drops its filial one tier when the senior enters it (and no filial enters La Liga); Portugal sends the filial out of the closed LP2 floor as RELEGATED with the reason SENIOR ENTERED THE TIER and refills the tier from below so it keeps its declared size; Belgium sends the U23 out of the playable CPL as RELEGATED with the reason SENIOR ARRIVES and runs the tier one club smaller, with no refill (and no U23 enters the Croky Cup); Greece bars its reserve B sides from promotion (a place passes down the eligible order), sends a filial out of Super League 2 as RELEGATED with the reason SENIOR ENTERED THE TIER when its senior is relegated, and refills the division to 16 from senior Gamma Ethniki stubs, with no B side promoted or added; Czechia does the same for Slavia Prague B and Baník Ostrava B in the Chance Národní Liga (no promotion or barrage place, out with SENIOR ENTERED THE TIER, refill to 16 from senior MOL Cup stubs, never a B-named stub), and Austria does the same for FC Liefering, Rapid Wien II, Sturm Graz II and Austria Wien II in 2. Liga (no promotion place, out with SENIOR ENTERED THE TIER, bottom three out as RELEGATED, refill to 16 from senior ÖFB-Cup stubs). | A |
| C-GEOM-11 | Domestic projection for final standings matches `LeaguePyramid`, `LeagueDirectSwap`, `LeaguePromotion` and `LeagueSpainPyramid` automatic movers, filial skips and cohabitation drops with zero mutation. | A |
| C-GEOM-12 | A split league partitions its locked table into disjoint bands. Band size, legs per pair and rounds per band are that league's own: every pre-split fixture has played, the bands are disjoint and exhaustive, each band's rounds stay inside the band, and no fixture crosses a band. A locked band plays no extra round. Scotland's two halves of six (five rounds, one meeting per pair), Greece's bands of four, four and six after matchday 26 (six, six and ten extra matchdays, two meetings per pair, middle band on half points rounded up), and Czechia's Chance Liga bands of six, four and six after matchday 30 (five extra matchdays in the top and bottom bands, one meeting per pair, top three seeds hosting three, the middle four locked), and Austria's Bundesliga groups of six and six after matchday 22 (ten extra matchdays, two meetings per pair, every point carried, 1–6 always above 7–12) are the proved cases. | A, B, C |
| C-GEOM-13 | Turkey's 1. Lig play-off ladder is a valid geometry: where a tier carries `turkey_playoff`, the league declares 20 clubs over 38 matchdays with two automatic promotions, five play-off places, a closed floor of four and no direct relegation, and the tier above relegates three so the ladder fills the third promotion. | A |
| C-GEOM-14 | Norway's OBOS-ligaen step ladder is a valid geometry: where a tier carries `norway_step_ladder`, the league declares 16 clubs over 30 matchdays with two automatic promotions, four play-off places, a closed floor of two and no direct relegation, and the tier above relegates two with one relegation play-off place so the ladder winner meets Eliteserien's 14th. | A |
| C-GEOM-15 | Poland's I liga play-off is a valid geometry: where a tier carries `poland_pl1`, the league declares 18 clubs over 34 matchdays with two automatic promotions, four play-off places (3rd hosts 6th and 4th hosts 5th in single-leg semi-finals, the higher regular-season seed hosts the single-leg final), a closed floor of three and no direct relegation, and the tier above relegates three so the play-off winner fills the third promotion; the play-off is skipped on an Ekstraklasa-only save. | A |
| C-GEOM-16 | A closed league is a valid geometry: where a tier carries `closed`, it declares no promotion, promotion play-off, relegation, relegation play-off, play-out or floor places, it is the only tier in its country chain and never joins a promotion or relegation pair, and its `finals` block takes six qualifiers through a single-leg elimination final (3rd hosts 6th, 4th hosts 5th), two-leg semi-finals and a single-leg grand final. | A |
| C-GEOM-17 | The Australia Cup pool is a valid geometry: where `AUC` is seeded, all 32 clubs enter the round of 32, no other round is pre-seeded, and no New Zealand club enters. | A, C |
| C-GEOM-18 | The live Finals Series is a well-formed bracket: each drawn round holds the ties its `finals` block names, seeded from the final ladder and the winners of the round before (the higher-placed club hosts a single-leg tie, the lower-placed club hosts the first leg of a two-leg tie), no round is drawn before the round ahead of it is won, every winner played the tie, and once the Grand Final is won the season records exactly one Premiers (1st on the ladder) and one Champions (the Grand Final winner); before then it records none. | A, B, C |
| C-GEOM-19 | Japan's J2 play-off is a valid geometry: where a tier carries `japan_playoff`, the league declares 20 clubs over 38 matchdays with two automatic promotions, four play-off places, a closed floor of three and no direct relegation, and the tier above relegates three; its play-off law is single-leg semi-finals (3rd hosts 6th, 4th hosts 5th) and a single-leg final hosted by the higher seed, with no extra time or penalties and the higher seed through when level after 90 minutes; a built bracket holds exactly those ties, every tie is hosted by the higher seed and won by the side ahead (the higher seed when level), and the final's winner is the promoted club. | A, B, C |
| C-GEOM-20 | Japan's cup pools are a valid geometry: where `EMPC` is seeded, every J1 and J2 club enters together in its league-entry round (the last round its rules seed: round one for the 64-club field where all clubs enter at once), any earlier seeded round holds only stub slots and no later round is pre-seeded; where `LEVC` is seeded, its 60-club field puts exactly four J1 clubs in the second round, each an AFC entrant or a previous J1 top-four finisher, and every other entrant is a J1 or J2 club or a stub slot; Japan ships no super cup. | A, B, C |
| C-GEOM-21 | The A-League Men's projected Asian places are a valid geometry: only an Australian club holds an AFC band, so a New Zealand club never does whatever its ladder place, and the league holds at most two AFC Champions League Elite places (league stage, then play-off) and one AFC Champions League Two place. | A, B, C |


Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |
| C | Alloy model at `tools/formal/season_geometry/` | CI tier 2, never the merge gate |

## The silent drift this domain fixes

Club counts, unique membership and access bands are facts spread across the
pyramid swap, the playoffs, the relegation tie, the European entry list and the
cup pools. A silent extra club, a double European entry or a cup pool that drops
a stub looks exactly like a result. The oracle reads the committed tables after
the settle and the entry regeneration and reports any id the writers break.

The deepest tier is the exception, not a breach: when a country has no active
tier below its bottom league, a relegation there changes no membership and only
the zone label reads relegation (`C-GEOM-03`). The European drop-down is the
other named exception: an eliminated club keeps its original live entry and adds
a `drop:` row in the competition below, so only non-drop rows count (`C-GEOM-02`).

## Where the rules live

- The pyramid swap and the tie: [Season](season) and [Multi-season](multi-season).
- Who enters Europe and where they drop: [UEFA club competitions](uefa-club-competitions).
- Cup pools and their seeding: [Domestic cups and supercups](domestic-cups-and-supercups).

## For agents

- Registry: `data/season_geometry_constraints.json`; mirror: this page.
- Checker: `python tools/constraints/domain_season_geometry.py --check`,
  `--plants`, `--alloy tools/formal/season_geometry/model.als`, `--oracle
  scripts/sim/league/geometry_constraints.gd`.
- Do not carry IDs in `.gd` comments; the comment ban forbids it. The registry is
  the machine view.
