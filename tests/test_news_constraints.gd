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


func test_the_registry_and_mirror_list_the_nine_predicates() -> void:
	var text := FileAccess.get_file_as_string("res://data/news_constraints.json")
	var doc: Variant = JSON.parse_string(text)
	assert_true(doc is Dictionary, "the news registry is not JSON")
	var ids: Array = []
	for raw in (doc as Dictionary).get("predicates", []):
		var entry: Dictionary = raw
		var raw_id := str(entry.get("id", ""))
		ids.append(raw_id)
		var scope := "store"
		if ["C-NHUB-05", "C-NHUB-06", "C-NHUB-07"].has(raw_id):
			scope = "copy"
		elif ["C-NHUB-08", "C-NHUB-09"].has(raw_id):
			scope = "gate"
		assert_eq(str(entry.get("scope", "")), scope, "a predicate scope drifted")
		assert_eq(str(entry.get("owner", "")), "news", "a predicate owner drifted")
		assert_eq(entry.get("tiers", []), ["A", "B"], "a predicate lost its tiers")
	assert_eq(ids, ["C-NHUB-01", "C-NHUB-02", "C-NHUB-03", "C-NHUB-04", "C-NHUB-05",
		"C-NHUB-06", "C-NHUB-07", "C-NHUB-08", "C-NHUB-09"], "the predicate ids drifted")
	var page := FileAccess.get_file_as_string("res://data/news_constraints.md")
	for raw_id in ids:
		assert_string_contains(page, str(raw_id), "%s missing from the mirror" % str(raw_id))
	assert_eq(NewsConstraints.SCOPES, ["store", "copy", "gate"], "the oracle scopes drifted")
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
		"INSERT INTO news_article (season_index, date, category, kind, importance, seed, "
		+ "facts_json, visual_kind, viewed, dedupe_key) VALUES (0, '2026-09-30', "
		+ "'transfers', 'rumour', 20, 0, '{}', 'transfer', 0, '');")
	assert_true(_breached(NewsConstraints.scan("store"), "C-NHUB-01"),
		"an empty dedupe key passed")
	PLDatabase.execute("DELETE FROM news_article WHERE dedupe_key = '';")
	PLDatabase.execute("UPDATE news_article SET visual_kind = 'bogus' WHERE id = ?;", [id])
	assert_true(_breached(NewsConstraints.scan("store"), "C-NHUB-01"),
		"a bad visual kind passed")
	PLDatabase.execute("UPDATE news_article SET visual_kind = 'transfer' WHERE id = ?;", [id])
	PLDatabase.execute("UPDATE news_article SET facts_json = '[]' WHERE id = ?;", [id])
	assert_true(_breached(NewsConstraints.scan("store"), "C-NHUB-01"),
		"non-object facts passed")
	PLDatabase.execute("UPDATE news_article SET facts_json = ? WHERE id = ?;",
		[str(row.get("facts_json", "{}")), id])
	PLDatabase.execute("UPDATE news_article SET viewed = 2 WHERE id = ?;", [id])
	assert_true(_breached(NewsConstraints.scan("store"), "C-NHUB-02"),
		"a bad viewed flag passed the store oracle")
	PLDatabase.execute("UPDATE news_article SET viewed = 0 WHERE id = ?;", [id])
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
			var copy_report := NewsConstraints.scan("copy")
			assert_true(bool(copy_report.get("ok", false)),
				"copy constraint breach at step %d: %s" % [step, JSON.stringify(copy_report)])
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


