extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_poland_pyramid")
var CACHE_DIR := TestScratch.dir("cache_test_poland_pyramid")
const SEED := 1902
const POLISH := ["EKS", "PL1"]
const PRISTINE := "_pristine.sqlite"

var season = null
var slug := ""
var expected_bracket: Dictionary = {}


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = _finished("Polish Pair", SEED, POLISH)
	assert_not_null(season, "the Polish pair season was not created")
	slug = season.save.slug
	expected_bracket = LeaguePlayoffs.build(season, "PL1")
	TestSeasonMint.snapshot(season, SAVE_DIR, PRISTINE)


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


func _finished(name: String, seed: int, comps: Array):
	var built := LeagueSeasonReport.create(name, "generated", "fixture_days", seed, comps)
	if built == null:
		return null
	TestSeasonMint.mark_finished(built)
	return built


func _fresh():
	if season != null:
		season.close()
	season = TestSeasonMint.restore(SAVE_DIR, slug, PRISTINE)
	assert_not_null(season, "the Polish pair did not reopen")
	return season


func _position(current, club_id: String) -> int:
	for row in current.record.standings.table("PL1"):
		if str((row as Dictionary)["club_id"]) == club_id:
			return int((row as Dictionary)["position"])
	return 0


func test_the_tier_graph_chains_poland() -> void:
	assert_eq(LeagueTiers.chain("Poland"), ["EKS", "PL1"], "the Polish chain is wrong")
	assert_eq(LeagueTiers.above("PL1"), "EKS", "the tier above I liga is wrong")
	assert_eq(LeagueTiers.pairs(POLISH), [["EKS", "PL1"]], "the Polish pair is not one link")


func test_the_pair_builds_two_full_calendars() -> void:
	var current = _fresh()
	assert_eq(current.record.fixtures.all(-1, "EKS").size(), 306,
		"Ekstraklasa is not a double round robin")
	assert_eq(current.record.fixtures.all(-1, "PL1").size(), 306,
		"I liga is not a double round robin")
	assert_eq(current.record.standings.table("EKS").size(), 18, "the EKS table is the wrong size")
	assert_eq(current.record.standings.table("PL1").size(), 18, "the PL1 table is the wrong size")
	current.close()


func test_the_semi_finals_seat_third_and_fourth_at_home_over_one_leg() -> void:
	var current = _fresh()
	var bracket := LeaguePlayoffs.build(current, "PL1")
	assert_false(bracket.is_empty(), "a finished I liga has no play-off")
	assert_eq(str(bracket["format"]), PolishPlayoff.FORMAT, "the bracket changed shape")
	var rounds: Array = bracket["rounds"]
	assert_eq(rounds.size(), 2, "the play-off is not semi-finals and a final")
	var table: Array = current.record.standings.table("PL1")
	var semis: Array = (rounds[0] as Dictionary)["ties"]
	assert_eq(semis.size(), 2, "the semi-finals are not two ties")
	assert_eq(str((semis[0] as Dictionary)["home"]), str((table[2] as Dictionary)["club_id"]),
		"3rd does not host the first semi-final")
	assert_eq(str((semis[0] as Dictionary)["away"]), str((table[5] as Dictionary)["club_id"]),
		"6th does not visit 3rd")
	assert_eq(str((semis[1] as Dictionary)["home"]), str((table[3] as Dictionary)["club_id"]),
		"4th does not host the second semi-final")
	assert_eq(str((semis[1] as Dictionary)["away"]), str((table[4] as Dictionary)["club_id"]),
		"5th does not visit 4th")
	for raw in semis:
		assert_eq(((raw as Dictionary)["legs"] as Array).size(), 1, "a semi-final is not one leg")
		assert_true(str((raw as Dictionary)["decided_by"]) in ["ninety", "extra time", "penalties"],
			"a semi-final settled on an unknown law")
	current.close()


func test_the_higher_seed_hosts_the_single_leg_final() -> void:
	var current = _fresh()
	var bracket := LeaguePlayoffs.build(current, "PL1")
	var final: Dictionary = (((bracket["rounds"] as Array)[1] as Dictionary)["ties"] as Array)[0]
	assert_eq((final["legs"] as Array).size(), 1, "the final is not one leg")
	assert_true(_position(current, str(final["home"])) < _position(current, str(final["away"])),
		"the lower regular-season seed hosted the final")
	assert_eq(str(final.get("venue", "")), "", "the final moved to a neutral ground")
	current.close()


func test_one_seed_settles_one_polish_playoff() -> void:
	var current = _fresh()
	var bracket := LeaguePlayoffs.build(current, "PL1")
	current.close()
	assert_eq(bracket["rounds"], expected_bracket["rounds"], "the play-off differs for one seed")
	assert_eq(str(bracket["winner_club_id"]), str(expected_bracket["winner_club_id"]),
		"the play-off winner moved between runs of one seed")


