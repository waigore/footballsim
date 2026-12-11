extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_spanish_lower")
var CACHE_DIR := TestScratch.dir("cache_test_spanish_lower")
const SEED := 9241
const CHAIN := ["LL", "LL2", "LL3", "LL4"]
const PRISTINE := "_pristine.sqlite"

var season: LeagueSeason = null
var slug := ""


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = _finished("Spanish Lower", SEED, CHAIN)
	assert_not_null(season, "the four-tier Spanish season was not created")
	slug = season.save.slug
	_snapshot_as(PRISTINE)


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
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
	_mark_finished(built)
	return built


func _mark_finished(built: LeagueSeason) -> void:
	var places := {}
	for cid in built.save.actives:
		var table: Array = built.record.standings.table(str(cid))
		for i in range(table.size()):
			places[str((table[i] as Dictionary)["club_id"])] = i
	for row in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture;"):
		var home_place: int = places.get(str(row["home_club_id"]), 99)
		var away_place: int = places.get(str(row["away_club_id"]), 99)
		var hg := 2 if home_place < away_place else 0
		var ag := 2 if away_place < home_place else 0
		PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
			+ "away_goals = ? WHERE id = ?;", [hg, ag, str(row["id"])])
	built.record.standings.recompute()
	if built.record.fixtures.unplayed() == 0:
		built.save.set_status("complete")


func _snapshot_as(name: String) -> void:
	if season == null or season.save == null:
		return
	season.save.ensure_open()
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(season.save.path)
	var out := FileAccess.open(SAVE_DIR.path_join(name), FileAccess.WRITE)
	if out != null and not bytes.is_empty():
		out.store_buffer(bytes)
		out.close()
	season.save.ensure_open()


func _restore(name: String) -> LeagueSeason:
	if season != null:
		season.close()
		season = null
	LeagueSeason.active = null
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(SAVE_DIR.path_join(name))
	var dest := SAVE_DIR.path_join(slug + LeagueSave.EXT)
	var out := FileAccess.open(dest, FileAccess.WRITE)
	assert_true(out != null and not bytes.is_empty(), "the pristine save was missing")
	out.store_buffer(bytes)
	out.close()
	season = LeagueSeason.open(slug)
	assert_not_null(season, "the Spanish save did not reopen")
	return season


func _fresh() -> LeagueSeason:
	return _restore(PRISTINE)


func test_the_seed_ships_the_two_new_tiers() -> void:
	for cid in ["LL3", "LL4"]:
		assert_true(PLCompetitions.exists(str(cid)), "the seed carries no %s" % cid)
	assert_eq(int(PLCompetitions.clubs("LL3")), 40, "Primera Federación is not 40 clubs")
	assert_eq(int(PLCompetitions.clubs("LL4")), 90, "Segunda Federación is not 90 clubs")
	for club_id in TeamData.team_ids("LL3"):
		var team := TeamData.get_team(str(club_id))
		assert_eq((team["starters"] as Array).size(), 11, "%s has no XI" % club_id)
		assert_true(str(team.get("stadium", "")) != "", "%s has no ground" % club_id)


func test_the_major_filiales_are_present_and_named() -> void:
	var wanted := {}
	for club_id in TeamData.team_ids("LL3"):
		var club := PLRepositoryDoors.shared().club(str(club_id))
		wanted[str(club.get("name", ""))] = club
	for name in ["Bilbao Athletic", "Real Madrid Castilla", "Villarreal B",
			"Atlético Madrileño", "Deportivo Fabril"]:
		assert_true(wanted.has(name), "%s is missing from Primera Federación" % name)
	var ll4 := {}
	for club_id in TeamData.team_ids("LL4"):
		var club := PLRepositoryDoors.shared().club(str(club_id))
		ll4[str(club.get("name", ""))] = club
	for name in ["Barcelona Atlètic", "Valencia Mestalla", "Castellón B", "Sevilla Atlético"]:
		assert_true(ll4.has(name), "%s is missing from Segunda Federación" % name)


