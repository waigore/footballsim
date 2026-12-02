extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_xi_issue58")
var CACHE_DIR := TestScratch.dir("cache_test_xi_issue58")

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()

func after_all() -> void:
	LeagueSave.close()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()

func test_the_xi_is_eleven_distinct_players() -> void:
	var xi := StrongestXI.pick(TeamData.get_team("ENG-MCI1"))
	assert_eq(xi.size(), 11, "the strongest XI is not eleven players")
	var seen := {}
	for p in xi:
		var id := str(p["id"])
		assert_false(seen.has(id), "%s was picked twice" % id)
		seen[id] = true

func test_every_slot_is_filled_by_its_own_line() -> void:
	var team := TeamData.get_team("ENG-MUN1")
	var xi := StrongestXI.pick(team)
	var jobs: Array = TeamData.jobs(str(team["formation"]))
	assert_eq(xi.size(), jobs.size(), "the XI does not cover the formation")
	for i in range(jobs.size()):
		var slot := str(jobs[i])
		var role := str(xi[i]["role"])
		if slot == "GK":
			assert_eq(role, "GK", "an outfielder is in goal")
		else:
			assert_true(str(StrongestXI.FAMILY.get(role, role)) == str(StrongestXI.FAMILY.get(slot, slot)),
				"%s is not covered by a %s player" % [slot, role])
		assert_eq(int(xi[i]["shirt"]), i + 1, "the XI does not carry its shirt index")

func test_the_best_player_in_a_role_starts() -> void:
	var team := TeamData.get_team("ENG-LIV1")
	var xi := StrongestXI.pick(team)
	var picked := {}
	for p in xi:
		picked[str(p["id"])] = true
	var best_striker := {}
	for p in team["starters"] + team["bench"]:
		if str(p["role"]) == "ST" and (best_striker.is_empty() or int(p["ovr"]) > int(best_striker["ovr"])):
			best_striker = p
	assert_false(best_striker.is_empty(), "the squad has no striker")
	assert_true(picked.has(str(best_striker["id"])), "the best striker did not start")

func test_the_choice_is_written_into_the_save() -> void:
	var season := LeagueSeason.create("XI Season", "generated", "fixture_days", 5)
	assert_not_null(season, "the season was not created")
	var applied := StrongestXI.apply_all()
	assert_eq(applied, 20, "not every club got its XI")
	for club_id in ["ENG-MUN1", "ENG-MCI1", "ENG-ARS1"]:
		var team := TeamData.get_team(club_id)
		assert_eq(team["starters"].size(), 11, "%s does not field eleven" % club_id)
		var xi := StrongestXI.pick(team)
		assert_eq(str(xi[0]["id"]), str(team["starters"][0]["id"]), "%s did not keep its chosen XI" % club_id)
		var rows: Array = PLRepository.shared().squad(club_id)
		for i in range(rows.size()):
			var row: Dictionary = rows[i]
			var expected := "starters" if i < 11 else "bench"
			assert_eq(str(row["squad"]), expected, "%s does not carry its XI order" % club_id)
	season.close()

func test_an_unknown_club_is_not_applied() -> void:
	LeagueSave.create("XI Errors", LeagueRules.defaults())
	assert_false(StrongestXI.apply("NOPE"), "an unknown club got an XI")
	assert_eq(StrongestXI.pick({}).size(), 0, "an empty team produced players")

func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)
