extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_french_pyramid")
var CACHE_DIR := TestScratch.dir("cache_test_french_pyramid")
const SEED := 4242
const FRENCH := ["FL", "FL2"]
const PRISTINE := "_pristine.sqlite"

var season: LeagueSeason = null
var slug := ""
var expected_bracket: Dictionary = {}


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = _finished("French Pair", SEED, FRENCH)
	assert_not_null(season, "the French pair season was not created")
	slug = season.save.slug
	expected_bracket = LeaguePlayoffs.build(season, "FL2")
	_snapshot_as(PRISTINE)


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


func _finished(name: String, seed: int, comps: Array) -> LeagueSeason:
	var built := LeagueSeason.create(name, "generated", "fixture_days", seed, comps)
	if built == null:
		return null
	TestSeasonMint.mark_finished(built)
	return built


func _snapshot_as(name: String) -> void:
	if season == null or season.save == null:
		return
	TestSeasonMint.snapshot(season, SAVE_DIR, name)


func _fresh() -> LeagueSeason:
	if season != null:
		season.close()
	season = TestSeasonMint.restore(SAVE_DIR, slug, PRISTINE)
	assert_not_null(season, "the French pair did not reopen")
	return season


func test_the_seed_ships_the_french_pair() -> void:
	for cid in FRENCH:
		assert_true(PLCompetitions.exists(cid), "the seed carries no %s" % cid)
	assert_eq(int(PLCompetitions.clubs("FL")), 18, "Ligue 1 is not eighteen clubs")
	assert_eq(int(PLCompetitions.clubs("FL2")), 18, "Ligue 2 is not eighteen clubs")
	for cid in FRENCH:
		for club_id in PLRepositoryCatalogue.shared().club_ids(cid):
			var team := PLRepositoryCatalogue.shared().team(str(club_id))
			assert_eq((team["starters"] as Array).size(), 11, "%s has no XI" % club_id)
			assert_true(str(team.get("stadium", "")) != "", "%s has no ground" % club_id)


func test_the_tier_graph_chains_france() -> void:
	assert_eq(LeagueTiers.chain("France"), ["FL", "FL2"], "the French chain is wrong")
	assert_eq(LeagueTiers.country_of("FL2"), "France", "Ligue 2 does not read France")
	assert_eq(LeagueTiers.above("FL2"), "FL", "Ligue 2's tier above is wrong")
	assert_eq(LeagueTiers.below("FL"), "FL2", "Ligue 1's tier below is wrong")
	assert_eq(LeagueTiers.pairs(FRENCH), [["FL", "FL2"]], "the French pair is not one link")


func test_every_french_tier_has_its_own_rules_row() -> void:
	var fl := LeagueRules.template("FL")
	var fl2 := LeagueRules.template("FL2")
	assert_eq(int(fl["clubs"]), 18, "Ligue 1 changed size")
	assert_eq(int(fl["matchdays"]), 34, "Ligue 1 changed matchdays")
	assert_eq(int(fl["relegation_places"]), 2, "Ligue 1 drops two directly")
	assert_eq(int(fl["relegation_playoff_places"]), 1, "the 16th does not play the barrage")
	assert_eq(int(fl["ucl_places"]), 4, "Ligue 1's UCL band changed")
	assert_eq(int(fl["uel_places"]), 1, "Ligue 1's UEL band changed")
	assert_eq(int(fl["uecl_places"]), 1, "Ligue 1's UECL band changed")
	assert_eq(int(fl2["clubs"]), 18, "Ligue 2 is not eighteen clubs")
	assert_eq(int(fl2["promotion_places"]), 2, "Ligue 2 promotes two directly")
	assert_eq(int(fl2["promotion_playoff_places"]), 3, "the Ligue 2 stepladder is not three")
	assert_eq(int(fl2["relegation_places"]), 0, "Ligue 2 ships a direct drop")
	assert_eq(int(fl2["floor_places"]), 2, "the Ligue 2 floor band is not two")
	assert_eq(str(fl2["playoff_format"]), "french_ligue2_ladder", "the Ligue 2 bracket changed")