func test_the_copy_oracle_passes_ingested_stories_with_full_sagas() -> void:
	var season = _fresh("copy")
	var date := str(season.save.current_date())
	var facts := NewsIngestFacts.blank()
	facts["player_name"] = "Saga Player"
	facts["from_club_name"] = "Seller FC"
	facts["to_club_name"] = "Buyer FC"
	facts["fee"] = 5_900_000
	NewsIngestFacts.seal(facts, "transfers", "signed", date)
	var first := {"category": "transfers", "kind": "interest_open", "date": "2026-01-01",
		"dedupe": "copy-saga|1", "facts": facts.duplicate(true), "saga_key": "war|copy1",
		"ref_kind": "war", "ref_id": "copy1", "visual_kind": "transfer",
		"season_index": season.save.season_index()}
	first["facts"]["kind"] = "interest_open"
	var first_id := NewsStore.ingest(first)
	assert_gt(first_id, 0, "the opening saga article was refused")
	var second_facts := facts.duplicate(true)
	second_facts["kind"] = "signed"
	NewsIngestFacts.seal(second_facts, "transfers", "signed", date)
	var second_id := NewsStore.ingest({"category": "transfers", "kind": "signed",
		"date": date, "dedupe": "copy-saga|2", "facts": second_facts, "saga_key": "war|copy1",
		"ref_kind": "war", "ref_id": "copy1", "visual_kind": "transfer",
		"season_index": season.save.season_index()})
	assert_gt(second_id, 0, "the closing saga article was refused")
	var report := NewsConstraints.scan("copy")
	assert_true(bool(report.get("ok", false)),
		"the clean copy oracle failed: %s" % JSON.stringify(report))
	var out := NewsCopy.compose(PLDatabase.row(
		"SELECT * FROM news_article WHERE id = ?;", [second_id]), PLDatabase.rows(
		"SELECT * FROM news_article WHERE saga_key = ? ORDER BY date ASC, id ASC;",
		["war|copy1"]))
	var timeline: Array = out.get("timeline", [])
	assert_eq(timeline.size(), 2, "the copy oracle saga timeline shrank")
	assert_true(bool((timeline[1] as Dictionary).get("current", false)),
		"the newest stage was not current")
	var bad_facts := _clean_payload(season, "copy-plant|1", "C-A", "P-A", "signed")
	(bad_facts["facts"] as Dictionary)["player_name"] = "bad_name"
	var bad_id := NewsStore.ingest(bad_facts)
	assert_gt(bad_id, 0, "the bad text article was refused")
	var bad_report := NewsConstraints.scan("copy")
	assert_true(_breached(bad_report, "C-NHUB-06"), "a raw code leaked through the copy")
	PLDatabase.execute("UPDATE news_article SET facts_json = ? WHERE id = ?;",
		[JSON.stringify(_clean_payload(season, "copy-plant|1", "C-A", "P-A", "signed")["facts"],
			"", true), bad_id])
	assert_true(bool(NewsConstraints.scan("copy").get("ok", false)),
		"restoring the bad text did not clear the copy oracle")
	assert_true(NewsConstraints._bad_text(""), "an empty text passed the bad token check")
	assert_true(NewsConstraints._bad_text("null"), "a null token passed the bad token check")
	assert_true(NewsConstraints._bad_text("a_b"), "a raw code passed the bad token check")
	assert_true(NewsConstraints._bad_text("a  b"), "double spaces passed the bad token check")
	assert_false(NewsConstraints._bad_text("A clean sentence."),
		"a clean sentence failed the bad token check")


