extends GdToolsTest


func test_the_default_start_is_more_tiers_with_europe_on_a_tie() -> void:
	assert_eq(SeasonStart.default_start(2, 0), "europe", "Europe should win when it has more")
	assert_eq(SeasonStart.default_start(0, 2), "south_america",
		"South America should win when it has more")
	assert_eq(SeasonStart.default_start(2, 2), "europe", "Europe should win a tie")
	assert_eq(SeasonStart.default_start(0, 0), "europe", "a tie of zero should be Europe")


func test_a_later_start_epoch_shifts_the_window_forward() -> void:
	var rules := LeagueRules.defaults("generated", "fixture_days", "BSA")
	var original := str(rules["season_start"])
	SeasonStart.apply_epoch(rules, "BSA", "europe")
	assert_true(str(rules["season_start"]) >= SeasonStart.EUROPE_EPOCH,
		"a South American league under a European start did not move forward")
	assert_true(str(rules["season_start"]) > original,
		"the South American start should not have been pulled forward")


func test_a_south_american_start_leaves_its_window_alone() -> void:
	var rules := LeagueRules.defaults("generated", "fixture_days", "BSA")
	var original := str(rules["season_start"])
	SeasonStart.apply_epoch(rules, "BSA", "south_america")
	assert_eq(str(rules["season_start"]), original,
		"a South American start should not move its own league")


func test_the_kickoff_note_names_the_opened_season() -> void:
	var note := SeasonStart.kickoff_note("europe", "BSA")
	assert_true(note.contains("SOUTH AMERICA"), "the note should name South America")
	assert_true(note.contains("2027"), "the note should name the season that opens")
	assert_eq(SeasonStart.kickoff_note("europe", "PL"), "",
		"a European league under a European start needs no note")
