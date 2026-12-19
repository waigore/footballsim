extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_belgium_cups")
var CACHE_DIR := TestScratch.dir("cache_test_belgium_cups")
const SEED := 8181
const BELGIAN := ["JP", "CPL"]

var season: LeagueSeason = null


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeason.create("Belgian Cups", "generated", "fixture_days", SEED, BELGIAN,
		true, ["Belgium"])
	_seed_archive()


func _seed_archive() -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for cid in BELGIAN:
		var pos := 0
		for club_id in PLRepositoryDoors.shared().club_ids(cid):
			pos += 1
			PLDatabase.execute(
				"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
				+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
				[0, cid, str(club_id),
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


func test_the_seed_ships_the_belgian_cups() -> void:
	assert_true(PLCompetitions.exists("CC"), "the seed carries no Croky Cup")
	assert_true(PLCompetitions.exists("BSC"), "the seed carries no Belgian Super Cup")
	assert_eq(LeagueCup.kind("CC"), "cup", "the Croky Cup is not a cup")
	assert_eq(LeagueCup.kind("BSC"), "supercup", "the Belgian Super Cup is not a supercup")


func test_the_croky_cup_is_six_rounds() -> void:
	var rounds := LeagueCup.rounds("CC")
	assert_eq(rounds.size(), 6, "the Croky Cup is not six rounds")
	var want := ["R1", "R2", "R16", "QF", "SF", "F"]
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), str(want[i]),
			"the Croky Cup round order moved")
	var entrants: Dictionary = LeagueCup.rules("CC").get("entrants", {})
	assert_eq(int(entrants.get("R1", 0)), 32, "the early professional round is not thirty-two")
	assert_eq(int(entrants.get("R2", 0)), 16, "the round of 32 pool is not sixteen")


func test_the_semi_finals_are_two_legged_and_the_final_is_neutral() -> void:
	assert_eq(int(LeagueCup.round_rule("CC", "SF").get("legs", 0)), 2,
		"the semi-finals are not two legs")
	assert_true(LeagueCup.is_neutral("CC", "F"), "the final is not neutral")
	assert_eq(LeagueCup.venue_of("CC", "F"), "Koning Boudewijnstadion",
		"the final is not at the Koning Boudewijnstadion")


func test_the_croky_cup_winner_enters_the_europa_league_play_off() -> void:
	var europe: Dictionary = LeagueCup.rules("CC").get("europe", {})
	assert_eq(str(europe.get("competition", "")), "UEL", "the cup winner does not enter the UEL")
	assert_eq(str(europe.get("round", "")), "PO", "the cup winner does not enter the play-off")
	assert_eq(LeagueEuropePicks.cup_of("BEL", "UEL", "PO"), "CC",
		"Belgium does not read its own cup")


func test_the_super_cup_is_one_straight_to_penalties_match() -> void:
	var rounds := LeagueCup.rounds("BSC")
	assert_eq(rounds.size(), 1, "the Belgian Super Cup is not one round")
	var final: Dictionary = rounds[0]
	assert_eq(str(final.get("host", "")), "draw", "the super cup is not at the champion's ground")
	assert_false(bool(final.get("extra_time", true)), "the super cup plays extra time")
	assert_eq(int((LeagueCup.rules("BSC").get("entrants", {}) as Dictionary).get("F", 0)), 2,
		"the super cup is not a two-club field")


func test_the_cups_activate_for_a_belgian_save() -> void:
	var active := LeagueCup.active_ids(season.save)
	assert_true(active.has("CC"), "the Croky Cup did not activate")
	assert_true(active.has("BSC"), "the Belgian Super Cup did not activate")
	assert_true(LeagueCup.countries().has("Belgium"), "Belgium is not a cup country")


func test_the_season_one_pool_matches_the_field_without_u23_sides() -> void:
	var r1 := LeagueCup.entrants("CC", "R1")
	var r2 := LeagueCup.entrants("CC", "R2")
	assert_eq(r1.size(), 32, "the early professional round is not thirty-two clubs")
	assert_eq(r2.size(), 16, "the round of 32 pool is not sixteen clubs")
	var seen := {}
	for club_id in r1 + r2:
		assert_false(seen.has(str(club_id)), "%s enters the Croky Cup twice" % club_id)
		seen[str(club_id)] = true
		assert_eq(str(PLRepositoryDoors.shared().club(str(club_id)).get("reserve_of", "")), "",
			"a U23 side entered the Croky Cup")
	var final := LeagueCup.entrants("BSC", "F")
	assert_eq(final.size(), 2, "the Belgian Super Cup prior is not a pair")


func test_the_second_season_pool_refills_without_u23_sides() -> void:
	var rows := LeagueCupPoolRows.for_country("Belgium", 0, {}, {})
	var roles := {}
	for row in rows:
		var key := "%s:%s" % [str(row["comp"]), str(row["role"])]
		roles[key] = int(roles.get(key, 0)) + 1
		assert_eq(str(PLRepositoryDoors.shared().club(str(row["club"])).get("reserve_of", "")), "",
			"a U23 side entered a Belgian cup pool")
	assert_eq(int(roles.get("CC:R1", 0)), 32, "the refill's early round is not thirty-two")
	assert_eq(int(roles.get("CC:R2", 0)), 16, "the refill's round of 32 is not sixteen")
	assert_eq(int(roles.get("BSC:F", 0)), 2, "the refill's super cup is not a pair")


func test_a_champion_double_sends_the_cup_runner_up_to_the_super_cup() -> void:
	var table := LeagueCupPoolRows.places(0, "JP")
	var champion := str(table[0])
	var runner_up := str(table[1])
	var rows := LeagueCupPoolRows._pair("BSC", 0, {"CC": champion}, {"CC": runner_up})
	var clubs: Array = []
	for row in rows:
		clubs.append(str(row["club"]))
	assert_true(clubs.has(champion), "the champion is not in the super cup")
	assert_true(clubs.has(runner_up), "a double did not send the cup runner-up")
