extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_portugal_cups")
var CACHE_DIR := TestScratch.dir("cache_test_portugal_cups")
const SEED := 6161
const PORTUGUESE := ["LP1", "LP2"]

var season: LeagueSeason = null


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeason.create("Portuguese Cups", "generated", "fixture_days", SEED, PORTUGUESE,
		true, ["Portugal"])
	_seed_archive()


func _seed_archive() -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var played := 0
	for cid in PORTUGUESE:
		var pos := 0
		for club_id in PLRepositoryDoors.shared().club_ids(cid):
			pos += 1
			PLDatabase.execute(
				"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
				+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
				[played, cid, str(club_id),
				 str(PLRepositoryDoors.shared().club(str(club_id)).get("name", "")), pos,
				 100 - pos])
	PLDatabase.transaction("COMMIT;")


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func test_the_seed_ships_the_portuguese_cups() -> void:
	assert_true(PLCompetitions.exists("TDP"), "the seed carries no Taca de Portugal")
	assert_true(PLCompetitions.exists("TDL"), "the seed carries no Taca da Liga")
	assert_true(PLCompetitions.exists("SCO"), "the seed carries no Supertaca")
	assert_eq(LeagueCup.kind("TDP"), "cup", "the Taca de Portugal is not a cup")
	assert_eq(LeagueCup.kind("TDL"), "cup", "the Taca da Liga is not a cup")
	assert_eq(LeagueCup.kind("SCO"), "supercup", "the Supertaca is not a supercup")


func test_the_taca_de_portugal_is_seven_rounds() -> void:
	var rounds := LeagueCup.rounds("TDP")
	assert_eq(rounds.size(), 7, "the Taca de Portugal is not seven rounds")
	var want := ["R1", "R2", "R3", "R16", "QF", "SF", "F"]
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), str(want[i]),
			"the Taca de Portugal round order moved")
	var entrants: Dictionary = LeagueCup.rules("TDP").get("entrants", {})
	assert_eq(int(entrants.get("R1", 0)), 24, "the round one pool is not twenty-four")
	assert_eq(int(entrants.get("R2", 0)), 16, "the round two pool is not sixteen")
	assert_eq(int(entrants.get("R3", 0)), 18, "the round three pool is not eighteen")


func test_the_semi_finals_are_two_legged_and_the_final_is_neutral() -> void:
	assert_eq(int(LeagueCup.round_rule("TDP", "SF").get("legs", 0)), 2,
		"the semi-finals are not two legs")
	assert_true(LeagueCup.is_neutral("TDP", "F"), "the final is not neutral")
	assert_eq(LeagueCup.venue_of("TDP", "F"), "Estadio Nacional",
		"the final is not at the Estadio Nacional")


func test_the_taca_de_portugal_winner_enters_the_europa_league() -> void:
	var europe: Dictionary = LeagueCup.rules("TDP").get("europe", {})
	assert_eq(str(europe.get("competition", "")), "UEL", "the cup winner does not enter the UEL")
	assert_eq(str(europe.get("round", "")), "LP", "the cup winner does not enter the league phase")


func test_the_taca_da_liga_is_three_straight_to_penalties_rounds() -> void:
	var rounds := LeagueCup.rounds("TDL")
	assert_eq(rounds.size(), 3, "the Taca da Liga is not three rounds")
	for row in rounds:
		assert_false(bool((row as Dictionary).get("extra_time", true)),
			"a Taca da Liga tie plays extra time")
	var entrants: Dictionary = LeagueCup.rules("TDL").get("entrants", {})
	assert_eq(int(entrants.get("QF", 0)), 8, "the Taca da Liga field is not eight clubs")
	assert_true(LeagueCup.is_neutral("TDL", "SF"), "the semi-final is not neutral")
	assert_eq(LeagueCup.venue_of("TDL", "F"), "Estadio Municipal de Braga",
		"the final is not at the Braga ground")


func test_the_supertaca_is_one_neutral_match() -> void:
	var rounds := LeagueCup.rounds("SCO")
	assert_eq(rounds.size(), 1, "the Supertaca is not one round")
	var final: Dictionary = rounds[0]
	assert_eq(str(final.get("host", "")), "neutral", "the supercup is not neutral")
	assert_eq(str(final.get("venue", "")), "Estadio Municipal de Aveiro",
		"the supercup moved venue")
	var entrants: Dictionary = LeagueCup.rules("SCO").get("entrants", {})
	assert_eq(int(entrants.get("F", 0)), 2, "the supercup is not a two-club field")


