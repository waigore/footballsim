# News constraints

The News Hub story store's named invariants. The machine view is
`data/news_constraints.json`; this page mirrors the wiki page of the same name,
so both move in the same change.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-NHUB-01 | Every news_article row has a non-empty unique dedupe_key, a category in transfers/competitions/managers/players, a visual kind in transfer/match/manager/medical/trophy/milestone, importance in 0-100 equal to NewsScoring.score for its stored inputs, seed equal to NewsSeed.of(save_seed, season_index, dedupe_key), and facts_json parsing to a JSON object carrying every contract key; re-ingesting an existing dedupe key inserts no row and changes no column. | A, B |
| C-NHUB-02 | After insert the only column that ever changes is viewed (0 to 1); the snapshot columns are immutable; every news_article_entity row points to an existing article and uses an allowed entity_kind. | A, B |
| C-NHUB-03 | Each season_index holds at most NewsStore.SEASON_CAP (240) articles, no article with season_index older than current minus four remains, and zero orphan news_article_entity rows remain after pruning. | A, B |
| C-NHUB-04 | NewsQuery.unread_followed_count(save, date) equals the number of distinct unread articles linked to a followed club whose alert mask allows the kind or to a followed player, and is 0 for articles linked only to unfollowed clubs. | A, B |

## Checker

```bash
python tools/constraints/check.py --domain news --check --print-summary
python tools/constraints/check.py --domain news --oracle scripts/sim/news/news_constraints.gd
```

Tier A is `NewsConstraints.scan("store")`; Tier B is the seeded fuzz in
`tests/test_news_constraints.gd`. No Alloy tier is declared.

## For agents

- Registry: `data/news_constraints.json`; mirror: this page.
- Oracle: `scripts/sim/news/news_constraints.gd`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
