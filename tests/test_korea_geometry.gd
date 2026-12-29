extends GdToolsTest


const SAVE_DIR := "saves_korea_geometry"
const CACHE_DIR := "cache_korea_geometry"
const SNAP := "_kor_geo.sqlite"
const PLAYOFF_ID := "C-GEOM-22"
const CUP_ID := "C-GEOM-23"
const SPLIT_ID := "C-GEOM-12"
const SEED := 2288

var pristine_ready := false
var opened: Array = []
var save_path := ""


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var base = TestCupMint.create("_kor_geo_base", "generated", "", SEED, ["KL1", "KL2"])
	assert_not_null(base, "the K League pristine was not created")
	TestSeasonMint.mark_finished(base)
	assert_true(LeagueSplits.maybe_apply_for(base, "KL1"), "the KL1 split did not install")
	TestSeasonMint.mark_finished(base)
	TestSeasonMint.snapshot(base, save_path, SNAP)
	base.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func _fresh(name: String):
	assert_true(pristine_ready, "the Korean pristine was never snapped")
	var season = TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_the_k_league_law_and_live_bracket_read_clean() -> void:
	var season = _fresh("law")
	assert_eq(GeometryKoreaScopes.playoff_breaches(["KL1", "KL2"]), [],
		"the K League play-off law breaches its geometry")
	var bracket: Dictionary = LeaguePlayoffs.build(season, "KL2")
	assert_eq(GeometryKoreaScopes.bracket_breaches({GeometryKoreaScopes.CTX: bracket}), [],
		"the live K League bracket breaches its geometry")
	assert_eq(GeometryKoreaScopes.bracket_breaches({}), [], "an empty context read a bracket")
	var rules: Dictionary = season.save.rules_for("KL2").duplicate(true)
	var above: Dictionary = season.save.rules_for("KL1")
	assert_eq(GeometryKoreaScopes.rule_breaches("KL2", rules, above), [],
		"the K League templates breach the law")
	rules["playoff"]["cross_tier"]["away_goals"] = true
	rules["playoff"]["ladder"]["pairs"] = [[3, 6], [4, 5]]
	rules["promotion_places"] = 2
	assert_eq(_ids(GeometryKoreaScopes.rule_breaches("KL2", rules, above)),
		[PLAYOFF_ID, PLAYOFF_ID, PLAYOFF_ID], "a drifted K League law was not caught three times")


func test_seeded_brackets_read_clean_and_every_drift_is_caught() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for trial in range(120):
		var bracket := _bracket(rng)
		assert_eq(GeometryKoreaScopes.bracket_breaches({GeometryKoreaScopes.CTX: bracket}), [],
			"trial %d built a bracket the oracle rejects: %s" % [trial, JSON.stringify(bracket)])
		var cross: Dictionary = (bracket["rounds"][1]["ties"] as Array)[trial % 2]
		var drift: Dictionary = bracket.duplicate(true)
		var flipped: Dictionary = (drift["rounds"][1]["ties"] as Array)[trial % 2]
		var legs: Array = flipped["legs"]
		legs.reverse()
		assert_true(_ids(GeometryKoreaScopes.bracket_breaches({GeometryKoreaScopes.CTX: drift}))
			.has(PLAYOFF_ID), "trial %d opened a tie at the K League 1 club unseen" % trial)
		drift = bracket.duplicate(true)
		var loser := str(cross["home"]) if str(cross["winner_club_id"]) != str(cross["home"]) \
			else str(cross["away"])
		((drift["rounds"][1]["ties"] as Array)[trial % 2] as Dictionary)["winner_club_id"] = loser
		assert_true(_ids(GeometryKoreaScopes.bracket_breaches({GeometryKoreaScopes.CTX: drift}))
			.has(PLAYOFF_ID), "trial %d sent the loser through unseen" % trial)
		drift = bracket.duplicate(true)
		drift["promoted_club_ids"] = ["B9"]
		assert_eq(_ids(GeometryKoreaScopes.bracket_breaches({GeometryKoreaScopes.CTX: drift})),
			[PLAYOFF_ID], "trial %d promoted a club the ties did not" % trial)
	var plant := _plant("korea_playoff_away_goals")
	assert_eq(_ids(GeometryKoreaScopes.bracket_breaches(plant["overrides"])), [PLAYOFF_ID],
		"the away-goals plant was not caught once")


