extends GdToolsTest


func test_greek_registration_summary_exposes_senior_and_matchday_caps() -> void:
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
	assert_true(non_eu.contains("SENIOR"), "the roster hid the senior non-EU cue: %s" % non_eu)
	assert_eq(matchday, "MAX 5 NON-EU", "the roster hid the matchday cue: %s" % matchday)
