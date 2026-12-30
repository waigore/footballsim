extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_news_constraints")
var CACHE_DIR := TestScratch.dir("cache_news_constraints")
const SEED := 7452
const KINDS := [
	["transfers", "signed"], ["transfers", "rumour"], ["transfers", "bid_raised"],
	["competitions", "match_result"], ["competitions", "cup_final"],
	["managers", "sack"], ["players", "injury"], ["players", "milestone"],
	["players", "youth_promotion"], ["players", "record"],
]
const VISUALS := ["transfer", "match", "manager", "medical", "trophy", "milestone"]

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	NewsConstraints.assert_on_breach = false
	assert_true(TestNewsFixture.build(SAVE_DIR, CACHE_DIR, "_news_constraints_pristine"),
		"the news pristine was not built")
	pristine_ready = true


func after_all() -> void:
	NewsConstraints.assert_on_breach = true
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
	assert_true(pristine_ready, "the news constraints pristine was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club_id(index: int) -> String:
	return str(PLDatabase.row(
		"SELECT club_id FROM club_finance ORDER BY club_id LIMIT 1 OFFSET ?;",
		[index]).get("club_id", ""))


func _player_id(index: int) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player ORDER BY id LIMIT 1 OFFSET ?;", [index]).get("id", ""))


func _breached(report: Dictionary, raw_id: String) -> bool:
	for raw in report.get("breaches", []):
		if str((raw as Dictionary).get("id", "")) == raw_id:
			return true
	return false


func _clean_payload(season: Variant, dedupe: String, club: String = "C-A",
		player: String = "P-A", kind: String = "signed") -> Dictionary:
	var date := str(season.save.current_date())
	var facts := NewsIngestFacts.blank()
	facts["club_id"] = club
	facts["player_id"] = player
	facts["date"] = date
	NewsIngestFacts.seal(facts, "transfers", kind, date)
	return {"category": "transfers", "kind": kind, "date": date, "dedupe": dedupe,
		"facts": facts, "ref_kind": "club", "ref_id": club, "visual_kind": "transfer",
		"season_index": season.save.season_index()}


func test_the_registry_and_mirror_list_the_four_predicates() -> void:
	var text := FileAccess.get_file_as_string("res://data/news_constraints.json")
	var doc: Variant = JSON.parse_string(text)
	assert_true(doc is Dictionary, "the news registry is not JSON")
	var ids: Array = []
	for raw in (doc as Dictionary).get("predicates", []):
		var entry: Dictionary = raw
		ids.append(str(entry.get("id", "")))
		assert_eq(str(entry.get("scope", "")), "store", "a predicate scope drifted")
		assert_eq(str(entry.get("owner", "")), "news", "a predicate owner drifted")
		assert_eq(entry.get("tiers", []), ["A", "B"], "a predicate lost its tiers")
	assert_eq(ids, ["C-NHUB-01", "C-NHUB-02", "C-NHUB-03", "C-NHUB-04"],
		"the predicate ids drifted")
	var page := FileAccess.get_file_as_string("res://data/news_constraints.md")
	for raw_id in ids:
		assert_string_contains(page, str(raw_id), "%s missing from the mirror" % str(raw_id))
	assert_eq(NewsConstraints.SCOPES, ["store"], "the oracle scopes drifted")
	assert_true(NewsConstraints.DEFERRED.is_empty(), "the oracle defers an id")
	_fresh("registry")
	var report := NewsConstraints.scan("store")
	assert_true(bool(report.get("ok", false)), "the clean store failed")
	assert_false(bool(NewsConstraints.scan("missing").get("ok", true)),
		"an unknown scope passed")


func test_the_store_oracle_catches_each_plant() -> void:
	var season = _fresh("plants")
	var save = season.save
	var payload := _clean_payload(season, "plant|1", "C-B")
	var id := NewsStore.ingest(payload)
	assert_gt(id, 0, "the clean article was refused")
	assert_true(bool(NewsConstraints.scan("store").get("ok", false)), "the clean store failed")
	var row := PLDatabase.row("SELECT * FROM news_article WHERE id = ?;", [id])
	var seed := int(row.get("seed", 0))
	PLDatabase.execute("UPDATE news_article SET seed = ? WHERE id = ?;", [seed + 1, id])
	assert_true(_breached(NewsConstraints.scan("store"), "C-NHUB-01"), "a bad seed passed")
	PLDatabase.execute("UPDATE news_article SET seed = ? WHERE id = ?;", [seed, id])
	PLDatabase.execute("UPDATE news_article SET category = 'bogus' WHERE id = ?;", [id])
	assert_true(_breached(NewsConstraints.scan("store"), "C-NHUB-01"), "a bad category passed")
	PLDatabase.execute("UPDATE news_article SET category = 'transfers' WHERE id = ?;", [id])
	PLDatabase.execute("UPDATE news_article SET importance = 999 WHERE id = ?;", [id])
	assert_true(_breached(NewsConstraints.scan("store"), "C-NHUB-01"), "bad importance passed")
	PLDatabase.execute("UPDATE news_article SET importance = ? WHERE id = ?;",
		[int(row.get("importance", 0)), id])
	PLDatabase.execute("UPDATE news_article SET facts_json = '{}' WHERE id = ?;", [id])
	assert_true(_breached(NewsConstraints.scan("store"), "C-NHUB-01"), "empty facts passed")
	PLDatabase.execute("UPDATE news_article SET facts_json = ? WHERE id = ?;",
		[str(row.get("facts_json", "{}")), id])
	assert_true(bool(NewsConstraints.scan("store").get("ok", false)), "restoring did not clear")
	PLDatabase.execute(
		"INSERT INTO news_article_entity (article_id, entity_kind, entity_id) "
		+ "VALUES (999999, 'club', 'C-X');")
	assert_true(_breached(NewsConstraints.scan("store"), "C-NHUB-02"),
		"an orphan entity passed")
	assert_true(_breached(NewsConstraints.scan("store"), "C-NHUB-03"),
		"an orphan entity passed retention")
	PLDatabase.execute("DELETE FROM news_article_entity WHERE article_id = 999999;")
	PLDatabase.execute(
		"INSERT INTO news_article_entity (article_id, entity_kind, entity_id) "
		+ "VALUES (?, 'bogus', 'C-X');", [id])
	assert_true(_breached(NewsConstraints.scan("store"), "C-NHUB-02"),
		"a bad entity kind passed")
	PLDatabase.execute("DELETE FROM news_article_entity WHERE entity_kind = 'bogus';")
	PLDatabase.execute(
		"INSERT INTO news_article (season_index, date, category, kind, importance, seed, "
		+ "facts_json, visual_kind, viewed, dedupe_key) VALUES (-5, '2026-09-30', "
		+ "'transfers', 'rumour', 20, 0, '{}', 'transfer', 0, 'old|season');")
	assert_true(_breached(NewsConstraints.scan("store"), "C-NHUB-03"),
		"an old season row passed")
	PLDatabase.execute("DELETE FROM news_article WHERE dedupe_key = 'old|season';")
	PLDatabase.execute("INSERT OR IGNORE INTO league_interest (club_id) VALUES ('C-A');")
	var unread := NewsStore.ingest(_clean_payload(season, "plant|2", "C-A"))
	assert_gt(unread, 0, "the followed article was refused")
	assert_eq(NewsQuery.unread_followed_count(save, str(save.current_date())), 1,
		"the followed article was not counted")
	assert_true(bool(NewsConstraints.scan("store").get("ok", false)),
		"a followed unread article breached")
	LeagueInterestAlerts.set_mask(save, "C-A", 0)
	assert_eq(NewsQuery.unread_followed_count(save, str(save.current_date())), 0,
		"a disallowed alert mask still counted")
	assert_true(bool(NewsConstraints.scan("store").get("ok", false)),
		"a masked article breached")
	LeagueInterestAlerts.set_mask(save, "C-A", LeagueInterestAlerts.DEFAULT_MASK)
	assert_eq(NewsQuery.unread_followed_count(save, str(save.current_date())), 1,
		"the default mask did not count the article")
	NewsQuery.mark_viewed(save, unread)
	assert_eq(NewsQuery.unread_followed_count(save, str(save.current_date())), 0,
		"marking the article read kept the count")


func test_a_season_above_cap_breaches_retention() -> void:
	var season = _fresh("cap")
	var columns := ["season_index", "date", "category", "kind", "saga_key", "ref_kind",
		"ref_id", "importance", "seed", "facts_json", "visual_kind", "viewed", "dedupe_key"]
	var rows: Array = []
	for i in range(NewsStore.SEASON_CAP + 1):
		rows.append([0, "2026-09-30", "transfers", "rumour", "", "", "", 20, 0, "{}",
			"transfer", 0, "bulk|%d" % i])
	PLDatabase.insert_many("news_article", columns, rows, "IGNORE")
	var report := NewsConstraints.scan("store")
	assert_true(_breached(report, "C-NHUB-03"), "an over-cap season passed")
	assert_true(bool(report.get("ok", false)) == false, "the scan stayed clean over cap")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM news_article WHERE season_index = 0;").get("n", 0)),
		NewsStore.SEASON_CAP + 1, "the bulk insert did not land")
	PLDatabase.execute("DELETE FROM news_article WHERE dedupe_key LIKE 'bulk|%';")
	assert_true(bool(NewsConstraints.scan("store").get("ok", false)),
		"the clean store did not recover")


