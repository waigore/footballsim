extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_austria_reserves")
var CACHE_DIR := TestScratch.dir("cache_test_austria_reserves")
const SEED := 1899
const PAIR := ["ABL", "AL2"]
const SNAP := "_austria_pair.sqlite"
const RESERVES := ["AUT-LIE1", "AUT-RAPB1", "AUT-STGB1", "AUT-AWIB1"]

var season = null
var _restores := 0


func before_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = false
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	GreeceSplitHarness.invalidate()
	season = LeagueSeasonReport.create("Austrian Pair", "generated", "fixture_days", SEED, PAIR)
	assert_not_null(season, "the Austrian pair was not created")
	TestSeasonMint.mark_finished(season)
	AustrianSplit.maybe_apply(season)
	TestSeasonMint.mark_finished(season)
	TestSeasonMint.snapshot(season, SAVE_DIR, SNAP)


func after_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = true
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	GreeceSplitHarness.invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _fresh() -> void:
	_restores += 1
	season = TestSeasonMint.restore(SAVE_DIR, "austria-pair-%d" % _restores, SNAP, season)
	assert_not_null(season, "the Austrian pair did not restore")
	GreeceSplitHarness.bind_save(season.save)
	GreeceSplitHarness.invalidate()


func _ids(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? AND stub = 0 "
			+ "ORDER BY id;", [competition_id]):
		out.append(str(row["id"]))
	return out


func _league_of(club_id: String) -> String:
	return str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
		.get("competition_id", ""))


func _set_points(competition_id: String, club_id: String, points: int) -> void:
	PLDatabase.execute("UPDATE league_table SET points = ? WHERE club_id = ? "
		+ "AND competition_id = ?;", [points, club_id, competition_id])


func _seniors(competition_id: String) -> Array:
	var out: Array = []
	for club_id in _ids(competition_id):
		if not ReserveBTeams.is_filial(str(club_id)):
			out.append(str(club_id))
	return out


func test_the_seed_names_four_reserves_in_the_second_tier() -> void:
	for club_id in RESERVES:
		assert_eq(_league_of(club_id), "AL2", "%s is not in 2. Liga" % club_id)
		assert_true(ReserveBTeams.is_filial(club_id), "%s has no senior" % club_id)
	assert_eq(ReserveFloor.AUSTRIA["second"], "AL2", "the floor reads the wrong tier")
	assert_true(LeagueDirectSwap.tiers().has(["ABL", "AL2"]), "the pair does not swap")
	assert_eq(str(JobMint.COUNTRY_KEYS.get("AUT", "")), "Austria", "jobs miss Austria")


func test_a_reserve_on_top_passes_promotion_down() -> void:
	_fresh()
	PLDatabase.execute("UPDATE league_table SET points = 10 WHERE competition_id = 'AL2';")
	_set_points("AL2", "AUT-LIE1", 99)
	var seniors := _seniors("AL2")
	_set_points("AL2", str(seniors[0]), 90)
	var built := LeagueDirectSwap.build(season)
	var link: Dictionary = {}
	for row in (built.get("links", []) as Array):
		if str((row as Dictionary).get("bottom", "")) == "AL2":
			link = row
	assert_false(link.is_empty(), "the Austrian pair built no swap")
	assert_eq(link.get("to_top", []), [str(seniors[0])], "a reserve took the promotion place")
	assert_eq((link.get("to_bottom", []) as Array).size(), 1, "the swap is not one each way")


func test_settle_drops_the_reserve_with_its_senior_and_refills_to_sixteen() -> void:
	_fresh()
	var senior := ReserveBTeams.senior_of("AUT-RAPB1")
	assert_eq(_league_of(senior), "ABL", "Rapid Wien is not in the Bundesliga")
	_set_points("ABL", senior, -50)
	var summary: Dictionary = season.summary()
	assert_eq(_league_of(senior), "AL2", "the senior did not drop")
	assert_false(_ids("AL2").has("AUT-RAPB1"), "the reserve still plays")
	assert_eq(ReserveFloor.reason_any(season.save, "AUT-RAPB1"), "SENIOR ENTERED THE TIER",
		"the dropped reserve carries no reason")
	assert_eq(_ids("AL2").size(), 16, "2. Liga is not 16")
	assert_eq(_ids("ABL").size(), 12, "the Bundesliga is not 12")
	var stamped := false
	for section in (summary.get("competitions", []) as Array):
		if str((section as Dictionary).get("id", "")) != "AL2":
			continue
		for entry in ((section as Dictionary).get("relegated", []) as Array):
			if str((entry as Dictionary).get("club_id", "")) == "AUT-RAPB1":
				stamped = str((entry as Dictionary).get("reason", "")) == "SENIOR ENTERED THE TIER"
	assert_true(stamped, "the season summary did not stamp the dropped reserve")


func test_the_floor_sends_the_bottom_three_to_the_cup() -> void:
	_fresh()
	var floor_ids := ReserveFloor.floor_clubs(season, "AL2")
	assert_eq(floor_ids.size(), 3, "the 2. Liga floor is not three")
	var found := ReserveFloor.resolve(season, ReserveFloor.AUSTRIA)
	assert_eq((found.get("floor", []) as Array).size(), 3, "the floor did not drop three")
	for club_id in floor_ids:
		assert_eq(_league_of(str(club_id)), "OFC", "%s did not land in the cup pool" % club_id)
	assert_eq(_ids("AL2").size(), 16, "the floor was not refilled")
	for club_id in found.get("refilled", []):
		assert_false(ReserveBTeams.is_filial(str(club_id)), "a reserve was refilled")


func test_the_cup_draws_sixty_four_without_a_reserve() -> void:
	_fresh()
	var rows := LeagueCupPoolGreece.stagger(LeagueCupPoolGreece.AUSTRIA, -1)
	assert_eq(rows.size(), 64, "the ÖFB-Cup field is not 64")
	var top := 0
	var seen := {}
	for row in rows:
		var club := str((row as Dictionary)["club"])
		assert_false(RESERVES.has(club), "%s entered the ÖFB-Cup" % club)
		assert_false(seen.has(club), "%s entered twice" % club)
		seen[club] = true
		assert_eq(str((row as Dictionary)["role"]), "R1", "%s skipped round one" % club)
		if _league_of(club) == "ABL":
			top += 1
	assert_eq(top, 12, "the Bundesliga is not all in round one")
	assert_true(GeometryCupScopes.NO_SUPER_CUP.has("Austria"), "Austria grew a super cup")