func test_the_cups_activate_for_a_portuguese_save() -> void:
	var active := LeagueCup.active_ids(season.save)
	assert_true(active.has("TDP"), "the Taca de Portugal did not activate")
	assert_true(active.has("TDL"), "the Taca da Liga did not activate")
	assert_true(active.has("SCO"), "the Supertaca did not activate")
	assert_true(LeagueCup.countries().has("Portugal"), "Portugal is not a cup country")


func test_the_season_one_pool_matches_the_field() -> void:
	var r1 := LeagueCup.entrants("TDP", "R1")
	var r2 := LeagueCup.entrants("TDP", "R2")
	var r3 := LeagueCup.entrants("TDP", "R3")
	assert_eq(r1.size(), 24, "the round one pool is not twenty-four clubs")
	assert_eq(r2.size(), 16, "the round two pool is not sixteen clubs")
	assert_eq(r3.size(), 18, "the round three pool is not eighteen clubs")
	var seen := {}
	for club_id in r1 + r2 + r3:
		assert_false(seen.has(str(club_id)), "%s enters the Taca de Portugal twice" % club_id)
		seen[str(club_id)] = true
	for club_id in r2:
		assert_eq(str(PLRepositoryDoors.shared().club(str(club_id)).get("reserve_of", "")), "",
			"a reserve side entered the Taca de Portugal round two")
	var tdl := LeagueCup.entrants("TDL", "QF")
	assert_eq(tdl.size(), 8, "the Taca da Liga field is not eight clubs")


func test_the_portugal_pool_rows_rebuild_for_a_second_season() -> void:
	var played := 0
	var winners := {"FAC": "", "KNVB": "", "CDF": "", "TDP": ""}
	var runners := {"CDR": ""}
	var rows := LeagueCupPoolRows.for_country("Portugal", played, winners, runners)
	assert_false(rows.is_empty(), "Portugal seeded no second-season cup rows")
	var cups := {}
	var roles := {}
	for row in rows:
		cups[str(row["comp"])] = true
		roles[str(row["role"])] = roles.get(str(row["role"]), 0) + 1
	assert_true(cups.has("TDP"), "the second-season pool carries no Taca de Portugal")
	assert_true(cups.has("TDL"), "the second-season pool carries no Taca da Liga")
	assert_true(cups.has("SCO"), "the second-season pool carries no Supertaca")
	assert_eq(int(roles.get("R1", 0)) + int(roles.get("R2", 0)) + int(roles.get("R3", 0)),
		58, "the second-season Taca de Portugal pool is not fifty-eight clubs")
	assert_eq(int(roles.get("QF", 0)), 8, "the second-season Taca da Liga field is not eight")


func test_the_seeded_quarters_pair_the_field_by_prior_place() -> void:
	var rows := LeagueCupPoolRows.for_country("Portugal", 0, {"TDP": ""}, {})
	var field: Array = []
	for row in rows:
		if str(row["comp"]) == "TDL":
			field.append(str(row["club"]))
	assert_eq(field.size(), 8, "the Taca da Liga field is not eight clubs")
	var pairs := LeagueCupDraw.settle(season, "TDL", "QF", field)
	assert_eq(pairs.size(), 4, "the seeded draw is not four ties")
	var lp1: Array = LeagueCupPoolRows.places(0, "LP1")
	var seen := {}
	for pair in pairs:
		var home := str((pair as Dictionary)["home"])
		var away := str((pair as Dictionary)["away"])
		seen[home] = true
		seen[away] = true
		assert_true(lp1.find(home) <= lp1.find(away) if lp1.has(home) and lp1.has(away) else true,
			"the seeded tie did not host the higher place")
	assert_eq(seen.size(), 8, "the seeded draw dropped a club")


func test_the_cup_lookup_reads_the_taca_de_portugal() -> void:
	assert_eq(LeagueEuropePicks.cup_of("POR", "UEL", "LP"), "TDP",
		"Portugal lost its own cup")


func test_the_supertaca_field_line_names_the_double_rule() -> void:
	var winners := {"TDP": ""}
	var runners := {"CDR": ""}
	var rows := LeagueCupPoolRows.for_country("Portugal", 0, winners, runners)
	var lines := 0
	for row in rows:
		if str(row["comp"]) == "SCO":
			lines += 1
	assert_eq(lines, 2, "the Supertaca seeded no two-club field")
