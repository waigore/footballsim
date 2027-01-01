extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_sourced_cup_geometry")
var CACHE_DIR := TestScratch.dir("cache_test_sourced_cup_geometry")
const SEED := 2416
const ID := "C-GEOM-26"
const CUP := "CSC"
const PLANT_PATH := "res://data/season_geometry_plants.json"
const RULES := {"kind": "cup", "rounds": [{"id": "R1"}], "entrants": {"R1": 14},
	"entrant_sources": [
		{"round": "R1", "kind": "all_of_league", "competitions": ["SPL"]},
		{"round": "R1", "kind": "cup_winner", "competition": "SCUP",
			"fallback": {"competition": "SPL", "rank": 1}},
		{"round": "R1", "kind": "stub_pool", "nation": "AUT", "count": 1},
	]}

var season = null


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	season = TestAfcMint.create("Sourced Cup", SEED, ["SPL"], false)
	assert_not_null(season, "the sourced cup save was not created")
	PLDatabase.execute("INSERT OR REPLACE INTO competition (id, name, short_name, season_label, "
		+ "country, rules) VALUES (?, 'Custom Shield', 'CSC', '2026-27', 'Atlantis', ?);",
		[CUP, JSON.stringify(RULES)])
	PLDatabase.invalidate_caches()
	season.save.put_meta("cups", "on")


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _seed_pool() -> void:
	LeagueCupPools.rebuild(season, -1, {"SCUP": "outsider"}, {})


func _ids(found: Array) -> Array:
	return found.map(func(item): return str((item as Dictionary).get("id", "")))


func _fixture(count: int, extra: Array = []) -> Dictionary:
	var clubs := {}
	var held: Array = []
	for i in range(count):
		clubs["c%02d" % i] = {"league": "L1", "country": "", "stub": false}
		held.append("c%02d" % i)
	held.append_array(extra)
	return {"clubs": clubs, "by_round": {"R1": held}}


func test_a_sourced_cup_is_active_and_clean() -> void:
	_seed_pool()
	assert_true(LeagueCupActive.sourced(season.save).has(CUP), "the sourced cup stayed dark")
	assert_eq(LeagueMembership.members(CUP, "R1").size(), 14, "the pool is not fourteen")
	assert_false(_ids(GeometrySourcedCupScopes.cup_breaches()).has(ID),
		"the clean sourced cup reported C-GEOM-26")


func test_the_outsider_plant_trips_its_predicate() -> void:
	_seed_pool()
	var corpus: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLANT_PATH))
	var spec := {}
	for raw in (corpus as Dictionary).get("plants", []):
		if str((raw as Dictionary).get("name", "")) == "sourced_cup_outsider":
			spec = raw
	assert_false(spec.is_empty(), "the corpus lost its sourced cup plant")
	for step in spec["sql"]:
		PLDatabase.execute(str((step as Dictionary)["sql"]))
	assert_true(_ids(GeometrySourcedCupScopes.cup_breaches()).has(ID),
		"the planted outsider was not caught")
	_seed_pool()
	var spl := PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'SPL' ORDER BY id LIMIT 1;")
	PLDatabase.execute("DELETE FROM competition_member WHERE competition_id = ? AND member_id = ?;",
		[CUP, str((spl[0] as Dictionary)["id"])])
	assert_true(_ids(GeometrySourcedCupScopes.cup_breaches()).has(ID),
		"a dropped league club was not caught")


func test_seeded_fuzz_agrees_with_the_oracle() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var sources := [{"round": "R1", "kind": "all_of_league", "competitions": ["L1"]},
		{"round": "R1", "kind": "explicit_clubs", "clubs": ["guest"]},
		{"round": "R1", "kind": "cup_winner", "competition": "K"}]
	for i in range(80):
		var count := rng.randi_range(2, 20)
		var clean := _fixture(count, ["guest", "holder"])
		var found := GeometrySourcedCupScopes.source_breaches(CUP, sources, clean["by_round"],
			clean["clubs"])
		assert_true(found.is_empty(), "fuzz %d: a clean pool reported %s" % [i, str(found)])
		var broken := _fixture(count, ["guest", "holder"])
		if rng.randi_range(0, 1) == 0:
			(broken["by_round"]["R1"] as Array).erase("c%02d" % rng.randi_range(0, count - 1))
		else:
			(broken["by_round"]["R1"] as Array).append("stranger")
		assert_false(GeometrySourcedCupScopes.source_breaches(CUP, sources, broken["by_round"],
			broken["clubs"]).is_empty(), "fuzz %d: a broken pool read green" % i)


