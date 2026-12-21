extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_czech_barrage")
var CACHE_DIR := TestScratch.dir("cache_test_czech_barrage")
const SEED := 1892
const PAIR := ["CZ1", "CZ2"]
const SNAP := "_czech_pair.sqlite"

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
	season = TestPristineSeasons.create("Czech Pair", "generated", "fixture_days", SEED, PAIR)
	assert_not_null(season, "the Czech pair was not created")
	TestSeasonMint.mark_finished(season)
	CzechSplit.maybe_apply(season)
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
	season = TestSeasonMint.restore(SAVE_DIR, "czech-pair-%d" % _restores, SNAP, season)
	assert_not_null(season, "the Czech pair did not restore")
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


func _name(club_id: String) -> String:
	return str(PLDatabase.row("SELECT name FROM club WHERE id = ?;", [club_id]).get("name", ""))


func _rank(competition_id: String, order: Array) -> void:
	PLDatabase.execute("UPDATE league_table SET points = 500, gf = 40, ga = 40 "
		+ "WHERE competition_id = ?;", [competition_id])
	for i in range(order.size()):
		PLDatabase.execute("UPDATE league_table SET points = ? WHERE club_id = ? "
			+ "AND competition_id = ?;", [900 - i, str(order[i]), competition_id])


func _sink(competition_id: String, bottom: Array) -> void:
	if competition_id == CzechSplit.CZ1:
		_relock(bottom)
	for i in range(bottom.size()):
		PLDatabase.execute("UPDATE league_table SET points = ? WHERE club_id = ? "
			+ "AND competition_id = ?;", [-10 - i, str(bottom[i]), competition_id])


func _relock(bottom: Array) -> void:
	var lock := CzechSplit.locked(season.save, CzechSplit.CZ1)
	var ids: Array = []
	for club_id in _ids(CzechSplit.CZ1):
		if not bottom.has(club_id):
			ids.append(club_id)
	ids.append_array(bottom)
	lock["championship"] = ids.slice(0, CzechSplit.CHAMP)
	lock["middle"] = ids.slice(CzechSplit.CHAMP, CzechSplit.CHAMP + CzechSplit.MIDDLE)
	lock["relegation"] = ids.slice(CzechSplit.CHAMP + CzechSplit.MIDDLE)
	season.save.put_meta(CzechSplit.META, JSON.stringify(lock))


func _filial() -> String:
	for club_id in _ids("CZ2"):
		if ReserveBTeams.is_filial(str(club_id)):
			return str(club_id)
	return ""


func _seniors(competition_id: String, count: int, skip: Array) -> Array:
	var out: Array = []
	for club_id in _ids(competition_id):
		if out.size() >= count:
			break
		if ReserveBTeams.is_filial(str(club_id)) or skip.has(str(club_id)):
			continue
		out.append(str(club_id))
	return out


func test_the_barrages_pair_fifteenth_and_fourteenth_with_the_eligible_clubs() -> void:
	_fresh()
	var filial := _filial()
	var cz2 := _seniors("CZ2", 3, [])
	_rank("CZ2", [cz2[0], filial, cz2[1], cz2[2]])
	var cz1 := _seniors("CZ1", 3, [])
	_sink("CZ1", [cz1[0], cz1[1], cz1[2]])
	var bracket := LeaguePlayoffs.build(season, "CZ2")
	assert_false(bracket.is_empty(), "the Czech barrages did not build")
	var ties: Array = ((bracket["rounds"] as Array)[0] as Dictionary)["ties"]
	assert_eq(ties.size(), 2, "the barrages are not two ties")
	assert_eq(str((ties[0] as Dictionary)["home"]), str(cz1[1]), "barrage A is not the 15th")
	assert_eq(str((ties[0] as Dictionary)["away"]), str(cz2[1]), "barrage A skipped no B-team")
	assert_eq(str((ties[1] as Dictionary)["home"]), str(cz1[0]), "barrage B is not the 14th")
	assert_eq(str((ties[1] as Dictionary)["away"]), str(cz2[2]), "barrage B is not the third")
	for tie in ties:
		var legs: Array = (tie as Dictionary)["legs"]
		assert_eq(legs.size(), 2, "a barrage is not two legs")
		assert_eq(str((legs[1] as Dictionary)["home"]), str((tie as Dictionary)["home"]),
			"the Chance Liga club did not host the second leg")
	var promoted: Array = bracket["promoted_club_ids"]
	var relegated: Array = bracket["relegated_club_ids"]
	assert_eq(promoted.size(), relegated.size(), "the barrage movers are uneven")


