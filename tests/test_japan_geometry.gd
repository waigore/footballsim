extends GdToolsTest


const SEED := 2319
const JAPAN := ["J1L", "J2L"]
const PLANT_PATH := "res://data/season_geometry_plants.json"
const FUZZ := 120

var SAVE_DIR := TestScratch.dir("saves_test_japan_geometry")
var CACHE_DIR := TestScratch.dir("cache_test_japan_geometry")
var season = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeasonBoot.create("_jpn_geometry", "generated", "", SEED, JAPAN, true,
		["Japan"])
	assert_not_null(season, "the Japanese cup save was not created")


func after_all() -> void:
	if season != null:
		season.close()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func test_the_j2_play_off_law_reads_clean_and_drift_is_caught() -> void:
	assert_eq(GeometryJapanScopes.playoff_breaches(JAPAN), [], "the J2 play-off law breaches")
	var rules: Dictionary = season.save.rules_for("J2L")
	assert_eq(GeometryJapanScopes.law_breaches("J2L", rules), [], "the J2 template breaches")
	var drifts := [["legs", 2], ["level_after_90", "lower"], ["pairs", [[3, 5], [4, 6]]],
		["extra_time", true], ["host", "lower"]]
	for drift in drifts:
		var bent: Dictionary = rules.duplicate(true)
		(bent["playoff"] as Dictionary)[str(drift[0])] = drift[1]
		assert_eq(_ids(GeometryJapanScopes.law_breaches("J2L", bent)), ["C-GEOM-19"],
			"a play-off %s drift was missed" % str(drift[0]))
	var floor: Dictionary = rules.duplicate(true)
	floor["floor_places"] = 2
	assert_eq(_ids(GeometryJapanScopes.law_breaches("J2L", floor)), ["C-GEOM-19"],
		"a two-club floor was missed")


func test_seeded_j2_brackets_follow_the_law() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for trial in range(FUZZ):
		var bracket := _bracket(rng)
		assert_eq(_caught(bracket), [], "trial %d: a lawful bracket breached" % trial)
		var semi: Dictionary = (bracket["rounds"][0]["ties"] as Array)[trial % 2]
		var mutant: Dictionary = bracket.duplicate(true)
		var tie: Dictionary = (mutant["rounds"][0]["ties"] as Array)[trial % 2]
		match trial % 5:
			0:
				tie["home_goals"] = 1
				tie["away_goals"] = 1
				tie["winner_club_id"] = str(semi["away"])
			1:
				(tie["legs"] as Array)[0]["home"] = str(semi["away"])
			2:
				tie["extra_time"] = true
			3:
				tie["away_position"] = 7
			4:
				mutant["promoted_club_id"] = "nobody"
		assert_eq(_caught(mutant), ["C-GEOM-19"], "trial %d: mutation %d was missed"
			% [trial, trial % 5])
	var spec := _plant("japan_playoff_level_lower_seed")
	assert_eq(str(spec.get("scope", "")), "finals", "the play-off plant left its scope")
	assert_eq(_ids(GeometryJapanScopes.bracket_breaches(spec.get("overrides", {}))),
		["C-GEOM-19"], "the level lower-seed plant was not caught")
	assert_eq(GeometryJapanScopes.bracket_breaches({}), [], "an empty context breached")


