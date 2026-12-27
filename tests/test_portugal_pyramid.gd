extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_portugal_pyramid")
var CACHE_DIR := TestScratch.dir("cache_test_portugal_pyramid")
const SEED := 5151
const PORTUGUESE := ["LP1", "LP2"]
const PRISTINE := "_pristine.sqlite"

var season = null
var slug := ""
var expected_bracket: Dictionary = {}


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = _finished("Portuguese Pair", SEED, PORTUGUESE)
	assert_not_null(season, "the Portuguese pair season was not created")
	slug = season.save.slug
	expected_bracket = LeaguePlayoffs.build(season, "LP2")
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


func _finished(name: String, seed: int, comps: Array):
	var built = TestPristineSeasons.create(name, "generated", "fixture_days", seed, comps)
	if built == null:
		return null
	TestSeasonMint.mark_finished(built)
	return built


func _snapshot_as(name: String) -> void:
	if season == null or season.save == null:
		return
	TestSeasonMint.snapshot(season, SAVE_DIR, name)


func _fresh():
	if season != null:
		season.close()
	season = TestSeasonMint.restore(SAVE_DIR, slug, PRISTINE)
	assert_not_null(season, "the Portuguese pair did not reopen")
	return season


func test_the_seed_ships_the_portuguese_pair() -> void:
	for cid in PORTUGUESE:
		assert_true(PLCompetitions.exists(cid), "the seed carries no %s" % cid)
	assert_eq(int(PLCompetitions.clubs("LP1")), 18, "Liga Portugal is not eighteen clubs")
	assert_eq(int(PLCompetitions.clubs("LP2")), 18, "Liga Portugal 2 is not eighteen clubs")
	for cid in PORTUGUESE:
		for club_id in TeamData.team_ids(cid):
			var team := TeamData.get_team(str(club_id))
			assert_eq((team["starters"] as Array).size(), 11, "%s has no XI" % club_id)
			assert_true(str(team.get("stadium", "")) != "", "%s has no ground" % club_id)


func test_the_tier_graph_chains_portugal() -> void:
	assert_eq(LeagueTiers.chain("Portugal"), ["LP1", "LP2"], "the Portuguese chain is wrong")
	assert_eq(LeagueTiers.country_of("LP2"), "Portugal", "Liga Portugal 2 does not read Portugal")
	assert_eq(LeagueTiers.above("LP2"), "LP1", "Liga Portugal 2's tier above is wrong")
	assert_eq(LeagueTiers.below("LP1"), "LP2", "Liga Portugal's tier below is wrong")
	assert_eq(LeagueTiers.pairs(PORTUGUESE), [["LP1", "LP2"]], "the Portuguese pair is not one link")


func test_every_portuguese_tier_has_its_own_rules_row() -> void:
	var lp1 := LeagueRules.template("LP1")
	var lp2 := LeagueRules.template("LP2")
	assert_eq(int(lp1["clubs"]), 18, "Liga Portugal changed size")
	assert_eq(int(lp1["matchdays"]), 34, "Liga Portugal changed matchdays")
	assert_eq(int(lp1["relegation_places"]), 2, "Liga Portugal drops two directly")
	assert_eq(int(lp1["relegation_playoff_places"]), 1, "the 16th does not play the play-off")
	assert_eq(int(lp1["ucl_places"]), 2, "Liga Portugal's UCL band changed")
	assert_eq(int(lp1["uel_places"]), 1, "Liga Portugal's UEL band changed")
	assert_eq(int(lp1["uecl_places"]), 1, "Liga Portugal's UECL band changed")
	assert_eq(int(lp2["clubs"]), 18, "Liga Portugal 2 is not eighteen clubs")
	assert_eq(int(lp2["promotion_places"]), 2, "Liga Portugal 2 promotes two directly")
	assert_eq(int(lp2["promotion_playoff_places"]), 1, "the play-off place is not one")
	assert_eq(int(lp2["relegation_places"]), 0, "Liga Portugal 2 ships a direct drop")
	assert_eq(int(lp2["floor_places"]), 2, "the Liga Portugal 2 floor band is not two")
	assert_eq(str(lp2["playoff_format"]), "portugal_playoff", "the Liga Portugal 2 bracket changed")


