extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_news_store")
var CACHE_DIR := TestScratch.dir("cache_news_store")
const SEED := 7452
const INDEXES := ["news_article_date_idx", "news_article_saga_idx", "news_article_ref_idx",
	"news_article_unviewed_idx", "news_article_entity_lookup_idx"]

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	assert_true(TestNewsFixture.build(SAVE_DIR, CACHE_DIR, "_news_store_pristine"),
		"the news pristine was not built")
	pristine_ready = true


func after_all() -> void:
	NewsIngest.quiet = false
	for season in opened:
		season.close()
	opened.clear()
	pristine_ready = false
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String):
	assert_true(pristine_ready, "the news store pristine was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club(index: int = 0, lowest: bool = false) -> String:
	var order := "ASC" if lowest else "DESC"
	return str(PLDatabase.row(
		"SELECT club_id FROM club_finance ORDER BY reputation %s, club_id LIMIT 1 OFFSET ?;"
		% order, [index]).get("club_id", ""))


func _player_at(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
		[club_id]).get("id", ""))


func _simple(dedupe: String, kind: String = "rumour",
		season_index: int = -1) -> Dictionary:
	var payload := {"category": "transfers", "kind": kind, "date": "2026-09-30",
		"dedupe": dedupe, "facts": NewsIngestFacts.blank(), "visual_kind": "transfer"}
	if season_index >= 0:
		payload["season_index"] = season_index
	return payload


func _trade(season: Variant, dedupe: String, kind: String = "signed",
		fee: int = 10_000_000, saga: String = "war|w1") -> Dictionary:
	var from := _club(0)
	var to := _club(1)
	var player := _player_at(from)
	var date := str(season.save.current_date())
	var facts := NewsIngestFacts.blank()
	NewsIngestFacts.player(facts, player)
	NewsIngestFacts.club(facts, "club_", to)
	NewsIngestFacts.club(facts, "from_club_", from)
	NewsIngestFacts.club(facts, "to_club_", to)
	facts["fee"] = fee
	NewsIngestFacts.seal(facts, "transfers", kind, date)
	return {"category": "transfers", "kind": kind, "date": date, "dedupe": dedupe,
		"facts": facts, "saga_key": saga, "ref_kind": "deal", "ref_id": "deal-1",
		"visual_kind": "transfer", "season_index": season.save.season_index()}


func _seed_fixture(fixture_id: String, home: String, away: String, hg: int, ag: int,
		date: String, watched: int, summary: int) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "home_club_id, away_club_id, home_goals, away_goals, status, watched, "
		+ "summary_only, stage) VALUES (?, 'PL', 1, ?, ?, ?, ?, ?, 'played', ?, ?, '');",
		[fixture_id, date, home, away, hg, ag, watched, summary])


func _orphans() -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM news_article_entity e LEFT JOIN news_article a "
		+ "ON a.id = e.article_id WHERE a.id IS NULL;").get("n", 0))


func test_a_new_save_creates_the_story_tables_and_indexes() -> void:
	var season = _fresh("schema")
	assert_true(PLDatabase.table_exists("news_article"), "news_article is missing")
	assert_true(PLDatabase.table_exists("news_article_entity"),
		"news_article_entity is missing")
	assert_eq(int(str(season.save.meta.get("db_version", "0"))), LeagueSave.SCHEMA_VERSION,
		"the save did not stamp schema %d" % LeagueSave.SCHEMA_VERSION)
	for name in INDEXES:
		assert_false(PLDatabase.row(
			"SELECT name FROM sqlite_master WHERE type = 'index' AND name = ?;",
			[name]).is_empty(), "%s is missing" % name)