func test_the_pyramid_swaps_equal_sizes_and_balances() -> void:
	_fresh()
	var bracket := LeaguePlayoffs.build(season, "CZ2")
	assert_false(bracket.is_empty(), "the Czech barrages did not build")
	var movers := LeaguePyramid.movers(season, {"CZ2": bracket})
	var links: Array = movers.get("links", [])
	assert_eq(links.size(), 1, "the Czech pair is not one link")
	var link: Dictionary = links[0]
	var promoted: Array = bracket["promoted_club_ids"]
	assert_eq((link["to_top"] as Array).size(), 1 + promoted.size(),
		"the link does not promote one plus the barrage winners")
	assert_eq((link["to_top"] as Array).size(), (link["to_bottom"] as Array).size(),
		"the Czech swap is not equal")
	assert_eq(GeometryPyramidScopes.balance_breaches(season.save.actives).size(), 0,
		"the Czech pair breaches the balance check")


func test_mover_ids_reads_both_shapes() -> void:
	assert_eq(LeaguePyramid.mover_ids({"promoted_club_ids": ["A", "", "B"]},
		"promoted_club_ids", "promoted_club_id"), ["A", "B"], "the list shape was misread")
	assert_eq(LeaguePyramid.mover_ids({"promoted_club_id": "C"}, "promoted_club_ids",
		"promoted_club_id"), ["C"], "the single shape was misread")
	assert_eq(LeaguePyramid.mover_ids({}, "promoted_club_ids", "promoted_club_id"), [],
		"an empty bracket produced movers")


func test_the_barrages_skip_a_chance_liga_only_save() -> void:
	_fresh()
	assert_true(CzechBarrage.format({"playoff_format": "czech_barrage"}), "the format is unknown")
	assert_false(CzechBarrage.runs(season, "CZ1"), "the barrages ran for the top tier")
	season.save.actives.erase("CZ1")
	assert_false(CzechBarrage.runs(season, "CZ2"), "the barrages ran without Chance Liga")
	season.save.actives.append("CZ1")


func test_eligible_order_drops_the_b_teams() -> void:
	var table: Array = []
	for club_id in _ids("CZ2"):
		table.append({"club_id": str(club_id)})
	var eligible := CzechBarrage.eligible_order(table)
	assert_eq(eligible.size(), table.size() - 2, "the two B-teams were not skipped")


func test_settle_drops_the_filial_with_its_senior_and_refills_to_sixteen() -> void:
	_fresh()
	var filial := _filial()
	var senior := ReserveBTeams.senior_of(filial)
	var cz1 := _seniors("CZ1", 2, [senior, "CZE-OST1", "CZE-SLA1"])
	_sink("CZ1", [cz1[0], cz1[1], senior])
	var payload := SeasonSettle.apply(season)
	assert_false(payload.is_empty(), "the Czech pair did not settle")
	assert_false((payload.get("cze_b_drop", {}) as Dictionary).is_empty(),
		"the settle recorded no Czech drop")
	assert_eq(str(_league_of(senior)), "CZ2", "the senior did not drop")
	assert_false(_ids("CZ2").has(filial), "the filial still plays")
	assert_eq(ReserveFloor.reason(season.save, filial, ReserveFloor.CZECH), "SENIOR ENTERED THE TIER",
		"the dropped filial carries no reason")
	assert_eq(_ids("CZ2").size(), 16, "Chance Národní Liga is not 16")
	assert_eq(_ids("CZ1").size(), 16, "Chance Liga is not 16")
	for club_id in _ids("CZ2"):
		var name := _name(str(club_id))
		assert_false(name.ends_with(" B") and not ReserveBTeams.is_filial(str(club_id)),
			"a B-named stub was refilled into the division")
	var summary := LeagueSeasonSummary.build(season)
	var stamped := false
	for section in (summary.get("competitions", []) as Array):
		if str((section as Dictionary).get("id", "")) != "CZ2":
			continue
		for entry in ((section as Dictionary).get("relegated", []) as Array):
			if str((entry as Dictionary).get("club_id", "")) == filial:
				stamped = str((entry as Dictionary).get("reason", "")) == "SENIOR ENTERED THE TIER"
	assert_true(stamped, "the season summary did not stamp the dropped filial")


func test_the_floor_sends_the_bottom_two_to_the_cup() -> void:
	_fresh()
	var floor_ids := ReserveFloor.floor_clubs(season, "CZ2")
	assert_eq(floor_ids.size(), 2, "the Chance Národní Liga floor is not two")
	var found := ReserveFloor.resolve(season, ReserveFloor.CZECH)
	assert_eq((found.get("floor", []) as Array).size(), 2, "the floor did not drop two")
	for club_id in floor_ids:
		assert_eq(str(_league_of(str(club_id))), "CZC",
			"%s did not land in the MOL Cup pool" % club_id)
	assert_eq(_ids("CZ2").size(), 16, "the floor was not refilled")