func test_the_gate_oracle_catches_each_plant() -> void:
	var season = _fresh("gate")
	var save = season.save
	var date := str(save.current_date())
	PLDatabase.execute("DELETE FROM news_article;")
	PLDatabase.execute("DELETE FROM news_article_entity;")
	PLDatabase.execute("DELETE FROM league_interest;")
	PLDatabase.execute("DELETE FROM player_interest;")
	PLDatabase.execute("DELETE FROM interest_event;")
	var world := NewsStore.ingest(_clean_payload(season, "gate|world", "C-B"))
	assert_gt(world, 0, "the world story was refused")
	var world_clean := bool(NewsConstraints.scan("gate",
		{"stop": "", "badge": 0, "badge_label": ""}).get("ok", false))
	assert_true(world_clean, "an unfollowed world story stopped CONTINUE")
	PLDatabase.execute("INSERT OR IGNORE INTO league_interest (club_id) VALUES ('C-A');")
	var id := NewsStore.ingest(_clean_payload(season, "gate|followed", "C-A"))
	assert_gt(id, 0, "the followed story was refused")
	var followed_stop := bool(NewsConstraints.scan("gate",
		{"stop": "news", "badge": 1, "badge_label": "1"}).get("ok", false))
	assert_true(followed_stop, "the followed story did not stop CONTINUE")
	assert_true(_breached(NewsConstraints.scan("gate", {"continue_cleared": true}), "C-NHUB-08"),
		"an uncleared unread source passed CONTINUE")
	var auto_scan := NewsConstraints.scan("gate", {"auto": true, "stop": "news", "lens": "world"})
	assert_true(_breached(auto_scan, "C-NHUB-08"),
		"auto advance left the news stop off the Following lens")
	assert_true(_breached(NewsConstraints.scan("gate", {"stop": "news", "badge": 0}), "C-NHUB-09"),
		"a bad drawer badge passed")
	assert_true(_breached(NewsConstraints.scan("gate",
		{"stop": "news", "badge": 1, "badge_label": "9"}), "C-NHUB-09"),
		"a bad drawer badge label passed")
	NewsQuery.mark_followed_viewed(save, date)
	assert_true(bool(NewsConstraints.scan("gate", {"continue_cleared": true, "stop": "",
		"badge": 0, "badge_label": ""}).get("ok", false)), "the clean CONTINUE gate failed")
	PLDatabase.execute("UPDATE news_article SET viewed = 0 WHERE id = ?;", [id])
	var before := {}
	for raw in PLDatabase.rows("SELECT * FROM news_article ORDER BY id;"):
		before[int((raw as Dictionary).get("id", 0))] = (raw as Dictionary).duplicate(true)
	NewsQuery.mark_viewed(save, id)
	var after := {}
	for raw in PLDatabase.rows("SELECT * FROM news_article ORDER BY id;"):
		after[int((raw as Dictionary).get("id", 0))] = (raw as Dictionary).duplicate(true)
	assert_true(bool(NewsConstraints.scan("gate", {"stop": "", "badge": 0, "badge_label": "",
		"before": before, "after": after}).get("ok", false)), "the single clean open breached")
	var two: Dictionary = after.duplicate(true)
	two[world] = (two[world] as Dictionary).duplicate(true)
	two[world]["viewed"] = 1
	assert_true(_breached(NewsConstraints.scan("gate", {"before": before, "after": two}),
		"C-NHUB-09"), "a multi-row change passed")
	var bad: Dictionary = after.duplicate(true)
	bad[id] = (bad[id] as Dictionary).duplicate(true)
	bad[id]["category"] = "competitions"
	assert_true(_breached(NewsConstraints.scan("gate", {"before": before, "after": bad}),
		"C-NHUB-09"), "an open rewrote another column")
	PLDatabase.execute("UPDATE news_article SET viewed = 2 WHERE id = ?;", [id])
	assert_true(_breached(NewsConstraints.scan("gate"), "C-NHUB-09"), "a bad viewed flag passed")
	PLDatabase.execute("UPDATE news_article SET viewed = 0 WHERE id = ?;", [id])
	assert_true(_breached(NewsConstraints.scan("gate", {"stop": ""}), "C-NHUB-08"),
		"a followable unread story disappeared from the stop")
	var backwards: Dictionary = before.duplicate(true)
	backwards[id] = (backwards[id] as Dictionary).duplicate(true)
	backwards[id]["viewed"] = 1
	var reverted: Dictionary = after.duplicate(true)
	reverted[id] = (reverted[id] as Dictionary).duplicate(true)
	reverted[id]["viewed"] = 0
	assert_true(_breached(NewsConstraints.scan("gate", {"stop": "", "badge": 0, "badge_label": "",
		"before": backwards, "after": reverted}), "C-NHUB-09"),
		"a viewed flag that reverted passed")


func test_the_copy_oracle_catches_crafted_saga_shapes() -> void:
	var rows: Array = []
	for i in range(NewsQuery.SAGA_LIMIT + 1):
		rows.append({"id": i + 1, "date": "2026-01-01", "kind": "signed",
			"saga_key": "war|limit"})
	var groups := NewsConstraintCopy._saga_groups(rows)
	assert_eq((groups["war|limit"] as Array).size(), NewsQuery.SAGA_LIMIT,
		"the saga group did not cap at the limit")
	var article := {"id": 1, "category": "transfers", "saga_key": "war|shape",
		"kind": "signed", "date": "2026-01-05", "seed": 7, "facts_json": "{}"}
	var early := {"id": 2, "category": "transfers", "saga_key": "war|shape",
		"kind": "signed", "date": "2026-01-01", "facts_json": "{}"}
	var late := {"id": 3, "category": "transfers", "saga_key": "war|shape",
		"kind": "signed", "date": "2026-01-03", "facts_json": "{}"}
	var latest := {"id": 4, "category": "transfers", "saga_key": "war|shape",
		"kind": "signed", "date": "2026-01-04", "facts_json": "{}"}
	var single := NewsConstraintCopy._copy_saga(article, [early], 1)
	assert_true(_breached({"breaches": single}, "C-NHUB-07"),
		"a single-stage saga with a timeline passed")
	var short := NewsConstraintCopy._copy_saga(article, [early, late, latest], 1)
	assert_true(_breached({"breaches": short}, "C-NHUB-07"),
		"a truncated saga timeline passed")
	var reversed := NewsConstraintCopy._copy_saga(article, [article, late], 1)
	assert_true(_breached({"breaches": reversed}, "C-NHUB-07"),
		"an out-of-order saga stage passed")
	var drifted := NewsConstraintCopy._copy_saga(article, [article, late], 5)
	assert_true(_breached({"breaches": drifted}, "C-NHUB-07"),
		"a drifted current flag passed")