func test_a_seeded_fuzz_sequence_never_breaches_and_survives_reload() -> void:
	var season = _fresh("fuzz")
	var save = season.save
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var clubs: Array = []
	var players: Array = []
	for i in range(6):
		clubs.append(_club_id(i))
		players.append(_player_id(i))
	var keys: Array = []
	var by_key := {}
	var ids: Array = []
	for step in range(70):
		var reused := not keys.is_empty() and rng.randf() < 0.25
		var dedupe := str(keys[rng.randi_range(0, keys.size() - 1)]) if reused \
			else "fuzz|%d" % step
		var pair: Array = KINDS[rng.randi_range(0, KINDS.size() - 1)]
		var date := str(save.current_date())
		var facts := NewsIngestFacts.blank()
		var club := str(clubs[rng.randi_range(0, clubs.size() - 1)])
		var other := str(clubs[rng.randi_range(0, clubs.size() - 1)])
		var player := str(players[rng.randi_range(0, players.size() - 1)])
		facts["club_id"] = club
		facts["other_club_id"] = other
		facts["player_id"] = player
		facts["fee"] = rng.randi_range(0, 60) * 1_000_000
		facts["player_ovr"] = rng.randi_range(40, 95)
		facts["date"] = date
		NewsIngestFacts.seal(facts, str(pair[0]), str(pair[1]), date)
		var payload := {"category": str(pair[0]), "kind": str(pair[1]), "date": date,
			"dedupe": dedupe, "facts": facts, "saga_key": "" if rng.randf() < 0.6 else "war|f",
			"ref_kind": "club", "ref_id": club,
			"visual_kind": str(VISUALS[rng.randi_range(0, VISUALS.size() - 1)]),
			"season_index": save.season_index()}
		if reused:
			var before := PLDatabase.row(
				"SELECT * FROM news_article WHERE dedupe_key = ?;", [dedupe])
			assert_eq(NewsStore.ingest(payload), 0,
				"a repeated key inserted at step %d" % step)
			var after := PLDatabase.row(
				"SELECT * FROM news_article WHERE dedupe_key = ?;", [dedupe])
			assert_eq(JSON.stringify(after, "", true), JSON.stringify(before, "", true),
				"a repeated ingest changed a column at step %d" % step)
		else:
			var id := NewsStore.ingest(payload)
			assert_gt(id, 0, "a fuzz ingest was refused at step %d" % step)
			keys.append(dedupe)
			by_key[dedupe] = id
			ids.append(id)
		if step % 7 == 0 and not ids.is_empty():
			NewsQuery.mark_viewed(save, int(ids[rng.randi_range(0, ids.size() - 1)]))
		if step % 5 == 0:
			var follow := str(clubs[rng.randi_range(0, clubs.size() - 1)])
			if rng.randf() < 0.5:
				PLDatabase.execute(
					"INSERT OR IGNORE INTO league_interest (club_id) VALUES (?);", [follow])
			else:
				PLDatabase.execute(
					"DELETE FROM league_interest WHERE club_id = ?;", [follow])
			LeagueInterestAlerts.set_mask(save, follow, rng.randi_range(0, 127))
			var star := str(players[rng.randi_range(0, players.size() - 1)])
			if rng.randf() < 0.5:
				PLDatabase.execute(
					"INSERT OR IGNORE INTO player_interest (player_id) VALUES (?);", [star])
			else:
				PLDatabase.execute(
					"DELETE FROM player_interest WHERE player_id = ?;", [star])
		if step % 4 == 0:
			var report := NewsConstraints.scan("store")
			assert_true(bool(report.get("ok", false)),
				"constraint breach at step %d: %s" % [step, JSON.stringify(report)])
	assert_gt(by_key.size(), 0, "the fuzz wrote no article")
	var rows := PLDatabase.rows("SELECT * FROM news_article ORDER BY id;")
	var before_reload := JSON.stringify(rows, "", true)
	TestNewsFixture.snapshot(season, SAVE_DIR, "fuzz_reload.sqlite")
	var reopened = TestNewsFixture.restore(SAVE_DIR, "fuzz-reload", "fuzz_reload.sqlite")
	assert_not_null(reopened, "the fuzzed save did not reopen")
	var after_rows := PLDatabase.rows("SELECT * FROM news_article ORDER BY id;")
	assert_eq(JSON.stringify(after_rows, "", true), before_reload,
		"reloading rewrote the stored stories")
	assert_true(bool(NewsConstraints.scan("store").get("ok", false)),
		"the reloaded store breached a predicate")
	assert_false(ids.is_empty(), "the fuzz kept no ids")
	reopened.close()