func test_every_filial_names_a_senior_in_the_seed() -> void:
	var found := 0
	for cid in ["LL3", "LL4"]:
		for club_id in TeamData.team_ids(str(cid)):
			var club := PLRepositoryDoors.shared().club(str(club_id))
			var senior := str(club.get("reserve_of", ""))
			if senior == "":
				continue
			found += 1
			var senior_club := PLRepositoryDoors.shared().club(senior)
			assert_false(senior_club.is_empty(), "%s names a senior not in the seed" % club_id)
			assert_true(str(senior_club.get("competition_id", "")) in ["LL", "LL2"],
				"%s's senior is not in the top two tiers" % club_id)
	assert_gt(found, 15, "the seed lost its lower-tier filiales")


func test_every_grouped_tier_has_its_rules_row() -> void:
	var ll3 := LeagueRulesTemplates.template("LL3")
	assert_eq(int(ll3["clubs"]), 20, "Primera Federación is not 20 per group")
	assert_eq(int(ll3["groups"]), 2, "Primera Federación is not two groups")
	assert_eq(int(ll3["matchdays"]), 38, "Primera Federación is not 38 matchdays")
	assert_eq(int(ll3["promotion_places"]), 1, "a Primera Federación group promotes one champion")
	assert_eq(int(ll3["promotion_playoff_places"]), 4, "the Primera bracket is not 4th-5th places")
	assert_eq(int(ll3["relegation_places"]), 5, "Primera Federación drops five per group")
	assert_eq(str(ll3["playoff_format"]), "primera_fed_eight", "Primera is on the wrong ladder")
	var ll4 := LeagueRulesTemplates.template("LL4")
	assert_eq(int(ll4["clubs"]), 18, "Segunda Federación is not 18 per group")
	assert_eq(int(ll4["groups"]), 5, "Segunda Federación is not five groups")
	assert_eq(int(ll4["matchdays"]), 34, "Segunda Federación is not 34 matchdays")
	assert_eq(int(ll4["permanence_places"]), 2, "Segunda Federación lost its permanence play-out")
	assert_eq(str(ll4["playoff_format"]), "segunda_fed_twenty", "Segunda is on the wrong ladder")


func test_the_save_builds_every_group_and_calendar() -> void:
	var current := _fresh()
	assert_eq(current.save.competition_ids(), CHAIN, "the save lost a tier")
	assert_eq(current.record.fixtures.all(-1, "LL3").size(), 760,
		"Primera Federación is not two 20-club double round robins")
	assert_eq(current.record.fixtures.all(-1, "LL4").size(), 1530,
		"Segunda Federación is not five 18-club double round robins")
	assert_eq(LeagueGroups.groups_of("LL3").size(), 2, "Primera Federación has the wrong group count")
	assert_eq(LeagueGroups.groups_of("LL4").size(), 5, "Segunda Federación has the wrong group count")
	for group_id in LeagueGroups.groups_of("LL3"):
		assert_eq(LeagueGroups.members("LL3", str(group_id)).size(), 20,
			"a Primera Federación group is not 20 clubs")
	for group_id in LeagueGroups.groups_of("LL4"):
		assert_eq(LeagueGroups.members("LL4", str(group_id)).size(), 18,
			"a Segunda Federación group is not 18 clubs")
	var table := current.record.standings.table("LL4")
	assert_eq(table.size(), 90, "the Segunda Federación table is the wrong size")
	var by_group := {}
	for row in table:
		by_group[str(row.get("group", ""))] = true
	assert_eq(by_group.size(), 5, "the Segunda Federación table lost a group")
	current.close()


func test_a_group_table_ranks_inside_its_group() -> void:
	var current := _fresh()
	var table := LeagueGroups.table("LL3", "A")
	assert_eq(table.size(), 20, "a Primera Federación group table is not 20 rows")
	for i in range(table.size()):
		assert_eq(int((table[i] as Dictionary)["position"]), i + 1,
			"a group table is not numbered from one")
	var names := {}
	for row in table:
		names[str((row as Dictionary)["club_name"])] = true
	for row in LeagueGroups.table("LL3", "B"):
		assert_false(names.has(str((row as Dictionary)["club_name"])),
			"a club appears in two Primera Federación groups")
	current.close()


