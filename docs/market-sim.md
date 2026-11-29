# Market sandbox

Run one market subsystem headless, against a scratch save built from the
shipped seed. The CLI prints; every rule lives in the verb's own module
([DR-20261128-31](https://github.com/waigore/footballsim/wiki/dr-20261128-31)).

## Commands

```bash
godot --headless --path . --script res://tools/market_sim.gd -- <verb> [flags]
```

Flags: `--seed`, `--clubs`, `--days`, `--expire`, `--seasons`, `--currency`,
`--json`-style output is the printed JSON line. The run exits `1` on a failed
invariant.

## Verbs

| Verb | Runs | Proves |
|------|------|--------|
| `season` | settle, archive, rollover | archives, ageing, idempotence |
| `contracts` | expiry, renewal, options | the bootstrap envelope, free agency |
| `windows` | the association calendar | open and closed by date alone |
| `ledger` | revenue, wages, amortisation, prize | ledger kinds, currency display |
| `deal` | one permanent move end to end | the validators, the commit, clearance |
| `ai` | a world season of AI deals | volume, spread, mode equivalence |
| `loan` | a loan split, trigger and return | registration, splits, caps, obligations |
| `clauses` | clause, sell-on, agent, solidarity | the money beyond the fee |
| `clearance` | a cross-association move | pending, failure, the window close |
| `register` | lists and permits | slots, homegrown, non-EU, U21, permit, freeze |
| `ffp` | the rolling three-year measure | the measure, the embargo, the deduction |
| `youth` | ageing, retirement and intake for N seasons | the intake shape, the exit, names |
| `news` | scripted deals build the rumour feed | rumour threshold, news kinds, cap |
| `ui-fixture` | writes a canned market save | the market UI suites world |

Each verb owns a file under `tools/market_sim/`; `tools/market_sim.gd` only
parses flags, loads the verb and prints its dictionary.

## The ai, ledger and youth verbs

```bash
godot --headless --path . --script res://tools/market_sim.gd -- ai --clubs 172 --days 365
godot --headless --path . --script res://tools/market_sim.gd -- ledger --currency EUR
godot --headless --path . --script res://tools/market_sim.gd -- youth --seasons 3
```

`ai` prints a season's deal transcript; `--mode every_day` must match it and
exit `1` if a club is stranded. `ledger` posts a season of lines and prints the
club's envelope and ledger tail. `youth` ages, retires and runs each club's
intake; a fixed seed repeats the names. Money stays in pounds; `--currency`
only changes the display.

## What a run builds

`LeagueSeason.create` from `data/pl_seed.sqlite`; the seed stays untouched and
each run copies it into its own save directory.

## The deal, register and ffp verbs

```bash
godot --headless --path . --script res://tools/market_sim.gd -- deal --inject clearance
godot --headless --path . --script res://tools/market_sim.gd -- register --inject permit
godot --headless --path . --script res://tools/market_sim.gd -- ffp --inject deduction
```

`deal` runs one permanent move through the validators and one transaction.
`register` prints the club's list and one verdict per rule. `ffp` prints the
rolling measure term by term. Each `--inject` names the path to prove — a
closed window, `list_full`, `homegrown_min`, `permit`, `ffp` or clearance — and
the run exits `1` when the injected failure does not land.

The sandbox is development tooling; a player reaches the same code through the
season and the club and player pages.
