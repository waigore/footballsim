extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_turkey_pyramid")
var CACHE_DIR := TestScratch.dir("cache_test_turkey_pyramid")
const SEED := 5252
const TURKISH := ["TSL", "TL1"]
const PRISTINE := "_pristine.sqlite"

var season: LeagueSeason = null
var slug := ""
var expected_bracket: Dictionary = {}


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = _finished("Turkish Pair", SEED, TURKISH)
	assert_not_null(season, "the Turkish pair season was not created")
	slug = season.save.slug
	expected_bracket = LeaguePlayoffs.build(season, "TL1")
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
	assert_not_null(season, "the Turkish pair did not reopen")
	return season


func test_the_tier_graph_chains_turkey() -> void:
	assert_eq(LeagueTiers.chain("Turkey"), ["TSL", "TL1"], "the Turkish chain is wrong")
	assert_eq(LeagueTiers.above("TL1"), "TSL", "the tier above 1. Lig is wrong")
	assert_eq(LeagueTiers.below("TSL"), "TL1", "the tier below the Super Lig is wrong")
	assert_eq(LeagueTiers.pairs(TURKISH), [["TSL", "TL1"]], "the Turkish pair is not one link")


func test_the_pair_builds_two_full_calendars() -> void:
	var current := _fresh()
	assert_eq(current.save.competition_ids(), TURKISH, "the save lost a tier")
	assert_eq(current.record.fixtures.all(-1, "TSL").size(), 306,
		"the Super Lig is not a double round robin")
	assert_eq(current.record.fixtures.all(-1, "TL1").size(), 380,
		"1. Lig is not a double round robin")
	assert_eq(current.record.standings.table("TSL").size(), 18, "the TSL table is the wrong size")
	assert_eq(current.record.standings.table("TL1").size(), 20, "the TL1 table is the wrong size")
	current.close()


func test_the_playoff_ladder_fields_are_fourth_to_seventh_in_the_quarters() -> void:
	var current := _fresh()
	var bracket := LeaguePlayoffs.build(current, "TL1")
	assert_false(bracket.is_empty(), "a finished 1. Lig has no play-off")
	assert_eq(str(bracket["format"]), "turkey_playoff", "the bracket changed shape")
	var rounds: Array = bracket["rounds"]
	assert_eq(rounds.size(), 3, "the ladder is not quarter-finals, semi-final and final")
	assert_eq(str((rounds[0] as Dictionary)["name"]), "QUARTER-FINALS", "the quarters moved")
	assert_eq(str((rounds[1] as Dictionary)["name"]), "SEMI-FINAL", "the semi moved")
	assert_eq(str((rounds[2] as Dictionary)["name"]), "FINAL", "the final moved")
	var table: Array = current.record.standings.table("TL1")
	var quarters: Array = (rounds[0] as Dictionary)["ties"]
	assert_eq(quarters.size(), 2, "the quarters are not two ties")
	var fourth := str((table[3] as Dictionary)["club_id"])
	var fifth := str((table[4] as Dictionary)["club_id"])
	var sixth := str((table[5] as Dictionary)["club_id"])
	var seventh := str((table[6] as Dictionary)["club_id"])
	assert_eq(str((quarters[0] as Dictionary)["home"]), fourth, "4th does not host 7th")
	assert_eq(str((quarters[0] as Dictionary)["away"]), seventh, "7th does not visit 4th")
	assert_eq(str((quarters[1] as Dictionary)["home"]), fifth, "5th does not host 6th")
	assert_eq(str((quarters[1] as Dictionary)["away"]), sixth, "6th does not visit 5th")
	for raw in quarters:
		assert_eq(((raw as Dictionary)["legs"] as Array).size(), 1,
			"a quarter-final is not one leg")
		assert_true(str((raw as Dictionary)["decided_by"]) in ["ninety", "extra time", "penalties"],
			"a quarter-final settled on an unknown law")
	current.close()


func test_the_semi_final_lets_the_lower_place_host_first() -> void:
	var current := _fresh()
	var bracket := LeaguePlayoffs.build(current, "TL1")
	var rounds: Array = bracket["rounds"]
	var semi: Dictionary = ((rounds[1] as Dictionary)["ties"] as Array)[0]
	assert_eq((semi["legs"] as Array).size(), 2, "the semi-final is not two legs")
	var legs: Array = semi["legs"]
	var first_home := str((legs[0] as Dictionary)["home"])
	var second_home := str((legs[1] as Dictionary)["home"])
	var first_pos := _position(current, first_home)
	var second_pos := _position(current, second_home)
	assert_true(first_pos > second_pos, "the lower regular-season place did not host first")
	assert_true(str(semi["decided_by"]) in ["aggregate", "extra time", "penalties"],
		"the semi-final settled on an unknown law")
	current.close()


func test_the_final_seats_the_third_place_at_the_olympic_stadium() -> void:
	var current := _fresh()
	var bracket := LeaguePlayoffs.build(current, "TL1")
	var rounds: Array = bracket["rounds"]
	var final: Dictionary = ((rounds[2] as Dictionary)["ties"] as Array)[0]
	var table: Array = current.record.standings.table("TL1")
	var third := str((table[2] as Dictionary)["club_id"])
	assert_true(str(final["home"]) == third or str(final["away"]) == third,
		"the third-placed club is not in the final")
	assert_eq((final["legs"] as Array).size(), 1, "the final is not one leg")
	assert_eq(str(final.get("venue", "")), TurkeyPlayoff.VENUE,
		"the final is not at the Ataturk Olympic Stadium")
	assert_true(str(final["decided_by"]) in ["ninety", "extra time", "penalties"],
		"the final settled on an unknown law")
	current.close()


