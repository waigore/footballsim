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


func test_the_bar_matches_the_agreed_reference_values() -> void:
	assert_almost_eq(StrongestXI.stubbornness_bar({"stubborn": 0.68, "reactive": 0.40, "risk": 0.36}),
		12.56, 0.01, "the Forest bar drifted")
	assert_almost_eq(StrongestXI.stubbornness_bar({"stubborn": 0.5, "reactive": 0.5, "risk": 0.5}),
		9.0, 0.01, "the neutral bar drifted")
	assert_eq(StrongestXI.stubbornness_bar({"stubborn": 0.0, "reactive": 1.0, "risk": 1.0}), 0.0,
		"the bar does not clamp at zero")
	assert_gt(StrongestXI.stubbornness_bar({"stubborn": 0.68, "reactive": 0.40, "risk": 0.36}),
		StrongestXI.stubbornness_bar({"stubborn": 0.34, "reactive": 0.70, "risk": 0.60}),
		"the stubborn manager's bar is not the wider one")


func test_a_stubborn_manager_keeps_his_shape_and_a_flexible_one_switches() -> void:
	var fires := 0
	var stubborn := 0
	for club_id in TeamData.team_ids():
		var team := TeamData.get_team(club_id)
		var profile := ManagerData.profile(club_id)
		var preferred := str(team.get("preferred_formation", ""))
		var second := str(team.get("second_formation", ""))
		if preferred == "" or second == "" or second == preferred:
			continue
		var choice := StrongestXI.choose(team, "", "")
		var gap := StrongestXI.shirt_score_sum(StrongestXI.pick_in(team, second)) \
			- StrongestXI.shirt_score_sum(StrongestXI.pick_in(team, preferred))
		if int(choice["chosen"]) == int(preferred):
			assert_true(gap <= StrongestXI.stubbornness_bar(profile) or gap == 0.0,
				"%s kept its shape though the gap clears the bar" % club_id)
			stubborn += 1
		else:
			assert_true(gap > StrongestXI.stubbornness_bar(profile),
				"%s switched inside its bar" % club_id)
			fires += 1
		assert_eq(str(choice["chosen"]), str(StrongestXI.choose(team, "", "")["chosen"]),
			"%s is not a pure pick" % club_id)


func test_the_shirt_score_reads_overall_and_the_fill_is_stable() -> void:
	var team := TeamData.get_team("ENG-MUN1")
	var first := StrongestXI.pick_in(team, "4-4-2")
	var again := StrongestXI.pick_in(team, "4-4-2")
	assert_eq(first.size(), 11, "a catalogue shape did not fill eleven shirts")
	assert_eq(StrongestXI.shirt_score_sum(first), StrongestXI.shirt_score_sum(again),
		"the same squad scored two shapes differently")
	var total := 0.0
	for p in first:
		total += float(p.get("ovr", 0))
	assert_almost_eq(total, StrongestXI.shirt_score_sum(first), 0.0001,
		"the shirt score does not sum the picked overalls")


func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)