func test_the_primera_ladder_seeds_each_group_and_promotes_two() -> void:
	var current := _fresh()
	var rules := current.save.rules_for("LL3")
	var seeds := LeagueSpainLadder.group_seeds("LL3", rules)
	assert_eq(seeds.size(), 8, "the Primera ladder does not seed 4 per group")
	var groups := {}
	for seed in seeds:
		groups[str((seed as Dictionary)["group"])] = true
	assert_eq(groups.size(), 2, "the Primera ladder seeds one group only")
	var bracket := LeagueSpainLadder.build(current, "LL3", rules)
	assert_false(bracket.is_empty(), "a finished Primera Federación has no ladder")
	assert_eq((bracket.get("promoted", []) as Array).size(), 2,
		"the Primera ladder does not promote two")
	for row in bracket.get("rounds", []):
		for tie in (row as Dictionary)["ties"]:
			assert_eq(int((tie as Dictionary)["pens_home"]), -1, "a Spanish tie took penalties")
	current.close()


func test_the_segunda_ladder_promotes_five_and_never_a_filial() -> void:
	var current := _fresh()
	var rules := current.save.rules_for("LL4")
	var seeds := LeagueSpainLadder.group_seeds("LL4", rules)
	for seed in seeds:
		assert_false(LeagueSpainLadder.is_filial(str((seed as Dictionary)["club_id"])),
			"a filial entered the Segunda ladder")
	var bracket := LeagueSpainLadder.build(current, "LL4", rules)
	assert_eq((bracket.get("promoted", []) as Array).size(), 5,
		"the Segunda ladder does not promote five")
	current.close()


func test_the_permanence_play_out_sends_two_down() -> void:
	var current := _fresh()
	var rules := current.save.rules_for("LL4")
	var built := LeagueSpainLadder.permanence_build(current, "LL4", rules)
	assert_false(built.is_empty(), "a finished Segunda Federación has no permanence play-out")
	assert_eq((built.get("relegated", []) as Array).size(), 2,
		"the permanence play-out does not send two down")
	assert_eq((built["rounds"] as Array).size(), 1, "the permanence play-out has one round")
	current.close()


func test_the_four_tier_pyramid_swaps_every_pair() -> void:
	var current := _fresh()
	var summary := current.summary()
	var pyramid: Dictionary = summary.get("pyramid", {})
	assert_true(bool(pyramid.get("applied", false)), "the Spanish pyramid was never applied")
	var links: Array = pyramid.get("links", [])
	assert_eq(links.size(), 3, "the four-tier pyramid is not three links")
	var by_top := {}
	for link in links:
		by_top[str((link as Dictionary)["top"])] = link
	assert_true(by_top.has("LL"), "the pyramid lost the La Liga link")
	assert_true(by_top.has("LL2"), "the pyramid lost the La Liga 2 link")
	assert_true(by_top.has("LL3"), "the pyramid lost the Primera Federación link")
	var ll2_ll3: Dictionary = by_top["LL2"]
	assert_eq((ll2_ll3["to_top"] as Array).size(), 4, "La Liga 2 does not send four up")
	assert_eq((ll2_ll3["to_bottom"] as Array).size(), 4, "La Liga 2 does not drop four")
	var ll3_ll4: Dictionary = by_top["LL3"]
	assert_eq((ll3_ll4["to_top"] as Array).size(), 10,
		"Primera Federación does not send ten up")
	assert_eq((ll3_ll4["to_bottom"] as Array).size(), 10,
		"Primera Federación does not drop ten")
	assert_eq(int(PLCompetitions.clubs("LL3")), 40, "Primera Federación changed size")
	assert_eq(int(PLCompetitions.clubs("LL4")), 90, "Segunda Federación changed size")
	current.close()


func test_a_filial_never_shares_its_senior_tier() -> void:
	var current := _fresh()
	var clashes := LeagueSpainPyramid.filial_clashes(current.save.actives)
	assert_eq(clashes.size(), 0, "a filial shares its senior's tier after the settle")
	current.close()


func test_the_podium_lists_all_four_spanish_tiers() -> void:
	var current := _fresh()
	var summary := current.summary()
	var sections: Array = summary["competitions"]
	assert_eq(sections.size(), 4, "the podium is not one section per Spanish tier")
	var ids: Array = []
	for section in sections:
		ids.append(str((section as Dictionary)["id"]))
	assert_eq(ids, CHAIN, "the podium lost a tier or reordered the chain")
	current.close()