func test_a_sourced_cup_rebuilds_its_pool() -> void:
	assert_true(LeagueCupActive.sourced(season.save).has(CUP), "the sourced cup stayed dark")
	assert_true(LeagueCupActive.ids(season.save).has(CUP), "the active cups lost the sourced cup")
	var out := LeagueCupPools.rebuild(season, -1, {"SCUP": "outsider"}, {})
	assert_true(bool(out.get("ok", false)), "the pool rebuild failed")
	assert_false((out["entries"] as Dictionary).is_empty(), "the rebuild recorded no entries")
	assert_eq(LeagueMembership.members(CUP, "R1").size(), 14, "the pool is not fourteen")


func test_a_sourced_cup_scopes_the_rebuild_to_its_cycle() -> void:
	_seed_pool()
	var other := LeagueCupPools.rebuild(season, -1, {"SCUP": "outsider"}, {},
		SeasonHemisphere.SOUTH_AMERICA)
	assert_true(bool(other.get("ok", false)), "the scoped rebuild failed")
	assert_false((other["entries"] as Dictionary).has(CUP),
		"a sourced cup from another cycle stayed in the pool")
	var same := LeagueCupPools.rebuild_sourced(season, SeasonHemisphere.EUROPE, -1,
		{"SCUP": "outsider"})
	assert_true(bool(same.get("ok", false)), "the sourced rebuild failed")
	assert_true((same["entries"] as Dictionary).has(CUP), "the sourced rebuild dropped its cup")
	assert_eq(LeagueMembership.members(CUP, "R1").size(), 14, "the sourced rebuild lost clubs")
	assert_false(LeagueCupPools.reading(season.save, CUP).is_empty(),
		"the sourced rebuild wrote no readable pool")
	var away := LeagueCupPools.rebuild_sourced(season, SeasonHemisphere.SOUTH_AMERICA, -1,
		{"SCUP": "outsider"})
	assert_true((away["entries"] as Dictionary).is_empty(),
		"the sourced rebuild kept a cup from another cycle")
	var guard := LeagueCupPools.rebuild_sourced(null, SeasonHemisphere.EUROPE, -1, {})
	assert_false(bool(guard.get("ok", true)), "the sourced rebuild accepted a null season")
	season.save.put_meta("cups", "off")
	var dark := LeagueCupPools.rebuild_sourced(season, SeasonHemisphere.EUROPE, -1, {})
	assert_false(bool(dark.get("ok", true)), "the sourced rebuild ran with cups off")
	season.save.put_meta("cups", "on")


func test_calendar_year_pools_read_their_own_cycle_index() -> void:
	var own := SeasonHemisphere.index_of(season.save, SeasonHemisphere.NORWAY) - 1
	assert_eq(LeagueCupPools._pool_index(season.save, "England", 4), 4,
		"a split-year country did not pass through the played index")
	var fallback := LeagueCupPools._pool_index(season.save, "Norway", 6)
	var expected := own if own >= 0 else 6
	assert_eq(fallback, expected, "the calendar-year pool index read the wrong cycle")
	season.save.put_meta(SeasonHemisphere.KEY_INDEX % SeasonHemisphere.NORWAY, "3")
	assert_eq(LeagueCupPools._pool_index(season.save, "Norway", 6), 2,
		"the calendar-year pool index did not use the Norway cycle")
	season.save.put_meta(SeasonHemisphere.KEY_INDEX % SeasonHemisphere.NORWAY, "")


func test_pool_readings_tolerate_malformed_meta() -> void:
	season.save.put_meta("cup_pools", JSON.stringify({"entries": {"CSC": "bogus"}}))
	assert_true(LeagueCupPools.reading(season.save, "CSC").is_empty(),
		"a non-dictionary pool cell was returned")
	season.save.put_meta("cup_pools", JSON.stringify({"entries": "bogus"}))
	assert_true(LeagueCupPools.all_reading(season.save).is_empty(),
		"a non-dictionary entries map was returned")
	season.save.put_meta("cup_pools", JSON.stringify([1, 2]))
	assert_true(LeagueCupPools.all_reading(season.save).is_empty(),
		"a non-dictionary pool meta was returned")
	_seed_pool()


func test_switched_off_cups_keep_the_sourced_cup_dark() -> void:
	season.save.put_meta("cups_off", "Atlantis")
	assert_false(LeagueCupActive.sourced(season.save).has(CUP), "a switched-off country stayed live")
	season.save.put_meta("cups_off", "")
	season.save.put_meta("cups", "off")
	assert_true(LeagueCupActive.sourced(season.save).is_empty(), "cups off still sourced a cup")
	season.save.put_meta("cups", "on")
