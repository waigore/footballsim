# Market sandbox

Run one market subsystem headless on a scratch save; rules live in the verb's
module
([DR-20261128-31](https://github.com/waigore/footballsim/wiki/dr-20261128-31)).

## Commands

```bash
tools/market_sim.sh <verb> [flags]
godot --headless --path . --script res://tools/market_sim.gd -- <verb> [flags]
```

Flags: `--seed`, `--clubs`, `--competition`, `--days`, `--date`, `--out`,
`--inject <reason>`, `--json`, `--keep`. A run exits `1` on a failed invariant,
injection or isolation drift. `--keep` keeps the scratch save.

The `fuzz` verb adds `--deals`, `--stop-at`, `--plant`, `--bench`,
`--lite`. One seed drives the corpus; a breach prints seed/step/replay.
`--lite` shortens the plan; `--bench` fails above 120 s.

## Plants

`constraints --plant` and `fuzz --plant` read `data/market_plants.json`, the one
known-defect corpus: name, expected `C-*`, scope, SQL, typed overrides and an
optional Alloy `broken` map. An unknown name fails closed; `--check` fails when a
plant id, name, scope or map drifts.

## Verbs

| Verb | Runs | Proves |
|------|------|--------|
| `season` | settle, archive, rollover | archives, ageing, idempotence |
| `contracts` | expiry, renewal, options | bootstrap envelope, free agency |
| `windows` | the association calendar | open and closed by date |
| `ledger` | revenue, wages, amortisation, prize | ledger kinds, currency display |
| `amort` / `ledger --amort` | one fee over N seasons | slices, sum, write-off |
| `ledger --arrears` | one club driven red, then black | flag, shortfall, clear tick |
| `deal` | one permanent move end to end | validators, commit, clearance |
| `ai` | a world season of AI deals | volume, spread, stranded clubs |
| `loan` | a loan split, trigger and return | registration, splits, caps, obligations |
| `clauses` | clause, sell-on, agent, solidarity | money beyond the fee |
| `clearance` | a cross-association move | pending freeze, failure, a clear after the window shuts |
| `register` | lists and permits | slots, homegrown, non-EU, U21, permit, freeze |
| `ffp` | the rolling measure | measure, commit cost, embargo, book, apply |
| `youth` | ageing, retirement and intake for N seasons | intake shape, exit, names |
| `news` | scripted deals build the rumour feed | rumour threshold, news kinds, cap |
| `move` | a mid-season move across a played fixture | both clubs' lines, history |
| `war` | open, join, raise, withdraw, block, resolve | lifecycle, matrix signs, fingerprint |
| `constraints` | the registry at each scope | the oracle, plants, bench |
| `fuzz` | a seeded legal corpus | Tier B determinism, replay, coverage |
| `ui-fixture` | writes a canned market save | the market UI suites world |

Each verb owns a file under `tools/market_sim/`; the CLI only parses flags.

## Isolation

Every verb declares an allowlist in `tools/market_sim/sandbox.gd`;
`MarketSandbox.loaded_modules(verb)` reads its source classes, so
`contracts` cannot load the deal engine. `tests/support/market_fixture.gd` mints
one priced pristine once per process and hands every suite a copy, so the suites
share a single build.

## What a run builds

`LeagueSeason.create` from `data/pl_seed.sqlite`; each run copies the seed into
its own directory.

## Injections

```bash
tools/market_sim.sh deal --inject clearance
tools/market_sim.sh register --inject permit
tools/market_sim.sh ffp --inject deduction
tools/market_sim.sh ffp --inject cost
```

Each `--inject` names the failure and exits `1` if it misses.

The sandbox is development tooling; players reach the same code in game.