func test_the_neutral_final_cancels_the_home_edge() -> void:
	var current := _fresh()
	var key := "playoffs|TL1|FINAL|test"
	var plain := LeagueTie.conditions(current, key)
	var neutral := LeagueTie.conditions(current, key, TurkeyPlayoff.VENUE)
	assert_true(float(neutral["home"]) < float(plain["home"]),
		"the neutral final kept the home edge")
	assert_true(float(neutral["away"]) > float(plain["away"]),
		"the neutral final did not lift the away side")
	current.close()


func test_the_final_venue_lands_on_the_tie_fixture() -> void:
	var current := _fresh()
	var bracket := LeaguePlayoffs.build(current, "TL1")
	TieReports.write(current, {"playoffs": {"TL1": bracket}})
	var fixture_id := TieReports.fixture_id("TL1", "FINAL", 1)
	var row := PLDatabase.row("SELECT venue, stage FROM league_fixture WHERE id = ?;",
		[fixture_id])
	assert_eq(str(row.get("venue", "")), TurkeyPlayoff.VENUE,
		"the final fixture lost its neutral venue")
	assert_eq(str(row.get("stage", "")), TieReports.STAGE, "the final fixture lost its stage")
	current.close()


func test_one_seed_settles_one_turkish_playoff() -> void:
	var current := _fresh()
	var bracket := LeaguePlayoffs.build(current, "TL1")
	current.close()
	assert_eq(bracket["rounds"], expected_bracket["rounds"],
		"the play-off differs for one seed")
	assert_eq(str(bracket["winner_club_id"]), str(expected_bracket["winner_club_id"]),
		"the play-off winner moved between runs of one seed")


func test_the_turkish_swap_promotes_three_and_relegates_three() -> void:
	var current := _fresh()
	var bracket := LeaguePlayoffs.build(current, "TL1")
	var winner := str(bracket["winner_club_id"])
	var auto := ["", ""]
	var table: Array = current.record.standings.table("TL1")
	for i in range(2):
		auto[i] = str((table[i] as Dictionary)["club_id"])
	assert_false(auto.has(winner), "the play-off winner already took an automatic place")
	var movers := LeaguePyramid.movers(current, {"TL1": bracket})
	var links: Array = movers.get("links", [])
	assert_eq(links.size(), 1, "the Turkish pair is not one link")
	var link: Dictionary = links[0]
	assert_eq((link["to_top"] as Array).size(), 3, "1. Lig did not promote three")
	assert_eq((link["to_bottom"] as Array).size(), 3, "the Super Lig did not relegate three")
	assert_true((link["to_top"] as Array).has(winner), "the ladder winner did not go up")
	for club_id in auto:
		assert_true((link["to_top"] as Array).has(club_id),
			"an automatic promoter did not go up")
	var breaches := GeometryPyramidScopes.balance_breaches(current.save.actives)
	assert_eq(breaches.size(), 0, "the Turkish pair scanned with a geometry breach")
	assert_eq(int(current.save.rules_for("TL1").get("floor_places", 0)), 4,
		"1. Lig lost its closed floor")
	assert_eq(int(current.save.rules_for("TL1").get("relegation_places", 0)), 0,
		"1. Lig should relegate nobody below its floor")
	current.close()


func test_the_ladder_guards_refuse_what_is_not_a_finished_turkish_pair() -> void:
	var current := _fresh()
	assert_false(TurkeyPlayoff.runs(null, "TL1"), "a null season ran the ladder")
	assert_false(TurkeyPlayoff.runs(current, "TSL"), "the ladder ran off the Super Lig")
	assert_false(TurkeyPlayoff.format({"playoff_format": "scottish_playoff"}),
		"the format guard read another ladder")
	assert_true(TurkeyPlayoff.format({"playoff_format": "turkey_playoff"}),
		"the format guard dropped its own ladder")
	assert_true(TurkeyPlayoff.build(current, "TL1",
		{"playoff_format": "scottish_playoff"}).is_empty(),
		"the build ran on another format")
	current.close()
	season = null
	var solo := _finished("Turkey TSL Only", SEED, ["TSL"])
	assert_not_null(solo, "the TSL-only season was not created")
	assert_true(LeaguePlayoffs.build(solo, "TL1").is_empty(),
		"the ladder built on a TSL-only save")
	assert_eq(LeaguePlayoffs.build_all(solo).size(), 0,
		"a TSL-only save produced a play-off bracket")
	solo.close()


func test_the_turkish_geometry_oracle_reads_the_ladder_rules() -> void:
	var current := _fresh()
	assert_eq(GeometryPyramidScopes.turkey_breaches(current.save.actives).size(), 0,
		"the clean Turkish pair tripped C-GEOM-13")
	var rules := current.save.rules_for("TL1").duplicate()
	rules["floor_places"] = int(rules.get("floor_places", 0)) - 1
	assert_true(LeagueRules.write("TL1", rules), "the drifted 1. Lig rules did not write")
	var found := GeometryPyramidScopes.turkey_breaches(current.save.actives)
	assert_eq(found.size(), 1, "a drifted 1. Lig floor was not caught")
	assert_eq(str((found[0] as Dictionary).get("id", "")), SeasonGeometryConstraints.ID_TURKEY,
		"the drifted floor reported another predicate")
	current.close()


func _position(current: LeagueSeason, club_id: String) -> int:
	for row in current.record.standings.table("TL1"):
		if str((row as Dictionary)["club_id"]) == club_id:
			return int((row as Dictionary)["position"])
	return 0
