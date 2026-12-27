extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_belgium_pyramid")
var CACHE_DIR := TestScratch.dir("cache_test_belgium_pyramid")
const SEED := 7171
const BELGIAN := ["JP", "CPL"]
const PRISTINE := "_pristine.sqlite"

var season = null
var slug := ""


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = _finished("Belgian Pair", SEED, BELGIAN)
	assert_not_null(season, "the Belgian pair season was not created")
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
	assert_not_null(season, "the Belgian pair did not reopen")
	return season


func test_the_seed_ships_the_belgian_pair() -> void:
	for cid in BELGIAN:
		assert_true(PLCompetitions.exists(cid), "the seed carries no %s" % cid)
	assert_eq(int(PLCompetitions.clubs("JP")), 18, "the Pro League is not eighteen clubs")
	assert_eq(int(PLCompetitions.clubs("CPL")), 16, "the Challenger Pro League is not sixteen clubs")
	for cid in BELGIAN:
		for club_id in TeamData.team_ids(cid):
			var team := TeamData.get_team(str(club_id))
			assert_eq((team["starters"] as Array).size(), 11, "%s has no XI" % club_id)
			assert_true(str(team.get("stadium", "")) != "", "%s has no ground" % club_id)


func test_the_tier_graph_chains_belgium() -> void:
	assert_eq(LeagueTiers.chain("Belgium"), ["JP", "CPL"], "the Belgian chain is wrong")
	assert_eq(LeagueTiers.country_of("CPL"), "Belgium", "the Challenger Pro League does not read Belgium")
	assert_eq(LeagueTiers.above("CPL"), "JP", "the Challenger's tier above is wrong")
	assert_eq(LeagueTiers.below("JP"), "CPL", "the Pro League's tier below is wrong")
	assert_eq(LeagueTiers.pairs(BELGIAN), [["JP", "CPL"]], "the Belgian pair is not one link")


func test_every_belgian_tier_has_its_own_rules_row() -> void:
	var jp := LeagueRules.template("JP")
	var cpl := LeagueRules.template("CPL")
	assert_eq(int(jp["clubs"]), 18, "the Pro League changed size")
	assert_eq(int(jp["matchdays"]), 34, "the Pro League changed matchdays")
	assert_eq(int(jp["relegation_places"]), 2, "the Pro League drops two directly")
	assert_eq(int(jp["relegation_playoff_places"]), 0, "the Pro League ships a play-off")
	assert_eq(int(jp["ucl_places"]), 2, "the Pro League's UCL band changed")
	assert_eq(int(cpl["clubs"]), 16, "the Challenger Pro League is not sixteen clubs")
	assert_eq(int(cpl["matchdays"]), 30, "the Challenger Pro League changed matchdays")
	assert_eq(int(cpl["promotion_places"]), 1, "the Challenger promotes one directly")
	assert_eq(int(cpl["promotion_playoff_places"]), 4, "the play-off band is not four")
	assert_eq(int(cpl["relegation_places"]), 0, "the Challenger ships a direct drop")
	assert_eq(int(cpl["floor_places"]), 2, "the Challenger floor band is not two")
	assert_eq(str(cpl["playoff_format"]), "belgium_playoff", "the Challenger bracket changed")


func test_the_bands_read_each_belgian_tier() -> void:
	var jp := LeagueRules.template("JP")
	assert_eq(LeagueRules.zone(1, jp), "ucl", "the Pro League champion is not in Europe")
	assert_eq(LeagueRules.zone(2, jp), "ucl", "the second lost its UCL band")
	assert_eq(LeagueRules.zone(3, jp), "uel", "the third is not UEL")
	assert_eq(LeagueRules.zone(4, jp), "uecl", "the fourth is not UECL")
	assert_eq(LeagueRules.zone(17, jp), "relegation", "the 17th does not go down")
	assert_eq(LeagueRules.zone(18, jp), "relegation", "the 18th does not go down")
	var cpl := LeagueRules.template("CPL")
	assert_eq(LeagueRules.zone(1, cpl), "promotion", "the Challenger winner does not go up")
	assert_eq(LeagueRules.zone(2, cpl), "playoff", "the runner-up is not in the play-off")
	assert_eq(LeagueRules.zone(5, cpl), "playoff", "the fifth is not in the play-off")
	assert_eq(LeagueRules.zone(16, cpl), "relegation", "the Challenger floor is not relegation")


func test_the_challenger_bracket_is_two_leg_semis_and_final() -> void:
	var current = _fresh()
	var bracket := LeaguePlayoffs.build(current, "CPL")
	assert_false(bracket.is_empty(), "the Challenger play-off did not build")
	var rounds: Array = bracket["rounds"]
	assert_eq(rounds.size(), 2, "the Challenger play-off is not semi-finals and a final")
	var semis: Array = (rounds[0] as Dictionary)["ties"]
	assert_eq(semis.size(), 2, "the Challenger play-off is not two semi-finals")
	for tie in semis:
		assert_eq((tie["legs"] as Array).size(), 2, "a semi-final is not two legs")
	var final: Dictionary = ((rounds[1] as Dictionary)["ties"] as Array)[0]
	assert_eq((final["legs"] as Array).size(), 2, "the final is not two legs")
	assert_true(str(bracket.get("promoted_club_id", "")) != "", "the final winner is not promoted")
	current.close()


func test_a_u23_side_never_takes_a_promotion_place() -> void:
	var current = _fresh()
	var bracket := LeaguePlayoffs.build(current, "CPL")
	var promoted := str(bracket.get("promoted_club_id", ""))
	assert_eq(str(PLRepositoryDoors.shared().club(promoted).get("reserve_of", "")), "",
		"a U23 side won promotion")
	for round in (bracket["rounds"] as Array):
		for tie in (round["ties"] as Array):
			for side in ["home", "away"]:
				assert_eq(str(PLRepositoryDoors.shared().club(str(tie[side])).get("reserve_of", "")), "",
					"a U23 side held a play-off place")
	current.close()


