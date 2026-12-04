extends GdToolsTest


const DIR := "user://sa_swap_probe"


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)


func test_brazil_swaps_four_up_and_four_down() -> void:
	var season := LeagueSeasonBoot.create("sa_swap", "generated", "fixture_days", 777,
		["BSA", "BSB"], false, [], false)
	assert_not_null(season, "Brazil did not boot")
	var top_before: Array = []
	for row in season.record.standings.table("BSA"):
		top_before.append(str(row["club_id"]))
	var bottom_before: Array = []
	for row in season.record.standings.table("BSB"):
		bottom_before.append(str(row["club_id"]))
	TestSeasonMint.mark_finished(season)
	var payload := SeasonSettle.apply(season)
	assert_true(payload.has("direct_swap"), "no direct swap was built")
	var links: Array = (payload["direct_swap"] as Dictionary).get("links", [])
	assert_eq(links.size(), 1, "Brazil built the wrong number of links")
	var link: Dictionary = links[0]
	assert_eq((link["to_top"] as Array).size(), 4, "four clubs should go up")
	assert_eq((link["to_bottom"] as Array).size(), 4, "four clubs should go down")
	for club in (link["to_top"] as Array):
		assert_eq(LeaguePyramid.competition_of(str(club)), "BSA", "%s did not go up" % club)
		assert_false(top_before.has(str(club)), "%s was already in Série A" % club)
	for club in (link["to_bottom"] as Array):
		assert_eq(LeaguePyramid.competition_of(str(club)), "BSB", "%s did not go down" % club)
		assert_false(bottom_before.has(str(club)), "%s was already in Série B" % club)
	season.close()


func test_a_single_brazilian_tier_swaps_nothing() -> void:
	var season := LeagueSeasonBoot.create("sa_single", "generated", "fixture_days", 778,
		["BSA"], false, [], false)
	assert_not_null(season, "Série A did not boot alone")
	TestSeasonMint.mark_finished(season)
	var payload := SeasonSettle.apply(season)
	assert_false(payload.has("direct_swap"), "a lone tier still swapped")
	season.close()