func test_the_bands_read_each_portuguese_tier() -> void:
	var lp1 := LeagueRules.template("LP1")
	assert_eq(LeagueRules.zone(1, lp1), "ucl", "the Liga Portugal champion is not in Europe")
	assert_eq(LeagueRules.zone(2, lp1), "ucl", "the second lost its UCL band")
	assert_eq(LeagueRules.zone(3, lp1), "uel", "the third is not UEL")
	assert_eq(LeagueRules.zone(4, lp1), "uecl", "the fourth is not UECL")
	assert_eq(LeagueRules.zone(16, lp1), "barrage", "the 16th does not play the play-off")
	assert_eq(LeagueRules.zone(17, lp1), "relegation", "the 17th does not go down")
	assert_eq(LeagueRules.zone(18, lp1), "relegation", "the 18th does not go down")
	var lp2 := LeagueRules.template("LP2")
	assert_eq(LeagueRules.zone(1, lp2), "promotion", "the Liga Portugal 2 winner does not go up")
	assert_eq(LeagueRules.zone(2, lp2), "promotion", "the runner-up does not go up")
	assert_eq(LeagueRules.zone(3, lp2), "playoff", "the third is not in the play-off")
	assert_eq(LeagueRules.zone(17, lp2), "relegation", "the 17th does not read RELEGATED")
	assert_eq(LeagueRules.zone(18, lp2), "relegation", "the 18th does not read RELEGATED")


func test_the_pair_builds_two_full_calendars() -> void:
	var current = _fresh()
	assert_eq(current.save.competition_ids(), PORTUGUESE, "the save lost a tier")
	assert_eq(current.record.fixtures.all(-1, "LP1").size(), 306, "Liga Portugal is not a double round robin")
	assert_eq(current.record.fixtures.all(-1, "LP2").size(), 306, "Liga Portugal 2 is not a double round robin")
	assert_eq(current.record.standings.table("LP1").size(), 18, "the LP1 table is the wrong size")
	assert_eq(current.record.standings.table("LP2").size(), 18, "the LP2 table is the wrong size")
	current.close()


func test_the_playoff_brackets_one_two_leg_tie() -> void:
	var current = _fresh()
	var bracket := LeaguePlayoffs.build(current, "LP2")
	assert_false(bracket.is_empty(), "a finished Liga Portugal 2 has no play-off")
	assert_eq(str(bracket["format"]), "portugal_playoff", "the bracket changed shape")
	var rounds: Array = bracket["rounds"]
	assert_eq(rounds.size(), 1, "the play-off is not one round")
	assert_eq(str((rounds[0] as Dictionary)["name"]), "PLAY-OFF", "the round moved")
	var tie: Dictionary = (rounds[0]["ties"] as Array)[0]
	assert_eq((tie["legs"] as Array).size(), 2, "the play-off is not two legs")
	assert_true(str(tie.get("leg_order", "")) != "", "the bracket prints no drawn leg order")
	assert_true(str(tie["decided_by"]) in ["aggregate", "extra time", "penalties"],
		"the play-off settled on an unknown law")
	current.close()


func test_the_playoff_pairs_the_lp1_sixteenth_with_an_eligible_lp2_club() -> void:
	var current = _fresh()
	var bracket := LeaguePlayoffs.build(current, "LP2")
	var tie: Dictionary = ((bracket["rounds"] as Array)[0] as Dictionary)["ties"][0]
	var top_table: Array = current.record.standings.table("LP1")
	var sixteenth := str((top_table[top_table.size() - 3] as Dictionary)["club_id"])
	assert_true(str(tie["home"]) == sixteenth or str(tie["away"]) == sixteenth,
		"the LP1 sixteenth is not in the play-off")
	var second_id := str(tie["home"]) if str(tie["away"]) == sixteenth else str(tie["away"])
	assert_eq(str(PLRepositoryDoors.shared().club(second_id).get("reserve_of", "")), "",
		"the play-off handed a reserve side a place")
	assert_eq(LeaguePyramid.competition_of(second_id), "LP2",
		"the challenger is not a Liga Portugal 2 club")
	current.close()


