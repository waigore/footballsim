extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_scotland_cups")
var CACHE_DIR := TestScratch.dir("cache_test_scotland_cups")
const SEED := 9292
const SCOTTISH := ["SPL", "SCH"]

var season: LeagueSeason = null


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeason.create("Scottish Cups", "generated", "fixture_days", SEED,
		SCOTTISH, true, ["Scotland"])
	_seed_archive()


func _seed_archive() -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for cid in SCOTTISH:
		var pos := 0
		for club_id in TeamData.team_ids(cid):
			pos += 1
			PLDatabase.execute(
				"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
				+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
				[0, cid, str(club_id),
				 str(PLRepository.shared().club(str(club_id)).get("name", "")), pos, 100 - pos])
	PLDatabase.transaction("COMMIT;")


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func test_the_seed_ships_the_scottish_cups() -> void:
	assert_true(PLCompetitions.exists("SCUP"), "the seed carries no Scottish Cup")
	assert_true(PLCompetitions.exists("SLC"), "the seed carries no Scottish League Cup")
	assert_eq(LeagueCup.kind("SCUP"), "cup", "the Scottish Cup is not a cup")
	assert_eq(LeagueCup.kind("SLC"), "cup", "the Scottish League Cup is not a cup")
	assert_eq(LeagueCup.kind("SCO"), "supercup", "Portugal's Supertaça is not a supercup")


func test_the_scottish_cup_is_six_rounds() -> void:
	var rounds := LeagueCup.rounds("SCUP")
	assert_eq(rounds.size(), 6, "the Scottish Cup is not six rounds")
	var want := ["R1", "R32", "R16", "QF", "SF", "F"]
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), str(want[i]),
			"the Scottish Cup round order moved")
	var entrants: Dictionary = LeagueCup.rules("SCUP").get("entrants", {})
	assert_eq(int(entrants.get("R1", 0)), 40, "the opening round is not forty")
	assert_eq(int(entrants.get("R32", 0)), 12, "the round of 32 pool is not twelve")


func test_the_scottish_cup_uses_open_draw_and_hampden() -> void:
	assert_eq(str(LeagueCup.round_rule("SCUP", "R1").get("host", "")), "draw",
		"the opening round is not an open draw")
	assert_true(LeagueCup.is_neutral("SCUP", "SF"), "the semi-finals are not neutral")
	assert_true(LeagueCup.is_neutral("SCUP", "F"), "the final is not neutral")
	assert_eq(LeagueCup.venue_of("SCUP", "F"), "Hampden Park", "the final is not at Hampden")
	assert_eq(LeagueCup.venue_of("SCUP", "SF"), "Hampden Park", "the semis are not at Hampden")


func test_the_scottish_cup_winner_enters_the_uel_q3() -> void:
	var europe: Dictionary = LeagueCup.rules("SCUP").get("europe", {})
	assert_eq(str(europe.get("competition", "")), "UEL", "the cup winner does not enter the UEL")
	assert_eq(str(europe.get("round", "")), "Q3MP", "the cup winner does not enter Q3 main path")
	assert_eq(LeagueEuropePicks.cup_of("SCO", "UEL", "Q3MP"), "SCUP",
		"Scotland does not read its own cup")


func test_the_league_cup_is_five_rounds_with_no_europe() -> void:
	var rounds := LeagueCup.rounds("SLC")
	assert_eq(rounds.size(), 5, "the League Cup is not five rounds")
	var want := ["R1", "R16", "QF", "SF", "F"]
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), str(want[i]),
			"the League Cup round order moved")
	var entrants: Dictionary = LeagueCup.rules("SLC").get("entrants", {})
	assert_eq(int(entrants.get("R1", 0)), 22, "the opening round is not twenty-two")
	assert_eq(int(entrants.get("R16", 0)), 5, "the UEFA-bye round is not five")
	assert_true((LeagueCup.rules("SLC").get("europe", {}) as Dictionary).is_empty(),
		"the League Cup carries a European slot")
	assert_true(LeagueCup.is_neutral("SLC", "F"), "the League Cup final is not neutral")


func test_the_cups_activate_for_a_scottish_save() -> void:
	var active := LeagueCup.active_ids(season.save)
	assert_true(active.has("SCUP"), "the Scottish Cup did not activate")
	assert_true(active.has("SLC"), "the Scottish League Cup did not activate")
	assert_true(LeagueCup.countries().has("Scotland"), "Scotland is not a cup country")


func test_the_season_one_pool_matches_the_field() -> void:
	var scup_r1 := LeagueCup.entrants("SCUP", "R1")
	var scup_r32 := LeagueCup.entrants("SCUP", "R32")
	assert_eq(scup_r1.size(), 40, "the Scottish Cup's opening round is not forty")
	assert_eq(scup_r32.size(), 12, "the Scottish Cup's round of 32 is not twelve")
	var scup_seen := {}
	for club_id in scup_r1 + scup_r32:
		assert_false(scup_seen.has(str(club_id)), "%s enters the Scottish Cup twice" % club_id)
		scup_seen[str(club_id)] = true
	var slc_r1 := LeagueCup.entrants("SLC", "R1")
	var slc_r16 := LeagueCup.entrants("SLC", "R16")
	assert_eq(slc_r1.size(), 22, "the League Cup's opening round is not twenty-two")
	assert_eq(slc_r16.size(), 5, "the League Cup's UEFA byes are not five")
	var slc_seen := {}
	for club_id in slc_r1 + slc_r16:
		assert_false(slc_seen.has(str(club_id)), "%s enters the League Cup twice" % club_id)
		slc_seen[str(club_id)] = true
	for club_id in slc_r16:
		assert_true(scup_seen.has(str(club_id)), "a League Cup bye is not a seeded club")


func test_the_second_season_pool_refills() -> void:
	var rows := LeagueCupPoolRows.for_country("Scotland", 0, {}, {})
	var roles := {}
	var seen := {}
	for row in rows:
		var key := "%s:%s" % [str(row["comp"]), str(row["role"])]
		roles[key] = int(roles.get(key, 0)) + 1
		var club := str(row["club"])
		var unique := "%s:%s" % [str(row["comp"]), club]
		assert_false(seen.has(unique), "%s enters %s twice" % [club, str(row["comp"])])
		seen[unique] = true
	assert_eq(int(roles.get("SCUP:R1", 0)), 40, "the refill's opening round is not forty")
	assert_eq(int(roles.get("SCUP:R32", 0)), 12, "the refill's round of 32 is not twelve")
	assert_eq(int(roles.get("SLC:R1", 0)), 22, "the refill's League Cup is not twenty-two")
	assert_eq(int(roles.get("SLC:R16", 0)), 5, "the refill's byes are not five")
