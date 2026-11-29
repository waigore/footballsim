# Market sandbox

Run one market subsystem headless against a scratch save. The CLI prints; rules
live in the verb's own module
([DR-20261128-31](https://github.com/waigore/footballsim/wiki/dr-20261128-31)).

## Commands

```bash
tools/market_sim.sh <verb> [flags]
godot --headless --path . --script res://tools/market_sim.gd -- <verb> [flags]
```

Flags: `--seed`, `--clubs`, `--competition`, `--days`, `--date`, `--out`,
`--inject <reason>`, `--json`, `--keep`. `--json` prints one object and nothing
else. The run exits `1` on a failed invariant, an injected failure, or an
isolation drift. `--keep` leaves the scratch save for a second look.

## Verbs

| Verb | Runs | Proves |
|------|------|--------|
| `season` | settle, archive, rollover | archives, ageing, idempotence |
| `contracts` | expiry, renewal, options | the bootstrap envelope, free agency |
| `windows` | the association calendar | open and closed by date alone |
| `ledger` | revenue, wages, amortisation, prize | ledger kinds, currency display |
| `amort` / `ledger --amort` | one fee over N seasons, then a disposal | the slices, the sum, the write-off |
| `ledger --arrears` | one club driven red, then back to black | the flag, the shortfall, the clear tick |
| `deal` | one permanent move end to end | the validators, the commit, clearance |
| `ai` | a world season of AI deals | volume, spread, mode equivalence |
| `loan` | a loan split, trigger and return | registration, splits, caps, obligations |
| `clauses` | clause, sell-on, agent, solidarity | the money beyond the fee |
| `clearance` | a cross-association move | pending, failure, the window close |
| `register` | lists and permits | slots, homegrown, non-EU, U21, permit, freeze |
| `ffp` | the rolling three-year measure | the measure, the commit cost, the embargo, the deduction |
| `youth` | ageing, retirement and intake for N seasons | the intake shape, the exit, names |
| `news` | scripted deals build the rumour feed | rumour threshold, news kinds, cap |
| `move` | a mid-season move across a played fixture | both clubs' stat lines, the history spell |
| `war` | open, join, raise, withdraw, block, resolve | the war lifecycle, matrix signs, fingerprint |
| `ui-fixture` | writes a canned market save | the market UI suites world |

Each verb owns a file under `tools/market_sim/`; `tools/market_sim.gd` only
parses flags, calls `MarketSandbox` and prints the result.

## Isolation

Every verb declares an allowlist in `tools/market_sim/sandbox.gd`, and
`MarketSandbox.loaded_modules(verb)` reads the class names the verb's source
uses. The CLI and the test suite both assert the two sets are equal, so
`contracts` cannot quietly load the deal engine. `tests/support/market_fixture.gd`
opens one sandbox in `before_all` and restores a save per test.

## What a run builds

`LeagueSeason.create` from `data/pl_seed.sqlite`; the seed stays untouched and
each run copies it into its own scratch directory.

## Injections

```bash
tools/market_sim.sh deal --inject clearance
tools/market_sim.sh register --inject permit
tools/market_sim.sh ffp --inject deduction
tools/market_sim.sh ffp --inject cost
```

Each `--inject` names the failure to prove — a closed window, `list_full`,
`homegrown_min`, `permit`, `ffp`, `clearance`, registration, the deduction or a
bonus priced against the headroom — and the run exits `1` when the injected
failure does not land.

The sandbox is development tooling; players reach the same code through the
season and club pages.