func test_a_reserve_side_never_takes_a_promotion_place() -> void:
	var current = _fresh()
	var bracket := LeaguePlayoffs.build(current, "LP2")
	var promoted := str(bracket.get("promoted_club_id", ""))
	if promoted != "":
		assert_eq(str(PLRepositoryDoors.shared().club(promoted).get("reserve_of", "")), "",
			"a reserve side won promotion")
	assert_true(PortugalBTeams.is_filial(str(TeamData.team_ids("LP2").filter(
		func(id): return str(PLRepositoryDoors.shared().club(str(id)).get("reserve_of", "")) != ""
	)[0])), "the seed ships no reserve side")
	current.close()


func test_the_conditional_swap_keeps_both_leagues_at_eighteen() -> void:
	var current = _fresh()
	var summary = current.summary()
	var pyramid: Dictionary = summary.get("pyramid", {})
	var links: Array = pyramid.get("links", [])
	assert_eq(links.size(), 1, "the Portuguese pair is not one link")
	var link: Dictionary = links[0]
	assert_eq((link["to_top"] as Array).size(), (link["to_bottom"] as Array).size(),
		"the Portuguese swap branches are not equal in size")
	assert_eq(int(PLCompetitions.clubs("LP1")), 18, "Liga Portugal changed size in the swap")
	assert_eq(int(PLCompetitions.clubs("LP2")), 18, "Liga Portugal 2 changed size in the swap")
	current.close()


func test_one_seed_settles_one_playoff() -> void:
	var current = _fresh()
	var bracket := LeaguePlayoffs.build(current, "LP2")
	current.close()
	assert_eq(bracket["rounds"], expected_bracket["rounds"],
		"the play-off differs for one seed")
	assert_eq(str(bracket["winner_club_id"]), str(expected_bracket["winner_club_id"]),
		"the play-off winner moved between runs of one seed")


func test_the_ladder_guards_refuse_what_is_not_a_finished_pair() -> void:
	var current = _fresh()
	assert_false(PortugalPlayoff.runs(null, "LP2"), "a null season ran the play-off")
	assert_false(PortugalPlayoff.runs(current, "LP1"), "the play-off ran off Liga Portugal")
	assert_false(PortugalPlayoff.format({"playoff_format": "french_ligue2_ladder"}),
		"the format guard read another ladder")
	assert_true(PortugalPlayoff.format({"playoff_format": "portugal_playoff"}),
		"the format guard dropped its own ladder")
	assert_true(PortugalPlayoff.build(current, "LP2",
		{"playoff_format": "french_ligue2_ladder"}).is_empty(),
		"the build ran on another format")
	current.close()


func test_the_drawn_leg_order_reads_from_the_season_seed() -> void:
	var current = _fresh()
	var seed := LeagueTie.seed_for(current, "LP2", "PLAY-OFF", "A", "B")
	assert_eq(PortugalPlayoff._drawn_order(current, seed),
		PortugalPlayoff._drawn_order(current, seed), "the drawn leg order is not stable")
	current.close()


func test_the_b_teams_module_refuses_null_inputs() -> void:
	assert_false(PortugalBTeams.dropped(null, "POR-X1"), "a null save read dropped")
	assert_false(PortugalBTeams.dropped(LeagueSave.current, "ENG-MUN1"),
		"a senior read dropped")
	assert_eq(PortugalBTeams.reason(null, "POR-X1"), "", "a null save carried a reason")
	assert_eq(PortugalBTeams.clashes([]).size(), 0, "no active LP2 still clashed")
	assert_eq(PortugalBTeams.resolve(null).size(), 0, "a null season resolved a clash")
	var current = _fresh()
	assert_eq(PortugalBTeams.resolve(current).size(), 0,
		"a clean Portuguese pair raised a cohabitation clash")
	current.close()


func test_the_playoff_reaches_extra_time_and_penalties() -> void:
	var current = _fresh()
	var table: Array = current.record.standings.table("LP2")
	var top_table: Array = current.record.standings.table("LP1")
	var second := LeagueTie.seed_at(table, 2)
	var top := LeagueTie.seed_at(top_table, top_table.size() - 3)
	var base := int(current.rng.seed)
	var reached := ""
	for salt in range(2000):
		current.rng.seed = base + salt * 7919
		var tie := PortugalPlayoff._two_legs(current, second, top)
		var decided := str(tie.get("decided_by", ""))
		if decided == "extra time" or decided == "penalties":
			reached = decided
			break
	current.rng.seed = base
	assert_true(reached != "", "no seed reached a level aggregate in 2000 tries")
	assert_eq((current.record.standings.table("LP2") as Array).size(), 18,
		"the level-aggregate search disturbed the table")
	current.close()