func test_the_japanese_cup_pools_hold_and_mutations_are_caught() -> void:
	assert_eq(GeometryJapanScopes.cup_breaches(), [], "the Japanese cup pools breach")
	assert_eq(GeometryCupScopes.cup_breaches(), [], "a Japanese cup breaks the cup geometry")
	assert_false(GeometryCupScopes.FIELDS.has("EMPC"), "the Emperor's Cup field is hard-coded")
	assert_eq(int(GeometryCupScopes.FIELDS["LEVC"]), 60, "the Levain Cup field drifted")
	assert_true(GeometryCupScopes.NO_SUPER_CUP.has("Japan"), "Japan gained a super cup")
	var emperor := GeometryCupScopes.cup_rounds("EMPC")
	var entry := LeagueCupPoolJapan.league_round()
	assert_eq(LeagueCupPoolJapan.entry_rounds().back(), entry, "the league-entry round drifted")
	var levain := GeometryCupScopes.cup_rounds("LEVC")
	var sources := LeagueCupPools.reading(season.save, "LEVC")
	assert_eq((levain.get("R2", []) as Array).size(), 4, "the Levain Cup lost its four byes")
	var j2 := _members("J2L")
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for trial in range(FUZZ):
		var outsider := str(j2[rng.randi_range(0, j2.size() - 1)])
		var bent_levain: Dictionary = levain.duplicate(true)
		(bent_levain["R2"] as Array)[rng.randi_range(0, 3)] = outsider
		assert_eq(_ids(GeometryJapanScopes.levain_breaches(bent_levain, sources)),
			["C-GEOM-20"], "trial %d: a J2 bye was missed" % trial)
		var bent_emperor: Dictionary = emperor.duplicate(true)
		var seeded: Array = (bent_emperor[entry] as Array).filter(
			func(club: Variant) -> bool: return j2.has(club))
		var early := "R1" if entry != "R1" else "QF"
		if not bent_emperor.has(early):
			bent_emperor[early] = []
		(bent_emperor[early] as Array).append(seeded[rng.randi_range(0, seeded.size() - 1)])
		assert_eq(_ids(GeometryJapanScopes.emperor_breaches(bent_emperor)), ["C-GEOM-20"],
			"trial %d: a J2 club outside the league-entry round was missed" % trial)
	var bye := str((levain["R2"] as Array)[0])
	var drifted: Dictionary = sources.duplicate(true)
	drifted[bye] = {"round": "R2", "source": "J1 7TH"}
	assert_eq(_ids(GeometryJapanScopes.levain_breaches(levain, drifted)), ["C-GEOM-20"],
		"a bye from J1 7th was missed")
	var short: Dictionary = levain.duplicate(true)
	(short["R2"] as Array).pop_back()
	assert_true(_ids(GeometryJapanScopes.levain_breaches(short, sources)).has("C-GEOM-20"),
		"three byes were missed")
	for step in _plant("japan_levain_outsider_bye").get("sql", []):
		PLDatabase.execute(str((step as Dictionary)["sql"]))
	assert_true(_ids(GeometryJapanScopes.cup_breaches()).has("C-GEOM-20"),
		"the outsider-bye plant was not caught")


func _bracket(rng: RandomNumberGenerator) -> Dictionary:
	var one := _tie(rng, "SEMI-FINAL 1", "C3", "C6", 3, 6)
	var two := _tie(rng, "SEMI-FINAL 2", "C4", "C5", 4, 5)
	var sides := [[str(one["winner_club_id"]), int(one["home_position"]) \
		if str(one["winner_club_id"]) == str(one["home"]) else int(one["away_position"])],
		[str(two["winner_club_id"]), int(two["home_position"]) \
		if str(two["winner_club_id"]) == str(two["home"]) else int(two["away_position"])]]
	sides.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) < int(b[1]))
	var final := _tie(rng, "FINAL", str(sides[0][0]), str(sides[1][0]), int(sides[0][1]),
		int(sides[1][1]))
	return {"competition": "J2L", "format": GeometryJapanScopes.FORMAT,
		"rounds": [{"name": "SEMI-FINALS", "ties": [one, two]},
			{"name": "FINAL", "ties": [final]}],
		"promoted_club_id": str(final["winner_club_id"])}


func _tie(rng: RandomNumberGenerator, label: String, home: String, away: String,
		home_position: int, away_position: int) -> Dictionary:
	var home_goals := rng.randi_range(0, 3)
	var away_goals := rng.randi_range(0, 3)
	return {"label": label, "home": home, "away": away, "home_position": home_position,
		"away_position": away_position, "home_goals": home_goals, "away_goals": away_goals,
		"legs": [{"leg": 1, "home": home, "away": away, "home_goals": home_goals,
			"away_goals": away_goals}],
		"extra_time": false, "pens_home": -1, "pens_away": -1,
		"winner_club_id": home if home_goals >= away_goals else away}


func _plant(name: String) -> Dictionary:
	var corpus: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLANT_PATH))
	for spec in (corpus as Dictionary).get("plants", []):
		if str((spec as Dictionary)["name"]) == name:
			return spec
	return {}


func _caught(bracket: Dictionary) -> Array:
	return _ids(GeometryJapanScopes.bracket_breaches({GeometryJapanScopes.BRACKET: bracket}))


func _members(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? AND stub = 0 "
			+ "ORDER BY id;", [competition_id]):
		out.append(str(row["id"]))
	return out


func _ids(found: Array) -> Array:
	var out: Array = []
	for item in found:
		var id := str((item as Dictionary).get("id", ""))
		if not out.has(id):
			out.append(id)
	return out