func test_the_bands_read_each_french_tier() -> void:
	var fl := LeagueRules.template("FL")
	assert_eq(LeagueRules.zone(1, fl), "ucl", "the Ligue 1 champion is not in Europe")
	assert_eq(LeagueRules.zone(4, fl), "ucl", "the Ligue 1 fourth lost its UCL band")
	assert_eq(LeagueRules.zone(5, fl), "uel", "the fifth is not UEL")
	assert_eq(LeagueRules.zone(6, fl), "uecl", "the sixth is not UECL")
	assert_eq(LeagueRules.zone(16, fl), "barrage", "the 16th does not play the barrage")
	assert_eq(LeagueRules.zone(17, fl), "relegation", "the 17th does not go down")
	assert_eq(LeagueRules.zone(18, fl), "relegation", "the 18th does not go down")
	var fl2 := LeagueRules.template("FL2")
	assert_eq(LeagueRules.zone(1, fl2), "promotion", "the Ligue 2 winner does not go up")
	assert_eq(LeagueRules.zone(2, fl2), "promotion", "the Ligue 2 runner-up does not go up")
	assert_eq(LeagueRules.zone(3, fl2), "playoff", "the third is not in the stepladder")
	assert_eq(LeagueRules.zone(5, fl2), "playoff", "the fifth is not in the stepladder")
	assert_eq(LeagueRules.zone(17, fl2), "relegation", "the 17th does not read RELEGATED")
	assert_eq(LeagueRules.zone(18, fl2), "relegation", "the 18th does not read RELEGATED")


func test_the_pair_builds_two_full_calendars() -> void:
	var current := _fresh()
	assert_eq(current.save.competition_ids(), FRENCH, "the save lost a tier")
	assert_eq(current.record.fixtures.all(-1, "FL").size(), 306, "Ligue 1 is not a double round robin")
	assert_eq(current.record.fixtures.all(-1, "FL2").size(), 306, "Ligue 2 is not a double round robin")
	assert_eq(current.record.standings.table("FL").size(), 18, "the Ligue 1 table is the wrong size")
	assert_eq(current.record.standings.table("FL2").size(), 18, "the Ligue 2 table is the wrong size")
	current.close()


func test_the_stepladder_brackets_three_rounds() -> void:
	var current := _fresh()
	var bracket := LeaguePlayoffs.build(current, "FL2")
	assert_false(bracket.is_empty(), "a finished Ligue 2 has no stepladder")
	assert_eq(str(bracket["format"]), "french_ligue2_ladder", "the bracket changed shape")
	var rounds: Array = bracket["rounds"]
	assert_eq(rounds.size(), 3, "the stepladder is not three rounds")
	assert_eq(str((rounds[0] as Dictionary)["name"]), "PLAY-OFF 1", "the first round moved")
	assert_eq(str((rounds[1] as Dictionary)["name"]), "PLAY-OFF 2", "the second round moved")
	assert_eq(str((rounds[2] as Dictionary)["name"]), "BARRAGE", "the barrage round moved")
	assert_eq(((rounds[0]["ties"] as Array)).size(), 1, "play-off 1 is not one tie")
	assert_eq(((rounds[1]["ties"] as Array)).size(), 1, "play-off 2 is not one tie")
	assert_eq(((rounds[2]["ties"] as Array)).size(), 1, "the barrage is not one tie")
	var first: Dictionary = (rounds[0]["ties"] as Array)[0]
	assert_eq((first["legs"] as Array).size(), 1, "play-off 1 is not a single leg")
	assert_eq(str(first["decided_by"]) in ["ninety", "penalties"], true,
		"play-off 1 played extra time")
	var barrage: Dictionary = (rounds[2]["ties"] as Array)[0]
	assert_eq((barrage["legs"] as Array).size(), 2, "the barrage is not two legs")
	current.close()