func test_the_seed_order_reads_the_prior_season_archive() -> void:
	var current = _fresh()
	var played = current.save.season_index() - 1
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for cid in PORTUGUESE:
		var pos := 0
		for club_id in TeamData.team_ids(cid):
			pos += 1
			PLDatabase.execute(
				"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
				+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
				[played, cid, str(club_id),
				 str(PLRepositoryDoors.shared().club(str(club_id)).get("name", "")), pos, 100 - pos])
	PLDatabase.transaction("COMMIT;")
	var field: Array = []
	for club_id in TeamData.team_ids("LP1"):
		field.append(str(club_id))
	var ordered := LeagueCupDraw._seed_order(current, field)
	assert_eq(ordered.size(), field.size(), "the seed order dropped a club")
	var lp1 := LeagueCupPoolRows.places(played, "LP1")
	assert_eq(str(ordered[0]), str(lp1[0]), "the seed order did not put the champion first")
	var pairs := LeagueCupDraw._seeded(current, "TDL", "QF", field.slice(0, 8))
	assert_eq(pairs.size(), 4, "the seeded draw is not four ties")
	current.close()


func test_the_summary_names_a_filial_drop_reason() -> void:
	var current = _fresh()
	var filial := ""
	for club_id in TeamData.team_ids("LP2"):
		if PortugalBTeams.is_filial(str(club_id)):
			filial = str(club_id)
			break
	assert_true(filial != "", "the seed ships no Liga Portugal 2 reserve side")
	var names: Array = []
	names.append(filial)
	current.save.put_meta("por_dropped", ",".join(PackedStringArray(names)))
	var section := LeagueSeasonSummary._section(current, "LP2")
	var found := false
	for row in (section.get("relegated", []) as Array):
		if str((row as Dictionary).get("club_id", "")) == filial:
			assert_eq(str((row as Dictionary).get("reason", "")), "SENIOR ENTERED THE TIER",
				"the relegated reserve row carries no drop reason")
			found = true
	assert_true(found, "the reserve did not sit in the relegation band")
	current.save.put_meta("por_dropped", "")
	current.close()


func test_the_geometry_scans_the_portuguese_pair_clean() -> void:
	var current = _fresh()
	var actives: Array = current.save.actives
	var breaches := GeometryPyramidScopes.balance_breaches(actives)
	assert_eq(breaches.size(), 0, "the Portuguese pair scanned with a geometry breach")
	current.close()


func test_the_geometry_reports_a_reserve_above_its_senior() -> void:
	var current = _fresh()
	var filial := ""
	for club_id in TeamData.team_ids("LP2"):
		if PortugalBTeams.is_filial(str(club_id)):
			filial = str(club_id)
			break
	var senior := PortugalBTeams.senior_of(filial)
	LeaguePyramid.move_club(filial, "LP1")
	LeaguePyramid.move_club(senior, "LP2")
	var breaches := GeometryPyramidScopes.balance_breaches(current.save.actives)
	assert_true(breaches.size() > 0, "a reserve above its senior was not reported")
	LeaguePyramid.move_club(filial, "LP2")
	var together := GeometryPyramidScopes.balance_breaches(current.save.actives)
	assert_true(together.size() > 0, "a reserve sharing its senior's tier was not reported")
	current.close()


func test_the_geometry_reads_the_conditional_balance() -> void:
	var current = _fresh()
	var rules = current.save.rules_for("LP2")
	var top_rules = current.save.rules_for("LP1")
	var balanced := GeometryPyramidScopes.conditional_balance("LP1", "LP2", rules,
		int(top_rules.get("relegation_places", 0)))
	assert_true(balanced.is_empty(), "the balanced Portuguese pair was reported")
	rules["promotion_places"] = 5
	var broken := GeometryPyramidScopes.conditional_balance("LP1", "LP2", rules,
		int(top_rules.get("relegation_places", 0)))
	assert_true(broken.size() > 0, "an unbalanced Portuguese pair was not reported")
	current.close()