func test_a_v29_save_migrates_and_keeps_existing_rows() -> void:
	var season = _fresh("migrate")
	var date := str(season.save.current_date())
	MarketNews.create(MarketNews.SIGNED, {"id": "migrate-deal",
		"season_index": season.save.season_index(), "player_id": _player_at(_club(0)),
		"from_club_id": _club(0), "to_club_id": _club(1)}, date)
	PLDatabase.execute("DROP TABLE IF EXISTS news_article;")
	PLDatabase.execute("DROP TABLE IF EXISTS news_article_entity;")
	season.save.put_meta("db_version", "29")
	var before := int(PLDatabase.row("SELECT COUNT(*) AS n FROM market_news;").get("n", 0))
	TestNewsFixture.snapshot(season, SAVE_DIR, "v29.sqlite")
	var reopened = TestNewsFixture.restore(SAVE_DIR, "migrated", "v29.sqlite")
	assert_not_null(reopened, "the v29 save did not reopen")
	assert_true(PLDatabase.table_exists("news_article"), "migration did not create news_article")
	assert_true(PLDatabase.table_exists("news_article_entity"),
		"migration did not create news_article_entity")
	assert_eq(int(str(reopened.save.meta.get("db_version", "0"))), LeagueSave.SCHEMA_VERSION,
		"migration did not stamp schema %d" % LeagueSave.SCHEMA_VERSION)
	assert_eq(int(PLDatabase.row("SELECT COUNT(*) AS n FROM market_news;").get("n", 0)),
		before, "migration dropped an existing market news row")
	reopened.close()


func test_ingest_stores_the_snapshot_seed_importance_and_entities() -> void:
	var season = _fresh("ingest")
	var payload := _trade(season, "market|test:1|signed")
	var id := NewsStore.ingest(payload)
	assert_gt(id, 0, "the article was refused")
	var row := PLDatabase.row("SELECT * FROM news_article WHERE id = ?;", [id])
	assert_eq(str(row.get("category", "")), "transfers", "wrong category")
	assert_eq(str(row.get("kind", "")), "signed", "wrong kind")
	assert_eq(str(row.get("visual_kind", "")), "transfer", "wrong visual kind")
	assert_eq(str(row.get("dedupe_key", "")), "market|test:1|signed", "wrong dedupe key")
	assert_eq(str(row.get("saga_key", "")), "war|w1", "wrong saga key")
	assert_eq(str(row.get("ref_kind", "")), "deal", "wrong ref kind")
	var facts: Dictionary = payload["facts"]
	var expected_seed := NewsSeed.of(int(str(season.save.meta.get("seed", "0"))),
		int(season.save.season_index()), "market|test:1|signed")
	assert_eq(int(row.get("seed", 0)), expected_seed, "the seed drifted")
	var expected := NewsScoring.score("signed", int(facts["max_reputation"]),
		int(facts["player_ovr"]), int(facts["fee"]), bool(facts["derby"]),
		bool(facts["followed"]))
	assert_eq(int(row.get("importance", 0)), expected, "the importance drifted")
	var parsed: Variant = JSON.parse_string(str(row.get("facts_json", "{}")))
	assert_true(parsed is Dictionary, "facts_json is not a JSON object")
	for key in NewsIngestFacts.blank().keys():
		assert_true((parsed as Dictionary).has(str(key)), "facts miss %s" % str(key))
	var pairs := {}
	for raw in PLDatabase.rows(
			"SELECT entity_kind, entity_id FROM news_article_entity WHERE article_id = ?;",
			[id]):
		pairs["%s|%s" % [str(raw["entity_kind"]), str(raw["entity_id"])]] = true
	assert_true(pairs.has("club|" + str(facts["to_club_id"])), "entity lacks buyer club")
	assert_true(pairs.has("club|" + str(facts["from_club_id"])), "entity lacks seller club")
	assert_true(pairs.has("player|" + str(facts["player_id"])), "entity lacks player")


func test_reingesting_a_key_changes_no_column() -> void:
	var season = _fresh("dedupe")
	var payload := _trade(season, "market|test:dup|signed")
	var id := NewsStore.ingest(payload)
	assert_gt(id, 0, "the first ingest was refused")
	var before := PLDatabase.row("SELECT * FROM news_article WHERE id = ?;", [id])
	var entities := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM news_article_entity WHERE article_id = ?;", [id]).get("n", 0))
	var changed := payload.duplicate(true)
	(changed["facts"] as Dictionary)["fee"] = 99_000_000
	(changed["facts"] as Dictionary)["player_name"] = "Changed"
	changed["kind"] = "blocked"
	assert_eq(NewsStore.ingest(changed), 0, "a duplicate key inserted a row")
	var after := PLDatabase.row("SELECT * FROM news_article WHERE id = ?;", [id])
	assert_eq(JSON.stringify(after, "", true), JSON.stringify(before, "", true),
		"a duplicate changed a column")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM news_article_entity WHERE article_id = ?;", [id]).get("n", 0)),
		entities, "a duplicate changed the entity rows")