func test_the_korea_cup_pool_and_the_split_read_clean_and_catch_drift() -> void:
	_fresh("pool")
	assert_eq(GeometryKoreaScopes.cup_breaches(), [], "the Korea Cup pool breaches its geometry")
	assert_eq(GeometrySplitScopes.split_breaches(), [], "Final A and B breach the split")
	assert_eq(GeometryKoreaScopes.split_breaches(), [],
		"the Korean split owner breaches Final A and B")
	var row := PLDatabase.row("SELECT home_club_id, away_club_id FROM league_fixture "
		+ "WHERE competition_id = 'KL1' AND matchday > 33 ORDER BY id LIMIT 1;")
	var other := PLDatabase.row("SELECT home_club_id FROM league_fixture WHERE competition_id "
		+ "= 'KL1' AND matchday > 33 AND home_club_id NOT IN (SELECT home_club_id FROM "
		+ "league_fixture WHERE competition_id = 'KL1' AND matchday > 33 AND (home_club_id = ? "
		+ "OR away_club_id = ?) UNION SELECT away_club_id FROM league_fixture WHERE "
		+ "competition_id = 'KL1' AND matchday > 33 AND (home_club_id = ? OR away_club_id = ?)) "
		+ "ORDER BY id LIMIT 1;", [str(row["home_club_id"]), str(row["home_club_id"]),
			str(row["home_club_id"]), str(row["home_club_id"])])
	PLDatabase.execute("UPDATE league_fixture SET away_club_id = ? WHERE id = (SELECT id FROM "
		+ "league_fixture WHERE competition_id = 'KL1' AND matchday > 33 ORDER BY id LIMIT 1);",
		[str(other["home_club_id"])])
	assert_true(_ids(GeometrySplitScopes.split_breaches()).has(SPLIT_ID),
		"a fixture across Final A and B was not caught")
	assert_true(_ids(GeometryKoreaScopes.split_breaches()).has(SPLIT_ID),
		"the Korean split owner missed a fixture across Final A and B")
	for step in _plant("korea_cup_outsider")["sql"]:
		PLDatabase.execute(str((step as Dictionary)["sql"]))
	assert_true(_ids(GeometryKoreaScopes.cup_breaches()).has(CUP_ID),
		"a K League 2 club seeded into the round of 16 was not caught")


func test_a_synthetic_pool_reads_every_round_rule() -> void:
	_fresh("synthetic")
	var field: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'KORC' "
			+ "AND stub = 1 ORDER BY id;"):
		field.append(str(row["id"]))
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id IN ('KL1', 'KL2') "
			+ "AND stub = 0 ORDER BY competition_id, id;"):
		field.append(str(row["id"]))
	var rounds := {"R32": field}
	assert_eq(GeometryKoreaScopes.pool_breaches(rounds, {}), [], "a clean pool was rejected")
	assert_eq(GeometryKoreaScopes.pool_breaches({}, {}), [], "an unseeded cup was read")
	var sources: Dictionary = {}
	for row in PLDatabase.rows("SELECT id, stub, competition_id FROM club WHERE "
			+ "competition_id IN ('KORC', 'KL1', 'KL2') AND (stub = 1 "
			+ "OR competition_id IN ('KL1', 'KL2'));"):
		var label := "STUB SLOT"
		if int(row.get("stub", 0)) != 1:
			label = "K LEAGUE 1" if str(row["competition_id"]) == "KL1" else "K LEAGUE 2"
		sources[str(row["id"])] = {"source": label}
	assert_eq(GeometryKoreaScopes.pool_breaches(rounds, sources), [], "a sourced pool was rejected")
	var wrong: Dictionary = sources.duplicate(true)
	wrong[str(field[0])] = {"source": "K LEAGUE 1"}
	assert_eq(_ids(GeometryKoreaScopes.pool_breaches(rounds, wrong)).size(), 1,
		"a stub from the wrong source was not caught")
	var drift: Dictionary = rounds.duplicate(true)
	drift["QF"] = [str(field[0])]
	drift["R32"].pop_back()
	assert_eq(_ids(GeometryKoreaScopes.pool_breaches(drift, {})), [CUP_ID, CUP_ID, CUP_ID],
		"a pre-seeded quarter-final, a missing club and a short field were not all caught")