func test_the_b_teams_module_reads_filials_and_seniors() -> void:
	var current = _fresh()
	var lp2 := TeamData.team_ids("LP2")
	var filial := ""
	for club_id in lp2:
		if PortugalBTeams.is_filial(str(club_id)):
			filial = str(club_id)
			break
	assert_true(filial != "", "the seed ships no Liga Portugal 2 reserve side")
	assert_true(PortugalBTeams.senior_of(filial) != "", "the reserve has no senior")
	assert_false(PortugalPlayoff._eligible(filial), "PortugalPlayoff listed a filial")
	assert_true(PortugalPlayoff._eligible(str(TeamData.team_ids("LP1")[0])),
		"PortugalPlayoff dropped a senior")
	assert_eq(PortugalBTeams.tier_of(filial), "LP2", "the reserve is not in Liga Portugal 2")
	assert_false(PortugalBTeams.dropped(current.save, filial), "a fresh reserve reads dropped")
	assert_eq(PortugalBTeams.reason(current.save, filial), "", "a fresh reserve carries a reason")
	assert_false(PortugalBTeams.is_filial(str(TeamData.team_ids("LP1")[0])),
		"a senior reads as a filial")
	current.close()


func test_a_cohabitation_clash_names_the_drop_reason() -> void:
	var current = _fresh()
	var filial := ""
	for club_id in TeamData.team_ids("LP2"):
		if PortugalBTeams.is_filial(str(club_id)):
			filial = str(club_id)
			break
	var senior := PortugalBTeams.senior_of(filial)
	LeaguePyramid.move_club(senior, "LP2")
	var found := PortugalBTeams.resolve(current)
	assert_true(found.size() > 0, "a senior in the reserve's tier did not clash")
	assert_true(PortugalBTeams.dropped(current.save, filial), "the reserve was not recorded")
	assert_eq(PortugalBTeams.reason(current.save, filial), "SENIOR ENTERED THE TIER",
		"the drop reason is not named")
	assert_eq(LeaguePyramid.competition_of(filial), "TDP",
		"the reserve still sits in Liga Portugal 2")
	assert_eq(PLCompetitions.clubs("LP2"), 18, "Liga Portugal 2 is not eighteen after the drop")
	LeaguePyramid.move_club(senior, "LP1")
	current.close()


func test_the_filial_drop_refills_the_second_tier() -> void:
	var current = _fresh()
	var filial := ""
	for club_id in TeamData.team_ids("LP2"):
		if PortugalBTeams.is_filial(str(club_id)):
			filial = str(club_id)
			break
	var senior := PortugalBTeams.senior_of(filial)
	LeaguePyramid.move_club(senior, "LP2")
	var leaving := ""
	for club_id in TeamData.team_ids("LP2"):
		var other := str(club_id)
		if other != filial and not PortugalBTeams.is_filial(other):
			leaving = other
			break
	LeaguePyramid.move_club(leaving, "LP1")
	assert_eq(PLCompetitions.clubs("LP2"), 18, "the simulated swap is not eighteen")
	var found := PortugalBTeams.resolve(current)
	assert_true(found.size() > 0, "the cohabitation did not clash")
	assert_eq(PLCompetitions.clubs("LP2"), 18,
		"the refill did not keep Liga Portugal 2 at eighteen")
	assert_false(TeamData.team_ids("LP2").has(filial),
		"the reserve stayed in Liga Portugal 2")
	assert_eq(LeaguePyramid.competition_of(filial), "TDP",
		"the reserve left the playable pyramid")
	var refilled: Array = (found[0] as Dictionary).get("refilled", [])
	assert_true(refilled.size() > 0, "the drop promoted no replacement")
	for club_id in refilled:
		assert_true(TeamData.team_ids("LP2").has(str(club_id)),
			"the replacement missed Liga Portugal 2")
	assert_true(PortugalBTeams.is_filial(str(refilled[0])),
		"the replacement changed the reserve mix")
	assert_eq(PortugalBTeams.tier_of(PortugalBTeams.senior_of(str(refilled[0]))), "LP1",
		"the replacement reserve has no senior in Liga Portugal")
	var reserves := 0
	for club_id in TeamData.team_ids("LP2"):
		if PortugalBTeams.is_filial(str(club_id)):
			reserves += 1
	assert_eq(reserves, 2, "the repêchage changed the Liga Portugal 2 reserve count")
	assert_true(LeagueCup.entrants("TDP", "R1").has(filial),
		"the dropped reserve did not join the Taça pool")
	assert_eq(LeagueCup.entrants("TDP", "R1").size(), 24,
		"the Taça opening pool changed size")
	current.close()