func test_market_and_job_hooks_write_story_rows() -> void:
	var season = _fresh("hooks")
	var date := str(season.save.current_date())
	var from := _club(0)
	var to := _club(1)
	MarketNews.create(MarketNews.SIGNED, {"id": "hook-deal",
		"season_index": season.save.season_index(), "player_id": _player_at(from),
		"from_club_id": from, "to_club_id": to}, date)
	var market := PLDatabase.row("SELECT * FROM news_article WHERE dedupe_key = ?;",
		["market|hook-deal|signed"])
	assert_false(market.is_empty(), "the market hook wrote no article")
	assert_eq(str(market.get("category", "")), "transfers", "the market category drifted")
	assert_eq(str(market.get("kind", "")), "signed", "the market kind drifted")
	var manager := str(PLDatabase.row(
		"SELECT manager_id FROM manager ORDER BY manager_id LIMIT 1;").get("manager_id", ""))
	assert_true(JobNews.write(JobNews.SACK, date, from, manager, "", "poor run"),
		"the job news write failed")
	var job_key := "%s|%s|%s|%s|%s" % [JobNews.SACK, date, from, manager, ""]
	var job := PLDatabase.row("SELECT * FROM news_article WHERE dedupe_key = ?;",
		["job|" + job_key])
	assert_false(job.is_empty(), "the job hook wrote no article")
	assert_eq(str(job.get("category", "")), "managers", "the job category drifted")
	assert_eq(str(job.get("visual_kind", "")), "manager", "the job visual drifted")


func test_people_and_cup_draw_hooks_write_story_rows() -> void:
	var season = _fresh("people")
	var date := str(season.save.current_date())
	var club := _club(0)
	var star := _player_at(club)
	var due := date
	var injury_id := NewsIngest.from_injury(season.save, date, club, star, "muscle", 14, due)
	assert_gt(injury_id, 0, "the injury hook wrote no article")
	var injury := PLDatabase.row("SELECT * FROM news_article WHERE id = ?;", [injury_id])
	assert_eq(str(injury.get("kind", "")), "injury", "the injury kind drifted")
	assert_eq(str(injury.get("visual_kind", "")), "medical", "the injury visual drifted")
	assert_eq(str(injury.get("dedupe_key", "")),
		"injury|%s|%s|%s" % [star, date, club], "the injury dedupe key drifted")
	assert_gt(NewsIngest.from_suspension(season.save, date, club, star, "red_card", 3, "PL"),
		0, "the suspension hook wrote no article")
	var promotion := NewsIngest.from_promoted(star, club, date)
	assert_gt(promotion, 0, "the promotion hook wrote no article")
	var promo := PLDatabase.row("SELECT * FROM news_article WHERE id = ?;", [promotion])
	assert_eq(str(promo.get("category", "")), "players", "promotion category drifted")
	assert_eq(str(promo.get("kind", "")), "youth_promotion", "promotion kind drifted")
	assert_eq(str(promo.get("visual_kind", "")), "milestone", "promotion visual drifted")
	assert_gt(NewsIngest.from_cup_draw(season, "PL", "R1"), 0,
		"the cup draw hook wrote no article")
	var low := PLDatabase.row(
		"SELECT id, club_id, ovr FROM player ORDER BY ovr ASC, id LIMIT 1;")
	assert_lt(int(low.get("ovr", 100)), 80, "the lowest rated player is unexpectedly high")
	assert_eq(NewsIngest.from_injury(season.save, date, str(low.get("club_id", "")),
		str(low.get("id", "")), "knock", 7, date), 0,
		"an unfollowed low-rated injury wrote an article")


