# Development constraints

The player-development and academy invariants. The machine view is
`data/development_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-DEV-01 | Given identical save state, seed and month key the monthly development tick produces byte-identical sub-stats, face bars and overall, and re-running the same month key is a no-op. | A, B, C |
| C-DEV-02 | After every tick all 34 sub-stats are integers in 1..99, outfield gloves are untouched, and no upward tick passes the stored sub_ceiling. | A, B, C |
| C-DEV-03 | After every tick each player's stored face bars and overall equal `FCRatings.card(subs, role, intl_rep)`. | A, B |
| C-DEV-04 | Every peak age sits in 23..33 for outfielders or 25..35 for keepers, every club grade is 1..5, and all 34 sub-stats map to exactly one of the five stat families. | A, B, C |
| C-DEV-05 | No academy player appears in a matchday XI, senior squad query, senior registration, senior 25 slot tally, active senior contract or AI shortlist. | A, B, C |
| C-DEV-06 | Promotion flips roster from academy to senior atomically once per action, writes a senior contract and a valid domestic registration, and refuses a second promotion of an already-senior player. | A, B, C |
| C-DEV-07 | Youth intake always writes roster academy, squad academy, homegrown provenance at the generating club, a development row, and no senior registration or contract. | A, B, C |
| C-DEV-08 | For every archetype key, the deterministic archetype example generator returns identical curves across repeated calls, uses valid peak-age (23..33 outfield) and club-grade (1..5) inputs, keeps every point's 34 sub-stats integers in 1..99 with outfield gloves frozen and no sub-stat above its archetype ceiling, and matches `FCRatings.card` for every plotted OVR. | A, B |
| C-DEV-09 | For every horizon and player state, the development projection emits the unstepped starting sub-stats at `from_age` and matches running 12 noiseless monthly `step_sub` ticks per year at 1/12-year increments; free-agent projections never grow before the peak, never apply mentoring and decline at `FREE_AGENT_DOWN`; and projected card overalls use half-up integer sub-stats in 1..99 with outfield gloves frozen and the player's stored international reputation. | A, B |