func _relabel_custom(old: String, new: String, overrides: Dictionary) -> void:
	var rules := LeagueRulesStore.declared(old).duplicate(true)
	for key in overrides.keys():
		rules[key] = overrides[key]
	rules["kind"] = "league"
	var row := PLDatabase.row("SELECT name, short_name, season_label FROM competition WHERE id = ?;",
		[old])
	PLDatabase.execute("INSERT OR REPLACE INTO competition (id, name, short_name, season_label, "
		+ "country, rules) VALUES (?, ?, ?, ?, 'Atlantis', ?);",
		[new, str(row.get("name", new)), str(row.get("short_name", new)),
			str(row.get("season_label", "")), JSON.stringify(rules)])
	for table in ["club", "league_fixture", "save_competition"]:
		PLDatabase.execute("UPDATE %s SET competition_id = ? WHERE competition_id = ?;" % table,
			[new, old])
	LeagueRulesStore.write(new, rules)


func test_a_custom_league_runs_the_portugal_playoff() -> void:
	var current = _fresh()
	_relabel_custom("LP1", "CTOP", {"link": {"mode": "standalone", "chain": "CustomLand"}})
	_relabel_custom("LP2", "CBOT", {
		"playoff_format": "portugal_playoff",
		"link": {"mode": "attach_below", "parent": "CTOP"},
	})
	PLDatabase.invalidate_caches()
	current.save.reload()
	current.record.standings.recompute()
	assert_eq(LeagueTiers.above("CBOT"), "CTOP", "the custom league has no parent")
	assert_true(PortugalPlayoff.runs(current, "CBOT"), "the custom pair skipped the play-off")
	assert_false(PortugalPlayoff.runs(current, "CTOP"), "the custom top tier claimed the play-off")
	var bracket := LeaguePlayoffs.build(current, "CBOT")
	assert_false(bracket.is_empty(), "the custom pair built no bracket")
	assert_eq(str(bracket.get("format", "")), PortugalPlayoff.FORMAT, "the bracket changed shape")
	assert_true(str(bracket.get("winner_club_id", "")) != "", "the bracket named no winner")
	var movers := LeaguePyramid.movers(current, {"CBOT": bracket})
	var links: Array = movers.get("links", [])
	assert_eq(links.size(), 1, "the custom pair did not settle one link")
	var link: Dictionary = links[0]
	assert_eq(str(link.get("top", "")), "CTOP", "the custom link lost its top tier")
	assert_eq(str(link.get("bottom", "")), "CBOT", "the custom link lost its lower tier")
	assert_eq((link.get("to_top") as Array).size(), (link.get("to_bottom") as Array).size(),
		"the custom link is unbalanced")
	_fresh()


func test_the_playoff_settles_extra_time_and_penalties_paths() -> void:
	var current = _fresh()
	var table: Array = current.record.standings.table("LP2")
	var top_table: Array = current.record.standings.table("LP1")
	var second := LeagueTie.seed_at(table, 2)
	var top := LeagueTie.seed_at(top_table, top_table.size() - 3)
	var tie := PortugalPlayoff._two_legs(current, second, top)
	assert_eq((tie["legs"] as Array).size(), 2, "the play-off is not two legs")
	assert_true(str(tie["decided_by"]) in ["aggregate", "extra time", "penalties"],
		"the two-leg tie settled on an unknown law")
	var order := str(tie.get("leg_order", ""))
	assert_true(order == "LP2 HOSTS LEG ONE" or order == "LP1 HOSTS LEG ONE",
		"the bracket prints no drawn leg order")
	var legs: Array = tie["legs"]
	var lp2_hosted := str((legs[0] as Dictionary)["home"]) == str(second["club_id"])
	assert_eq(lp2_hosted, order == "LP2 HOSTS LEG ONE",
		"the leg order print disagrees with the drawn host")
	current.close()
