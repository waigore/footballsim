extends GdToolsTest


func test_the_facr_five_non_eu_cap_applies_to_czech_competitions() -> void:
	for cid in ["CZ1", "CZ2", "CZC"]:
		assert_eq(OnPitchNonEu.cap_for(cid), 5,
			"%s lost the five non-EU on-pitch cap" % cid)
		assert_eq(OnPitchNonEu.association_for(cid), "CZE",
			"%s lost its FAČR association" % cid)
	assert_true(OnPitchNonEu.applies("CZ1"), "Chance Liga dropped the on-pitch guard")
	assert_false(OnPitchNonEu.applies("PL"), "the Premier League gained a Czech cap")
	var fit: Array = []
	for i in range(12):
		fit.append({"id": "EU%d" % i, "nationality": "CZE", "ovr": 70 - i, "role": "CM",
			"pos": "CM", "number": i + 2})
	for i in range(8):
		fit.append({"id": "XX%d" % i, "nationality": "BRA", "ovr": 90 - i, "role": "CM",
			"pos": "CM", "number": 20 + i})
	fit[0]["role"] = "GK"
	fit[0]["pos"] = "GK"
	var team := {"id": "CZE-TEST", "formation": "4-4-2", "starters": fit.slice(0, 11),
		"bench": fit.slice(11)}
	var xi := LineupPick.pick_in(team, "4-4-2", "CZ1", "")
	assert_gte(xi.size(), MatchFloor.MIN_PLAYERS, "the capped XI fell under the floor")
	assert_lte(OnPitchNonEu.count_non_eu(xi, "CZE"), 5,
		"the XI fielded too many non-EU players")
	var pitch: Array = []
	for i in range(5):
		pitch.append({"id": "P%d" % i, "nationality": "BRA"})
	for i in range(6):
		pitch.append({"id": "E%d" % i, "nationality": "CZE"})
	var blocked := OnPitchNonEu.filter_entries(
		[{"id": "XX9", "nationality": "BRA"}, {"id": "EU9", "nationality": "CZE"}],
		pitch, {"id": "E0", "nationality": "CZE"}, "CZ1")
	assert_eq(blocked.size(), 1, "a sixth non-EU was not filtered from the bench")
	assert_eq(str((blocked[0] as Dictionary).get("nationality", "")), "CZE",
		"the filter did not keep the EU option")