func test_the_full_match_hook_and_hat_trick_write_articles() -> void:
	var season = _fresh("match")
	var date := str(season.save.current_date())
	var home := _club(0)
	var away := _club(1)
	_seed_fixture("NEWS-STORE-M1", home, away, 5, 0, date, 1, 0)
	var scorer := _player_at(home)
	for i in range(3):
		PLDatabase.execute(
			"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, detail, "
			+ "penalty, second_yellow, own_goal) VALUES (?, ?, 'goal', ?, ?, '', 0, 0, 0);",
			["NEWS-STORE-M1", 10 + i * 15, scorer, home])
	var id := NewsIngest.from_match(season, {"id": "NEWS-STORE-M1"}, [])
	assert_gt(id, 0, "the match hook wrote no article")
	var row := PLDatabase.row("SELECT * FROM news_article WHERE id = ?;", [id])
	assert_eq(str(row.get("category", "")), "competitions", "match category drifted")
	assert_eq(str(row.get("dedupe_key", "")), "match|NEWS-STORE-M1", "match key drifted")
	var facts: Dictionary = JSON.parse_string(str(row.get("facts_json", "{}")))
	assert_eq(int(facts.get("home_goals", 0)), 5, "match facts lost the home score")
	assert_eq(int(facts.get("away_goals", 0)), 0, "match facts lost the away score")
	assert_gte((facts.get("scorers", []) as Array).size(), 3, "match facts lost scorers")
	assert_false(str(row.get("facts_json", "")).contains("null"), "match facts leaked a null")
	var record := PLDatabase.row("SELECT * FROM news_article WHERE dedupe_key = ?;",
		["record|%s|HAT-TRICK|%s" % [scorer, date]])
	assert_false(record.is_empty(), "a hat-trick wrote no record article")
	assert_eq(str(record.get("kind", "")), "record", "the hat-trick kind drifted")
	assert_eq(str(record.get("visual_kind", "")), "milestone", "the hat-trick visual drifted")


func test_fast_summary_ingests_without_telemetry() -> void:
	var season = _fresh("fast")
	var date := str(season.save.current_date())
	_seed_fixture("NEWS-STORE-F1", _club(0), _club(1), 4, 0, date, 0, 1)
	var fixture := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", ["NEWS-STORE-F1"])
	var id := NewsIngest.from_fast_match(season, fixture)
	assert_gt(id, 0, "the fast summary hook wrote no article")
	var row := PLDatabase.row("SELECT * FROM news_article WHERE id = ?;", [id])
	var facts: Dictionary = JSON.parse_string(str(row.get("facts_json", "{}")))
	assert_true(bool(facts.get("summary_only", false)), "the fast summary lost its flag")
	assert_eq((facts.get("scorers", ["x"]) as Array).size(), 0, "a fast summary carried scorers")
	assert_eq((facts.get("shots", ["x"]) as Array).size(), 0, "a fast summary carried shots")
	assert_false(str(row.get("facts_json", "")).contains("null"), "fast facts leaked a null")


func test_quiet_suppresses_ingestion() -> void:
	var season = _fresh("quiet")
	var date := str(season.save.current_date())
	NewsIngest.quiet = true
	assert_eq(NewsIngest.from_promoted(_player_at(_club(0)), _club(0), date), 0,
		"quiet let an article through")
	MarketNews.create(MarketNews.SIGNED, {"id": "quiet-deal",
		"season_index": season.save.season_index(), "player_id": _player_at(_club(0)),
		"from_club_id": _club(0), "to_club_id": _club(1)}, date)
	assert_true(PLDatabase.row("SELECT id FROM news_article WHERE dedupe_key = ?;",
		["market|quiet-deal|signed"]).is_empty(), "quiet let the market hook write")
	NewsIngest.quiet = false


func test_ingest_prunes_a_season_to_the_cap() -> void:
	var season = _fresh("cap")
	for i in range(NewsStore.SEASON_CAP + 3):
		assert_gt(NewsStore.ingest(_simple("cap|%d" % i, "rumour",
			season.save.season_index())), 0, "the cap ingest %d failed" % i)
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM news_article WHERE season_index = ?;",
		[season.save.season_index()]).get("n", 0)), NewsStore.SEASON_CAP,
		"a season passed the story cap")
	assert_eq(_orphans(), 0, "the cap left orphan entity rows")


