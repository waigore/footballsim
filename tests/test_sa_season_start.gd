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


func test_setup_constraints_guard_the_default_start_and_continental_toggle() -> void:
	var ok := LeagueSetupConstraints.scan("season_start", {
		"europe_tiers": 0, "south_tiers": 2, "start": "south_america"})
	assert_true(bool(ok.get("ok", false)), "a South-heavy default should pass")
	var bad := LeagueSetupConstraints.scan("season_start", {
		"europe_tiers": 0, "south_tiers": 2, "start": "europe"})
	var ids: Array = []
	for breach in (bad.get("breaches", []) as Array):
		ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(ids.has("C-SETUP-04"), "a wrong default start should breach")
	var override_ok := LeagueSetupConstraints.scan("season_start", {
		"europe_tiers": 0, "south_tiers": 2, "start": "europe", "override": true})
	assert_true(bool(override_ok.get("ok", false)), "an override should silence the default")
	var continental := LeagueSetupConstraints.scan("continental", {
		"floors": {"Brazil": "BSA"}, "competitions": ["BSA"],
		"toggles": {"south_america": true}})
	assert_true(bool(continental.get("ok", false)),
		"a live South America floor should allow the CONMEBOL toggle: %s"
		% JSON.stringify(continental.get("breaches", [])))
	var dead := LeagueSetupConstraints.scan("continental", {
		"floors": {"England": "PL"}, "competitions": ["PL"],
		"toggles": {"south_america": true}})
	var dead_ids: Array = []
	for breach in (dead.get("breaches", []) as Array):
		dead_ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(dead_ids.has("C-SETUP-05"),
		"a CONMEBOL toggle with no South America floor should breach")