func test_the_polish_swap_promotes_three_and_relegates_three() -> void:
	var current = _fresh()
	var bracket := LeaguePlayoffs.build(current, "PL1")
	var winner := str(bracket["winner_club_id"])
	var table: Array = current.record.standings.table("PL1")
	var auto := [str((table[0] as Dictionary)["club_id"]), str((table[1] as Dictionary)["club_id"])]
	assert_false(auto.has(winner), "the play-off winner already took an automatic place")
	var movers := LeaguePyramid.movers(current, {"PL1": bracket})
	var links: Array = movers.get("links", [])
	assert_eq(links.size(), 1, "the Polish pair is not one link")
	var link: Dictionary = links[0]
	assert_eq((link["to_top"] as Array).size(), 3, "I liga did not promote three")
	assert_eq((link["to_bottom"] as Array).size(), 3, "Ekstraklasa did not relegate three")
	assert_true((link["to_top"] as Array).has(winner), "the play-off winner did not go up")
	for club_id in auto:
		assert_true((link["to_top"] as Array).has(club_id), "an automatic promoter did not go up")
	assert_eq(GeometryPyramidScopes.balance_breaches(current.save.actives).size(), 0,
		"the Polish pair scanned with a geometry breach")
	assert_eq(int(current.save.rules_for("PL1").get("floor_places", 0)), 3,
		"I liga lost its closed floor")
	current.close()


func test_the_playoff_guards_refuse_what_is_not_a_finished_polish_pair() -> void:
	var current = _fresh()
	assert_false(PolishPlayoff.runs(null, "PL1"), "a null season ran the play-off")
	assert_false(PolishPlayoff.runs(current, "EKS"), "the play-off ran off Ekstraklasa")
	assert_false(PolishPlayoff.format({"playoff_format": "turkey_playoff"}),
		"the format guard read another play-off")
	assert_true(PolishPlayoff.build(current, "PL1", {"playoff_format": "turkey_playoff"}).is_empty(),
		"the build ran on another format")
	assert_true(PolishPlayoff.build(current, "PL1",
		{"playoff_format": PolishPlayoff.FORMAT, "promotion_playoff_places": 5}).is_empty(),
		"the build ran on a five-club field")
	current.close()
	season = null
	var solo = _finished("Poland EKS Only", SEED, ["EKS"])
	assert_not_null(solo, "the EKS-only season was not created")
	assert_true(LeaguePlayoffs.build(solo, "PL1").is_empty(), "the play-off built on an EKS-only save")
	assert_eq(LeaguePlayoffs.build_all(solo).size(), 0, "an EKS-only save produced a bracket")
	solo.close()


func test_the_polish_geometry_oracle_reads_the_playoff_rules() -> void:
	var current = _fresh()
	assert_eq(GeometryPyramidScopes.ladder_breaches(current.save.actives).size(), 0,
		"the clean Polish pair tripped C-GEOM-15")
	PLDatabase.execute(
		"UPDATE league_rules SET floor_places = floor_places - 1 WHERE competition_id = 'PL1';")
	PLDatabase.invalidate_caches()
	var found := GeometryPyramidScopes.ladder_breaches(current.save.actives)
	assert_eq(found.size(), 1, "a drifted I liga floor was not caught")
	assert_eq(str((found[0] as Dictionary).get("id", "")), SeasonGeometryConstraints.ID_POLAND,
		"the drifted floor reported another predicate")
	current.close()


func test_polish_tables_read_the_pzpn_head_to_head_chain() -> void:
	var current = _fresh()
	var chain := CompetitionProjectionTiebreakers.pick("EKS", LeagueRules.read("EKS"))
	assert_eq(chain, CompetitionProjectionTiebreakers.CZECH, "Ekstraklasa lost the PZPN chain")
	assert_eq(str(chain[1]), "HEAD-TO-HEAD POINTS", "head-to-head no longer follows points")
	assert_true(TffHeadToHead.applies("EKS"), "Ekstraklasa does not sort by head-to-head")
	assert_true(TffHeadToHead.applies("PL1"), "I liga does not sort by head-to-head")
	var rows := [
		{"club_id": "A", "club_name": "Alpha", "points": 10, "gf": 20, "ga": 5},
		{"club_id": "B", "club_name": "Bravo", "points": 10, "gf": 10, "ga": 9},
	]
	var sorted := TffHeadToHead.sort_table("EKS", rows.duplicate(true), LeagueRules.read("EKS"))
	assert_eq(str((sorted[0] as Dictionary)["club_id"]), "A",
		"a mid-season tie did not fall back to goal difference")
	var notes := CompetitionProjectionDomestic.notes("PL1", LeagueRules.read("PL1"))
	assert_true(notes.has("PZPN HEAD-TO-HEAD · NO DECIDER MATCH"), "the PZPN caption is missing")
	assert_eq(CompetitionProjectionDomestic.entry_label(LeagueRules.read("PL1")), "SEMI-FINALS",
		"the play-off band does not enter at the semi-finals")
	current.close()