func test_prune_drops_seasons_older_than_five() -> void:
	var season = _fresh("retention")
	var id := NewsStore.ingest(_simple("old|season0", "rumour", 0))
	assert_gt(id, 0, "the old-season article was refused")
	PLDatabase.execute(
		"INSERT INTO news_article_entity (article_id, entity_kind, entity_id) VALUES (?, ?, ?);",
		[id + 9999, "club", "ghost"])
	NewsStore.prune(5)
	assert_true(PLDatabase.row("SELECT id FROM news_article WHERE id = ?;", [id]).is_empty(),
		"prune kept a season older than five")
	assert_eq(_orphans(), 0, "prune left an orphan entity row")


func test_prune_keeps_the_anchor_and_its_saga() -> void:
	var season = _fresh("keepsaga")
	var season_index: int = int(season.save.season_index())
	var anchor := 0
	var mate := 0
	for i in range(NewsStore.SEASON_CAP + 4):
		var dedupe := "saga|%d" % i
		var saga := "war|keep" if i < 2 else ""
		var date := "2026-09-%02d" % (i % 28 + 1)
		var ok := PLDatabase.execute(
			"INSERT INTO news_article (season_index, date, category, kind, saga_key, ref_kind, "
			+ "ref_id, importance, seed, facts_json, visual_kind, viewed, dedupe_key) "
			+ "VALUES (?, ?, 'transfers', 'rumour', ?, '', '', 20, 0, '{}', 'transfer', 0, ?);",
			[season_index, date, saga, dedupe])
		assert_true(ok, "the raw article insert failed")
		if i == 0:
			anchor = int(PLDatabase.row(
				"SELECT id FROM news_article WHERE dedupe_key = ?;", [dedupe]).get("id", 0))
		elif i == 1:
			mate = int(PLDatabase.row(
				"SELECT id FROM news_article WHERE dedupe_key = ?;", [dedupe]).get("id", 0))
	var removed := NewsStore.prune(season_index, anchor)
	assert_gt(removed, 0, "prune removed nothing")
	assert_false(PLDatabase.row("SELECT id FROM news_article WHERE id = ?;",
		[anchor]).is_empty(), "prune dropped the anchor")
	assert_false(PLDatabase.row("SELECT id FROM news_article WHERE id = ?;",
		[mate]).is_empty(), "prune dropped the anchor's saga mate")
	assert_lte(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM news_article WHERE season_index = ?;",
		[season_index]).get("n", 0)), NewsStore.SEASON_CAP + 2,
		"prune kept more than the cap plus the anchored saga")
	assert_eq(_orphans(), 0, "prune left an orphan entity row")


func _table_reset(rows: Array) -> void:
	PLDatabase.execute("DELETE FROM league_table WHERE competition_id = 'PL';")
	for raw in rows:
		PLDatabase.execute(
			"INSERT INTO league_table (club_id, competition_id, season_index, played, gf, ga, "
			+ "points) VALUES (?, 'PL', 0, 10, ?, ?, ?);",
			[str(raw[0]), int(raw[2]), int(raw[3]), int(raw[1])])