func test_the_conditional_swap_keeps_both_leagues_whole() -> void:
	var current = _fresh()
	var summary = current.summary()
	var pyramid: Dictionary = summary.get("pyramid", {})
	var links: Array = pyramid.get("links", [])
	assert_eq(links.size(), 1, "the Belgian pair is not one link")
	var link: Dictionary = links[0]
	assert_eq((link["to_top"] as Array).size(), 2, "the Belgian promotion branch is not two")
	assert_eq((link["to_bottom"] as Array).size(), 2, "the Belgian relegation branch is not two")
	current.close()


func test_the_b_teams_module_detects_a_cohabitation_clash() -> void:
	var current = _fresh()
	var filial := ""
	for club_id in TeamData.team_ids("CPL"):
		if ReserveBTeams.is_filial(str(club_id)):
			filial = str(club_id)
			break
	assert_true(filial != "", "the seed ships no Belgian U23 side")
	var senior := ReserveBTeams.senior_of(filial)
	assert_true(senior != "", "the U23 has no senior")
	assert_false(BelgiumPlayoff._eligible(filial), "BelgiumPlayoff listed a filial")
	assert_true(BelgiumPlayoff._eligible(senior), "BelgiumPlayoff dropped a senior")
	assert_eq(ReserveBTeams.resolve(current, BelgiumBTeams.SECOND,
		BelgiumBTeams.META, BelgiumBTeams.DROP_REASON).size(), 0,
		"a clean Belgian pair raised a clash")
	LeaguePyramid.move_club(senior, "CPL")
	PLDatabase.invalidate_caches()
	var found := ReserveBTeams.resolve(current, BelgiumBTeams.SECOND,
		BelgiumBTeams.META, BelgiumBTeams.DROP_REASON)
	assert_true(found.size() > 0, "a senior in the U23's tier did not clash")
	assert_true(ReserveBTeams.dropped(current.save, filial, BelgiumBTeams.META),
		"the U23 was not recorded")
	assert_eq(ReserveBTeams.reason(current.save, filial, BelgiumBTeams.META,
		BelgiumBTeams.DROP_REASON), "SENIOR ARRIVES", "the drop reason is not named")
	assert_eq(ReserveBTeams.reason_any(current.save, filial), "SENIOR ARRIVES",
		"the shared reason scan missed the Belgian U23")
	var stored := PLDatabase.row("SELECT stub FROM club WHERE id = ?;", [filial])
	assert_eq(int(stored.get("stub", -1)), 1, "the U23 stub flag did not persist")
	assert_false(TeamData.team_ids("CPL").has(filial), "the U23 is still playable in CPL")
	LeaguePyramid.move_club(senior, "JP")
	PLDatabase.invalidate_caches()
	assert_eq(TeamData.team_ids("CPL").size(), 15, "the Challenger did not run one smaller")
	var section := LeagueSeasonSummary._section(current, "CPL")
	var stamped := false
	for row in (section.get("relegated", []) as Array):
		if str((row as Dictionary).get("club_id", "")) == filial:
			assert_eq(str((row as Dictionary).get("reason", "")), "SENIOR ARRIVES",
				"the dropped U23 carries no reason")
			stamped = true
	assert_true(stamped, "the dropped U23 is not stamped RELEGATED")
	current.close()


func test_the_reserve_helpers_refuse_null_and_foreign_inputs() -> void:
	assert_false(ReserveBTeams.dropped(null, "BEL-CLN1", BelgiumBTeams.META),
		"a null save read dropped")
	assert_false(ReserveBTeams.dropped(LeagueSave.current, "BEL-CLU1", BelgiumBTeams.META),
		"a senior read dropped")
	assert_eq(ReserveBTeams.reason(null, "BEL-CLN1", BelgiumBTeams.META,
		BelgiumBTeams.DROP_REASON), "", "a null save carried a reason")
	assert_eq(ReserveBTeams.reason_any(null, "BEL-CLN1"), "",
		"a null save carried a shared reason")
	assert_eq(ReserveBTeams.clashes([], BelgiumBTeams.SECOND,
		BelgiumBTeams.DROP_REASON).size(), 0, "no active CPL still clashed")
	assert_eq(ReserveBTeams.resolve(null, BelgiumBTeams.SECOND, BelgiumBTeams.META,
		BelgiumBTeams.DROP_REASON).size(), 0, "a null season resolved a clash")


func test_the_playoff_guards_refuse_what_is_not_a_finished_pair() -> void:
	var current = _fresh()
	assert_false(BelgiumPlayoff.runs(null, "CPL"), "a null season ran the play-off")
	assert_false(BelgiumPlayoff.runs(current, "JP"), "the play-off ran off the Pro League")
	assert_false(BelgiumPlayoff.format({"playoff_format": "portugal_playoff"}),
		"the format guard read another ladder")
	assert_true(BelgiumPlayoff.format({"playoff_format": "belgium_playoff"}),
		"the format guard dropped its own ladder")
	assert_true(BelgiumPlayoff.build(current, "CPL",
		{"playoff_format": "portugal_playoff"}).is_empty(),
		"the build ran on another format")
	current.close()


func test_the_geometry_scans_the_belgian_pair_clean() -> void:
	var current = _fresh()
	var actives: Array = current.save.actives
	var breaches := GeometryPyramidScopes.balance_breaches(actives)
	assert_eq(breaches.size(), 0, "the Belgian pair scanned with a geometry breach")
	current.close()