func test_the_barrage_legs_open_at_the_ligue_two_club() -> void:
	var current := _fresh()
	var bracket := LeaguePlayoffs.build(current, "FL2")
	var barrage: Dictionary = ((bracket["rounds"] as Array)[2] as Dictionary)["ties"][0]
	var legs: Array = barrage["legs"]
	var top_table: Array = current.record.standings.table("FL")
	var top_club := str((top_table[top_table.size() - 3] as Dictionary)["club_id"])
	assert_eq(str((legs[0] as Dictionary)["home"]), str(barrage.get("away", "")),
		"the first leg is not at the lower of the two clubs")
	assert_eq(str((legs[1] as Dictionary)["home"]), top_club,
		"the second leg is not at the Ligue 1 sixteenth")
	assert_eq(LeaguePyramid.competition_of(str((legs[0] as Dictionary)["home"])), "FL2",
		"the first leg host is not a Ligue 2 club")
	assert_eq(LeaguePyramid.competition_of(str((legs[1] as Dictionary)["home"])), "FL",
		"the second leg host is not a Ligue 1 club")
	current.close()


func test_the_conditional_swap_keeps_both_leagues_at_eighteen() -> void:
	var current := _fresh()
	var summary := current.summary()
	var pyramid: Dictionary = summary.get("pyramid", {})
	assert_true(bool(pyramid.get("applied", false)), "the French swap was never applied")
	var links: Array = pyramid.get("links", [])
	assert_eq(links.size(), 1, "the French pair is not one link")
	var link: Dictionary = links[0]
	assert_eq((link["to_top"] as Array).size(), (link["to_bottom"] as Array).size(),
		"the French swap branches are not equal in size")
	for club_id in link["to_bottom"]:
		assert_eq(LeaguePyramid.competition_of(str(club_id)), "FL2", "%s did not go down" % club_id)
	assert_eq(int(PLCompetitions.clubs("FL")), 18, "Ligue 1 changed size in the swap")
	assert_eq(int(PLCompetitions.clubs("FL2")), 18, "Ligue 2 changed size in the swap")
	current.close()


func test_one_seed_settles_one_stepladder() -> void:
	var current := _fresh()
	var bracket := LeaguePlayoffs.build(current, "FL2")
	current.close()
	assert_eq(bracket["rounds"], expected_bracket["rounds"],
		"the stepladder differs for one seed")
	assert_eq(str(bracket["winner_club_id"]), str(expected_bracket["winner_club_id"]),
		"the stepladder winner moved between runs of one seed")


func test_the_lower_two_host_moves_the_club_two_divisions_down() -> void:
	var fl := str(PLRepositoryCatalogue.shared().club_ids("FL")[0])
	var fl2 := str(PLRepositoryCatalogue.shared().club_ids("FL2")[0])
	var cdf := str(PLRepositoryCatalogue.shared().cups()[0]["id"])
	var stub := ""
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'CDF' AND stub = 1 ORDER BY id LIMIT 1;"):
		stub = str(row["id"])
	assert_true(stub != "", "the Coupe de France ships no stub")
	assert_eq(CupHosting.host_order("CDF", "R8", fl, fl2)[0], fl,
		"a one-division gap did not keep the first club drawn home")
	assert_eq(CupHosting.host_order("CDF", "R8", fl2, fl)[0], fl2,
		"a one-division gap swapped the first club drawn away")
	assert_eq(CupHosting.host_order("CDF", "R8", fl, stub)[0], stub,
		"a two-division gap did not move the tie to the lower club")
	assert_eq(CupHosting.host_order("CDF", "R8", stub, fl)[0], stub,
		"a two-division gap did not keep the first club drawn home")
	assert_true(cdf != "", "the seed carries no cups")


func test_the_ladder_guards_refuse_what_is_not_a_finished_pair() -> void:
	var current := _fresh()
	assert_false(FrenchLigue2Ladder.runs(null, "FL2"), "a null season ran the ladder")
	assert_false(FrenchLigue2Ladder.runs(current, "FL"), "the ladder ran off Ligue 1")
	assert_false(FrenchLigue2Ladder.format({"playoff_format": "dutch_nacompetitie"}),
		"the format guard read another ladder")
	assert_true(FrenchLigue2Ladder.format({"playoff_format": "french_ligue2_ladder"}),
		"the format guard dropped its own ladder")
	assert_true(FrenchLigue2Ladder.build(current, "FL2",
		{"playoff_format": "dutch_nacompetitie"}).is_empty(),
		"the build ran on another format")
	current.close()


