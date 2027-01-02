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
| C-NHUB-05 | NewsCopy.compose(article, stages) returns the complete output contract with a non-empty headline, a non-empty deck and body.size() >= 3 for every article category; repeated calls and save/load return byte-identical JSON; the global RNG state is unchanged before and after the call. | A, B |
| C-NHUB-06 | No generated string (headline, deck, any body paragraph, any Key Facts label/value or any timeline text) contains "<null>", "null", "None", an empty string, or a raw snake_case reason code; every proper name and number in the copy appears in the article's facts_json (or is a static template word). | A, B |
| C-NHUB-07 | A transfer saga's timeline contains every news_article row sharing that saga_key exactly once, in (date ASC, id ASC) order, with no 5-stage cap, and every stage expresses seller → buyer (from the snapshot's seller club to the snapshot's buyer club). | A, B |
| C-NHUB-08 | LeagueSeasonAdvance stops with stop "news" iff NewsQuery.has_unread(save, date) is true (unread followed-club/player articles or legacy unviewed interest_event rows); unfollowed world articles never stop CONTINUE; CONTINUE pressed on the NEWS hub marks followed alerts and legacy interest events read before advancing; finish_auto with stop "news" lands on MODE_NEWS_HUB with lens following. | A, B |
| C-NHUB-09 | Opening an article (news:open:<id>) sets only that article's viewed to 1 (never any other column or row); read/unread state survives save/load; LeagueNavStack restores news_filter and news_article_id so BACK returns to the same filtered hub; the drawer badge equals NewsQuery.unread_followed_count(save) (hidden at 0, 99+ at 100+). | A, B |

## Checker

```bash
python tools/constraints/check.py --domain news --check --print-summary
python tools/constraints/check.py --domain news --oracle scripts/sim/news/news_constraints.gd
```

Tier A is `NewsConstraints.scan("store")` for `C-NHUB-01..04`,
`NewsConstraints.scan("copy")` for `C-NHUB-05..07` and
`NewsConstraints.scan("gate")` for `C-NHUB-08..09`; Tier B is the seeded fuzz in
`tests/test_news_constraints.gd`, the unit suite in `tests/test_news_copy.gd` and
`tests/test_league_news_hub.gd`. No Alloy tier is declared.

## For agents

- Registry: `data/news_constraints.json`; mirror: this page.
- Oracle: `scripts/sim/news/news_constraints.gd`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