func test_the_qualification_tags_and_priorities() -> void:
	var season = _fresh("tags")
	var home := _club(0, true)
	var away := _club(1, true)
	var extras: Array = []
	for i in range(4):
		extras.append(str(PLDatabase.row(
			"SELECT id FROM club WHERE competition_id = 'PL' AND id NOT IN (?, ?) "
			+ "ORDER BY id LIMIT 1 OFFSET ?;", [home, away, i]).get("id", "")))
	for club in [home, away]:
		PLDatabase.execute("UPDATE club_finance SET reputation = 50 WHERE club_id = ?;",
			[club])
	var fx := {"competition_id": "PL", "stage": "", "home_club_id": home,
		"away_club_id": away, "home_goals": 2, "away_goals": 0, "watched": 0,
		"pens_home": -1, "pens_away": -1, "extra_time": 0, "summary_only": 0}
	_table_reset([[home, 11, 5, 2], [away, 9, 4, 2], [extras[0], 8, 3, 3],
		[extras[1], 7, 2, 4], [extras[2], 6, 2, 4], [extras[3], 5, 1, 5]])
	assert_eq(str(NewsIngestTags.evaluate(season, fx, []).get("tag", "")), "NEW LEADERS",
		"a leader-changing win did not tag")
	assert_eq(NewsIngestMatch.qualify(season, fx, []), "title_swing",
		"title_swing did not qualify")
	_table_reset([[home, 9, 3, 2], [away, 10, 4, 2], [extras[0], 8, 3, 3],
		[extras[1], 7, 2, 4], [extras[2], 6, 2, 4], [extras[3], 5, 1, 5]])
	PLDatabase.execute("UPDATE club_finance SET reputation = 160 WHERE club_id = ?;", [away])
	assert_eq(str(NewsIngestTags.evaluate(season, fx, []).get("tag", "")), "UPSET",
		"a giant killing did not tag")
	assert_eq(NewsIngestMatch.qualify(season, fx, []), "upset", "an upset did not qualify")
	PLDatabase.execute("UPDATE club_finance SET reputation = 50 WHERE club_id = ?;", [away])
	fx["pens_home"] = 4
	fx["pens_away"] = 3
	assert_eq(str(NewsIngestTags.evaluate(season, fx, []).get("tag", "")), "SHOOTOUT",
		"a shootout did not tag")
	fx["pens_home"] = -1
	fx["pens_away"] = -1
	fx["extra_time"] = 1
	assert_eq(str(NewsIngestTags.evaluate(season, fx, []).get("tag", "")), "EXTRA TIME",
		"extra time did not tag")
	fx["extra_time"] = 0
	fx["home_goals"] = 1
	fx["away_goals"] = 0
	var late := [{"kind": "goal", "club_id": home, "player_id": "P1", "minute": 88,
		"own_goal": false}]
	assert_eq(str(NewsIngestTags.evaluate(season, fx, late).get("tag", "")), "LATE WINNER",
		"a late winner did not tag")
	assert_eq(NewsIngestMatch.qualify(season, fx, late), "match_result",
		"a late winner did not qualify")
	fx["home_goals"] = 3
	var hat := [
		{"kind": "goal", "club_id": home, "player_id": "P1", "minute": 10, "own_goal": false},
		{"kind": "goal", "club_id": home, "player_id": "P1", "minute": 20, "own_goal": false},
		{"kind": "goal", "club_id": home, "player_id": "P1", "minute": 30, "own_goal": false},
	]
	assert_eq(str(NewsIngestTags.evaluate(season, fx, hat).get("tag", "")), "HAT-TRICK",
		"a hat-trick did not tag")
	fx["home_goals"] = 2
	fx["away_goals"] = 1
	var comeback := [
		{"kind": "goal", "club_id": away, "player_id": "P2", "minute": 10, "own_goal": false},
		{"kind": "goal", "club_id": home, "player_id": "P1", "minute": 20, "own_goal": false},
		{"kind": "goal", "club_id": home, "player_id": "P1", "minute": 40, "own_goal": false},
	]
	assert_eq(str(NewsIngestTags.evaluate(season, fx, comeback).get("tag", "")), "COMEBACK",
		"a comeback did not tag")
	fx["home_goals"] = 1
	fx["away_goals"] = 0
	var ten_men := [
		{"kind": "goal", "club_id": home, "player_id": "P1", "minute": 20, "own_goal": false},
		{"kind": "red", "club_id": home, "player_id": "P9", "minute": 15},
	]
	assert_eq(str(NewsIngestTags.evaluate(season, fx, ten_men).get("tag", "")),
		"10-MAN WIN", "a ten-man win did not tag")
	var derby := {"competition_id": "PL", "stage": "", "home_club_id": "ENG-MUN1",
		"away_club_id": "ENG-MCI1", "home_goals": 0, "away_goals": 0, "watched": 0,
		"pens_home": -1, "pens_away": -1, "extra_time": 0, "summary_only": 0}
	assert_eq(str(NewsIngestTags.evaluate(season, derby, []).get("tag", "")), "DERBY",
		"a derby did not tag")
	assert_eq(NewsIngestMatch.qualify(season, derby, []), "match_result",
		"a derby did not qualify")
	_table_reset([[home, 0, 1, 5], [away, 19, 5, 1], [extras[0], 18, 4, 2],
		[extras[1], 17, 4, 3], [extras[2], 16, 4, 3], [extras[3], 15, 4, 3]])
	var down := NewsIngestTags._down(season, "PL")
	assert_gt(down, 0, "the PL rules carry no relegation places")
	var bottom_info := NewsIngestTags.evaluate(season, fx, [])
	assert_true(bool(bottom_info.get("bottom", false)), "a bottom club was not flagged")
	assert_eq(NewsIngestMatch.qualify(season, fx, []), "relegation_swing",
		"a relegation swing did not qualify")