func test_a_single_playoff_tie_goes_straight_to_penalties() -> void:
	var current := _fresh()
	var table: Array = current.record.standings.table("FL2")
	var high := LeagueTie.seed_at(table, 3)
	var low := LeagueTie.seed_at(table, 4)
	var tie := FrenchLigue2Ladder._single(current, "PLAY-OFF 1", high, low)
	assert_eq((tie["legs"] as Array).size(), 1, "the play-off is not a single leg")
	var decided := str(tie["decided_by"])
	assert_true(decided == "ninety" or decided == "penalties",
		"a one-leg play-off played extra time")
	assert_eq(int(tie["home_position"]), int(high["position"]),
		"the tie lost its higher seed")
	current.close()


func test_the_barrage_reads_both_legs_and_can_reach_extra_time() -> void:
	var current := _fresh()
	var top_table: Array = current.record.standings.table("FL")
	var second_table: Array = current.record.standings.table("FL2")
	var top := LeagueTie.seed_at(top_table, top_table.size() - 3)
	var second := LeagueTie.seed_at(second_table, 3)
	var tie := FrenchLigue2Ladder._barrage(current, second, top)
	assert_eq((tie["legs"] as Array).size(), 2, "the barrage is not two legs")
	assert_eq(str((tie["legs"] as Array)[0]["home"]), str(second["club_id"]),
		"the first leg is not at the Ligue 2 club")
	assert_eq(str((tie["legs"] as Array)[1]["home"]), str(top["club_id"]),
		"the second leg is not at the Ligue 1 club")
	assert_true(str(tie["decided_by"]) in ["aggregate", "extra time", "penalties"],
		"the barrage settled on an unknown law")
	current.close()


func test_a_missing_side_falls_back_to_the_last_seed() -> void:
	var seeds: Array = [
		{"club_id": "A", "name": "A", "position": 1, "points": 3},
		{"club_id": "B", "name": "B", "position": 2, "points": 1},
	]
	var fallback := LeagueTie.side_of(seeds,
		{"winner_club_id": "ZZ"})
	assert_eq(str(fallback["club_id"]), "B", "the fallback did not take the last seed")
	var found := LeagueTie.side_of(seeds, {"winner_club_id": "A"})
	assert_eq(str(found["club_id"]), "A", "the side did not find the winner")


func test_the_geometry_reads_the_two_division_host_and_the_conditional_balance() -> void:
	var current := _fresh()
	var fl := str(PLRepositoryCatalogue.shared().club_ids("FL")[0])
	var fl2 := str(PLRepositoryCatalogue.shared().club_ids("FL2")[0])
	var stub := ""
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'CDF' AND stub = 1 ORDER BY id LIMIT 1;"):
		stub = str(row["id"])
	assert_eq(GeometryCupScopes.host_home("lower_two", fl, stub), stub,
		"the oracle did not hand a two-division tie to the lower club")
	assert_eq(GeometryCupScopes.host_home("lower_two", fl, fl2), fl,
		"the oracle moved a one-division tie off the first club drawn")
	var rules := current.save.rules_for("FL2")
	var top_rules := current.save.rules_for("FL")
	var balanced := GeometryPyramidScopes.conditional_balance("FL", "FL2", rules,
		int(top_rules.get("relegation_places", 0)))
	assert_true(balanced.is_empty(), "the balanced French pair was reported")
	rules["promotion_places"] = 5
	var broken := GeometryPyramidScopes.conditional_balance("FL", "FL2", rules,
		int(top_rules.get("relegation_places", 0)))
	assert_true(broken.size() > 0, "an unbalanced French pair was not reported")
	current.close()


func test_the_cup_draw_note_names_the_two_division_rule() -> void:
	var note := WikiCup.draw_note("CDF", "R8")
	assert_true(note.contains("TWO DIVISIONS LOWER"),
		"the Coupe de France draw note lost its hosting rule")
	assert_eq(WikiCup.draw_note("CDF", "F"), "STADE DE FRANCE  ·  NO HOME ADVANTAGE",
		"the final does not read as neutral at the Stade de France")