func _bracket(rng: RandomNumberGenerator) -> Dictionary:
	var first := _single("PLAY-OFF 1", "B4", "B5", 4, 5, rng)
	var climber := _single("PLAY-OFF 2", "B3", str(first["winner_club_id"]), 3,
		4 if str(first["winner_club_id"]) == "B4" else 5, rng)
	var ties := [_double("PROMOTION-RELEGATION 1", "A11", "B2", 11, 2, rng),
		_double("PROMOTION-RELEGATION 2", "A10", str(climber["winner_club_id"]), 10,
			int(climber["home_position"]) if str(climber["winner_club_id"]) == "B3"
			else int(climber["away_position"]), rng)]
	var up: Array = []
	var down: Array = []
	for tie in ties:
		if str(tie["winner_club_id"]) != str(tie["home"]):
			up.append(str(tie["winner_club_id"]))
			down.append(str(tie["home"]))
	return {"competition": "KL2", "format": "korea_playoff", "promoted_club_ids": up,
		"relegated_club_ids": down, "rounds": [{"name": "PLAY-OFFS", "ties": [first, climber]},
			{"name": "PROMOTION-RELEGATION", "ties": ties}]}


func _single(label: String, home: String, away: String, high: int, low: int,
		rng: RandomNumberGenerator) -> Dictionary:
	var score := Vector2i(rng.randi_range(0, 3), rng.randi_range(0, 3))
	return {"label": label, "home": home, "away": away, "home_position": high,
		"away_position": low, "home_goals": score.x, "away_goals": score.y,
		"legs": [{"leg": 1, "home": home, "away": away, "home_goals": score.x,
			"away_goals": score.y}], "pens_home": -1, "pens_away": -1, "extra_time": false,
		"winner_club_id": home if score.x >= score.y else away}


func _double(label: String, top: String, low_club: String, high: int, low: int,
		rng: RandomNumberGenerator) -> Dictionary:
	var one := Vector2i(rng.randi_range(0, 3), rng.randi_range(0, 3))
	var two := Vector2i(rng.randi_range(0, 3), rng.randi_range(0, 3))
	var total := Vector2i(one.y + two.x, one.x + two.y)
	var pens := Vector2i(-1, -1)
	if total.x == total.y:
		pens = Vector2i(5, 4) if rng.randi() % 2 == 0 else Vector2i(3, 4)
	var winner := top if total.x > total.y or (total.x == total.y and pens.x > pens.y) \
		else low_club
	return {"label": label, "home": top, "away": low_club, "home_position": high,
		"away_position": low, "home_goals": total.x, "away_goals": total.y,
		"legs": [{"leg": 1, "home": low_club, "away": top, "home_goals": one.x,
			"away_goals": one.y}, {"leg": 2, "home": top, "away": low_club,
			"home_goals": two.x, "away_goals": two.y}],
		"pens_home": pens.x, "pens_away": pens.y, "extra_time": total.x == total.y,
		"winner_club_id": winner}


func _plant(name: String) -> Dictionary:
	var corpus: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/season_geometry_plants.json"))
	for spec in (corpus as Dictionary).get("plants", []):
		if str((spec as Dictionary)["name"]) == name:
			return spec
	return {}


func _ids(found: Array) -> Array:
	var out: Array = []
	for item in found:
		out.append(str((item as Dictionary).get("id", "")))
	return out
