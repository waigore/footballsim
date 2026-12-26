extends GdToolsTest


const J1 := {"clubs": 20, "relegation_places": 3, "promotion_places": 0,
	"ucl_places": 0, "uel_places": 0, "uecl_places": 0,
	"afc": {"ACLE": 3, "ACLE PO": 1, "ACL2": "EMPC"}}
const J2 := {"clubs": 20, "relegation_places": 3, "promotion_places": 2,
	"promotion_playoff_places": 4, "ucl_places": 0, "uel_places": 0, "uecl_places": 0}


func test_the_j1_table_draws_asian_bands_above_the_drop() -> void:
	var rules: Dictionary = J1
	var bands := LeagueTableChrome.bands_for(rules)
	assert_true(bands.has("acle") and bands.has("acle_ps"), "J1 lost its Asian bands")
	assert_eq(LeagueTableChrome.labels_for(["acle", "acle_ps"], true), ["ACLE", "ACLE PS"])
	assert_eq(LeagueTableChrome.labels_for(["acle_ps"], false), ["ACLE PRELIM"])
	var zones: Array = []
	for position in [1, 3, 4, 5]:
		zones.append(LeagueTableChrome.zone_for({"position": position}, rules))
	assert_eq(zones, ["acle", "acle", "acle_ps", ""], "the J1 Asian places are misplaced")
	assert_eq(LeagueTableChrome.zone_for({"position": 20}, rules), "relegation")
	assert_eq(LeagueChrome.zone_color("acle"), LeagueChrome.zone_color("ucl"))
	assert_ne(LeagueChrome.zone_color("acle_ps"), LeagueChrome.zone_color("acle"))
	var j2: Dictionary = J2
	assert_false(LeagueTableChrome.bands_for(j2).has("acle"), "J2 drew Asian bands")
	assert_eq(LeagueTableChrome.zone_for({"position": 1}, j2), "promotion")


func test_asian_bands_skip_ineligible_and_finals_leagues() -> void:
	assert_eq(LeagueTableChrome.asia_places({"afc": {"ACLE": 2, "ACLE PS": 1}}), [2, 1])
	assert_eq(LeagueTableChrome.asia_places({"afc": {"ACLE": 1,
		"ineligible_country": "New Zealand"}}), [0, 0])
	assert_eq(LeagueTableChrome.asia_places({"afc": "none"}), [0, 0])
	assert_eq(LeagueTableChrome.asia_places({}), [0, 0])


func test_the_picker_reads_japanese_codes() -> void:
	var want := {"J1L": "JPN", "J2L": "JPN2", "EMPC": "EMPC", "LEVC": "LEVC"}
	for competition_id in want:
		assert_eq(str(LeagueCompetitionLabels.NARROW_LABELS.get(competition_id, "")),
			want[competition_id], "%s has no narrow picker label" % competition_id)
