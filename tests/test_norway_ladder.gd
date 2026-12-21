extends GdToolsTest


const SAVE_DIR := "saves_norway_ladder"
const CACHE_DIR := "cache_norway_ladder"

var season = null
var save_path := ""


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = TestRolloverFixtures.create("_nor_ladder", "generated", "fixture_days", 1910,
		["ELS", "OBO"], false, [], false)
	assert_not_null(season, "the Norway ladder season was not created")


func after_all() -> void:
	if season != null:
		season.close()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func _finish_league() -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE status <> 'played';"):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var hg := 3 if home < away else 1
		var ag := 1 if home < away else 3
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [hg, ag, str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()


func test_the_obos_ladder_is_read_from_its_rules() -> void:
	var rules: Dictionary = season.save.rules_for("OBO")
	assert_eq(LeagueLadderPlayoff.format(rules), true, "the step ladder format is not recognised")
	assert_eq(LeaguePlayoffs.bracket_for(LeagueLadderPlayoff.NORWAY), "ladder",
		"the step ladder is not routed to the shared ladder")
	assert_false(LeagueLadderPlayoff.runs(season, "ELS", LeagueLadderPlayoff.NORWAY),
		"the ladder accepted Eliteserien")
	assert_eq(GeometryPyramidScopes.ladder_breaches(["ELS", "OBO"]), [],
		"the shipped Norwegian pyramid breached the step-ladder geometry")


func test_the_step_ladder_feeds_a_two_leg_final_hosted_second_by_eliteserien() -> void:
	_finish_league()
	var obo_table: Array = season.record.standings.table("OBO")
	var els_table: Array = season.record.standings.table("ELS")
	var bracket := LeagueLadderPlayoff.build(season, "OBO", season.save.rules_for("OBO"))
	var rounds: Array = bracket.get("rounds", [])
	var names: Array = []
	for row in rounds:
		names.append(str((row as Dictionary)["name"]))
	assert_eq(names, ["ROUND 1", "ROUND 2", "ROUND 3", "FINAL"], "the step-ladder shape moved")
	var first: Dictionary = ((rounds[0] as Dictionary)["ties"] as Array)[0]
	var first_legs: Array = first.get("legs", [])
	assert_eq(first_legs.size(), 1, "round 1 is not a single leg")
	assert_eq(str((first_legs[0] as Dictionary)["home"]),
		str((obo_table[4] as Dictionary)["club_id"]), "5th does not host 6th")
	var final: Dictionary = ((rounds[3] as Dictionary)["ties"] as Array)[0]
	var legs: Array = final.get("legs", [])
	assert_eq(legs.size(), 2, "the final is not two legs")
	var fourteenth := str((els_table[13] as Dictionary)["club_id"])
	assert_eq(str((legs[1] as Dictionary)["home"]), fourteenth,
		"Eliteserien's 14th does not host the second leg")
	assert_ne(str((legs[0] as Dictionary)["home"]), fourteenth,
		"the step-ladder winner does not host the first leg")
	var winner := str(bracket.get("winner_club_id", ""))
	if winner == fourteenth:
		assert_eq(str(bracket.get("promoted_club_id", "")), "",
			"a surviving 14th still promoted a club")
	else:
		assert_eq(str(bracket.get("relegated_club_id", "")), fourteenth,
			"a beaten 14th was not relegated")
