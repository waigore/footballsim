extends GdToolsTest


const SAVE_DIR := "saves_australia_cup"
const CACHE_DIR := "cache_australia_cup"
const SNAP := "_auc_solo.sqlite"
const PLAYED := 0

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
	var solo := TestCupMint.create("_auc_solo_base", "generated", "fixture_days", 2604,
		["ALM"], true, ["Australia"])
	assert_not_null(solo, "the Australia Cup pristine was not created")
	TestSeasonMint.snapshot(solo, save_path, SNAP)
	solo.close()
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
	assert_true(pristine_ready, "the Australia Cup pristine was never snapped")
	var season := TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club(club_id: String) -> Dictionary:
	return PLDatabase.row("SELECT country, stub FROM club WHERE id = ?;", [club_id])


func _alm(country: String) -> String:
	return str(PLDatabase.row("SELECT id FROM club WHERE competition_id = 'ALM' AND stub = 0 "
		+ "AND country = ? ORDER BY id;", [country]).get("id", ""))


func _stub() -> String:
	return str(PLDatabase.row("SELECT id FROM club WHERE competition_id = 'AUC' AND stub = 1 "
		+ "ORDER BY id;").get("id", ""))


func test_an_australian_save_draws_thirty_two_clubs_in_july() -> void:
	var season = _fresh("draw")
	var active := LeagueCupActive.ids(season.save)
	assert_true(active.has("AUC"), "an Australian save did not activate the Australia Cup")
	assert_eq(LeagueCup.COUNTRY_LEAGUES.get("Australia", []), ["ALM"],
		"the A-League lost its Australia Cup country entry")
	for cid in active:
		assert_false(str(PLDatabase.row("SELECT rules FROM competition WHERE id = ?;", [str(cid)])
			.get("rules", "")).contains("\"supercup\""), "Australia activated a super cup")
	var rows := PLDatabase.rows("SELECT home_club_id, away_club_id, kickoff FROM league_fixture "
		+ "WHERE competition_id = 'AUC' AND stage = 'R32';")
	assert_eq(rows.size(), 16, "the Australia Cup round of 32 is not sixteen ties")
	var seen := {}
	for row in rows:
		for side in ["home_club_id", "away_club_id"]:
			var club := str(row[side])
			assert_false(seen.has(club), "%s was drawn twice" % club)
			seen[club] = true
			assert_ne(str(_club(club).get("country", "")), "NZL",
				"New Zealand club %s entered the cup" % club)
		assert_true(str(row["kickoff"]).begins_with("2026-07"),
			"an Australia Cup round of 32 tie is not in July")
		var home_stub := int(_club(str(row["home_club_id"])).get("stub", 0))
		var away_stub := int(_club(str(row["away_club_id"])).get("stub", 0))
		assert_true(home_stub >= away_stub, "the A-League club hosted a lower-league side")
	assert_eq(seen.size(), 32, "the round of 32 is not thirty-two clubs")


func test_the_pool_seats_ten_australian_a_league_clubs_and_twenty_two_stubs() -> void:
	_fresh("pool")
	var by_source := {}
	for row in LeagueCupPoolRows.for_country("Australia", PLAYED, {}, {}):
		var cell: Dictionary = row
		assert_eq(str(cell["comp"]), "AUC", "the Australian pool fed another competition")
		assert_eq(str(cell["role"]), "R32", "an Australia Cup entrant skipped the round of 32")
		assert_ne(str(_club(str(cell["club"])).get("country", "")), "NZL",
			"the pool seated a New Zealand club")
		by_source[str(cell["source"])] = int(by_source.get(str(cell["source"]), 0)) + 1
	assert_eq(by_source, {"A-LEAGUE MEN": 10, "STUB SLOT": 22},
		"the field is not ten A-League clubs and twenty-two stubs")
	assert_eq(GeometryCupScopes.australia_cup_breaches(), [],
		"the Australia Cup pool breaches its geometry")
	assert_true(GeometryCupScopes.NO_SUPER_CUP.has("Australia"), "Australia gained a super cup")
	var corpus: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/season_geometry_plants.json"))
	for spec in (corpus as Dictionary).get("plants", []):
		if str((spec as Dictionary)["name"]) == "australia_cup_new_zealand_entrant":
			for step in (spec as Dictionary)["sql"]:
				PLDatabase.execute(str((step as Dictionary)["sql"]))
	var caught := GeometryCupScopes.australia_cup_breaches()
	assert_eq(caught.size(), 1, "the New Zealand plant did not trip one breach")
	assert_eq(str((caught[0] as Dictionary)["id"]) if not caught.is_empty() else "",
		"C-GEOM-17", "the plant tripped another predicate")


func test_the_lower_club_hosts_and_the_final_is_neutral_at_aami_park() -> void:
	_fresh("hosting")
	var big := _alm("AUS")
	var small := _stub()
	for probe in [[big, small], [small, big]]:
		var order := CupHosting.host_order("AUC", "R32", str(probe[0]), str(probe[1]))
		assert_eq(str(order[0]), small, "the A-League club hosted the lower-league side")
		assert_eq(GeometryCupScopes.host_home("lower", str(probe[0]), str(probe[1]), "AUC"),
			small, "the host oracle disagrees with the lower-club rule")
	var other := _alm("NZL")
	assert_eq(str(CupHosting.host_order("AUC", "R16", other, big)[0]), other,
		"two A-League clubs did not keep the first club drawn at home")
	assert_eq(CupHosting.venue_for("AUC", "F"), "AAMI Park, Melbourne",
		"the Australia Cup final left AAMI Park")
	assert_eq(CupHosting.venue_for("AUC", "SF"), "", "an Australia Cup semi-final went neutral")