func _reputation(club: String, value: int) -> void:
	PLDatabase.execute("INSERT OR REPLACE INTO club_finance (club_id, reputation, updated_on, "
		+ "season_index) VALUES (?, ?, '2026-09-01', 0);", [club, value])


func test_news_tags_and_oracle_resolve_real_club_tiers() -> void:
	var season = _fresh("real_tiers")
	for club in ["ALB-ALBR11", "ENG-ARS1", "ENG-BUX1"]:
		_reputation(club, 50)
		PLDatabase.execute(
			"UPDATE player SET ovr = 70 WHERE club_id = ?;", [club])
	var equal := {"competition_id": "UCL", "stage": "Q3", "home_club_id": "ALB-ALBR11",
		"away_club_id": "ENG-ARS1", "home_goals": 1, "away_goals": 0, "watched": 0,
		"pens_home": -1, "pens_away": -1, "extra_time": 0, "summary_only": 0}
	assert_ne(str(NewsIngestTags.evaluate(season, equal, []).get("tag", "")), "UPSET",
		"an equal-tier continental stub win minted UPSET")
	assert_false(StorylineChecks._real_gap(equal, "UPSET"),
		"the oracle invented an upset for equal-tier clubs")
	var reversed := equal.duplicate()
	reversed["home_club_id"] = "ENG-ARS1"
	reversed["away_club_id"] = "ALB-ALBR11"
	assert_ne(str(NewsIngestTags.evaluate(season, reversed, []).get("tag", "")), "UPSET",
		"a top-flight win over a tier-1 continental stub minted UPSET")
	var cup := {"competition_id": "FAC", "stage": "R4", "home_club_id": "ENG-BUX1",
		"away_club_id": "ENG-ARS1", "home_goals": 1, "away_goals": 0, "watched": 0,
		"pens_home": -1, "pens_away": -1, "extra_time": 0, "summary_only": 0}
	assert_eq(str(NewsIngestTags.evaluate(season, cup, []).get("tag", "")), "UPSET",
		"a tier-6 cup stub win lost its UPSET tag")
	assert_true(StorylineChecks._real_gap(cup, "UPSET"),
		"the oracle missed a real tier-6 cup upset")
	PLDatabase.execute("UPDATE club SET tier = 0 WHERE id = 'ALB-ALBR11';")
	assert_ne(str(NewsIngestTags.evaluate(season, equal, []).get("tag", "")), "UPSET",
		"an unknown winner tier minted UPSET")
	assert_ne(str(NewsIngestTags.evaluate(season, reversed, []).get("tag", "")), "UPSET",
		"an unknown loser tier minted UPSET")
	assert_false(StorylineChecks._real_gap(equal, "UPSET"),
		"the oracle invented an upset from an unknown winner tier")
	assert_false(StorylineChecks._real_gap(reversed, "UPSET"),
		"the oracle invented an upset from an unknown loser tier")
	assert_false(StorylineChecks._real_gap(equal, "GIANT-KILLING"),
		"the oracle invented a giant-killing from an unknown host tier")
	assert_false(StorylineChecks._real_gap(reversed, "GIANT-KILLING"),
		"the oracle invented a giant-killing from an unknown visitor tier")
	var drawn := equal.duplicate()
	drawn["away_goals"] = 1
	assert_false(StorylineChecks._real_gap(drawn, "UPSET"),
		"the oracle called a draw an upset")
	_reputation("ENG-ARS1", 250)
	PLDatabase.execute("DELETE FROM player WHERE club_id = 'ALB-ALBR11';")
	assert_true(StorylineChecks._real_gap(equal, "UPSET"),
		"the oracle missed an independent reputation upset")
