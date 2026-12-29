extends GdToolsTest


const SEED := 1886
const CACHE_DIR := "user://saves_test_greece_registration_ui"


var opened: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	MarketWindows.reset()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	for season in opened:
		if season != null:
			(season as LeagueSeasonCore).close()
	opened.clear()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func test_greek_registration_summary_exposes_senior_and_matchday_caps() -> void:
	var season := MarketSandbox.open_cached("Greece Registration UI", SEED, ["GSL", "GSL2"],
		false, [], false, true)
	assert_not_null(season, "the Greece season was not created")
	opened.append(season)
	var club := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'GSL' AND stub = 0 ORDER BY id LIMIT 1;").get(
			"id", ""))
	assert_true(club != "", "the seed has no Super League club")
	var summary := WikiRegistration.summary(club)
	assert_eq(int(summary.get("non_eu_cap", -1)), 8, "the Super League non-EU cap is not eight")
	assert_eq(int(summary.get("senior_non_eu_cap", -1)), 5, "the senior non-EU cap is not five")
	assert_eq(int(summary.get("matchday_non_eu_cap", -1)), 5, "the matchday cap is not five")
	var out := {"blocks": []}
	WikiTeamRoster.append_registration(out, club)
	var non_eu := ""
	var matchday := ""
	for block in out["blocks"]:
		for item in (block as Dictionary).get("items", []):
			var pair: Array = item
			if str(pair[0]) == "NON-EU":
				non_eu = str(pair[1])
			if str(pair[0]) == "MATCHDAY":
				matchday = str(pair[1])
	assert_eq(non_eu, "7 / MAX 8 · SENIOR 5 / MAX 5",
		"the roster lost the senior non-EU cue: %s" % non_eu)
	assert_eq(matchday, "", "the roster still printed the static matchday cue")
