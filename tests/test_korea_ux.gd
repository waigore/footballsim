extends GdToolsTest


func _rows(count: int) -> Array:
	var rows: Array = []
	for i in range(count):
		rows.append({"club_id": "K%d" % i, "position": i + 1, "club_name": "K%d" % i})
	return rows


func test_the_k_league_1_divider_names_final_a_and_final_b() -> void:
	var rules := LeagueRulesStore.normalize({"competition_id": "KL1"})
	var marks := LeagueTableView._split_dividers({"rules": rules}, LeagueTableSort.new(), _rows(12))
	assert_eq(marks.size(), 1, "K League 1 lost its split divider")
	assert_eq(int((marks[0] as Dictionary)["after"]), 6, "the divider is not after sixth")
	assert_eq(str((marks[0] as Dictionary)["label"]), "FINAL A / FINAL B SPLIT AFTER MD 33")
	assert_false(bool((marks[0] as Dictionary)["locked"]), "an unsplit table reads locked")
	var scottish := LeagueTableView._split_dividers({"rules": LeagueRulesStore.normalize(
		{"competition_id": "SPL"})}, LeagueTableSort.new(), _rows(12))
	assert_eq(str((scottish[0] as Dictionary)["label"]), "TOP 6 / BOTTOM 6 SPLIT AFTER MD 33",
		"the Korean label leaked into the Scottish divider")


func test_the_rules_sheet_calls_out_goals_scored_and_the_split() -> void:
	var kl1 := CompetitionProjectionDomestic.notes("KL1", {"clubs": 12, "split_after": 33,
		"split_size": 6, "relegation_places": 1, "relegation_playoff_places": 2})
	assert_eq(kl1[0], "K LEAGUE · GOALS SCORED BEFORE GOAL DIFFERENCE, THEN WINS")
	assert_true(kl1.has("FINAL A 1ST–6TH / FINAL B 7TH–12TH AFTER MD 33 · ALL POINTS CARRY"),
		"the split line is missing: %s" % str(kl1))
	assert_true(kl1.has("NO CLUB CROSSES THE SPLIT · FINAL B DECIDES 11TH AND 12TH"))
	assert_true(kl1.has("12TH GOES DOWN · 10TH AND 11TH PLAY K LEAGUE 2 OVER TWO LEGS"))
	assert_false(kl1.any(func(line): return str(line).begins_with("PLAY-OFFS")),
		"K League 1 listed the K League 2 ladder")
	assert_true(kl1.has("RELEGATION HANDS THE BOTTOM PLACES TO KL2"))


func test_the_k_league_2_rules_read_both_play_off_rounds() -> void:
	var kl2 := CompetitionProjectionDomestic.notes("KL2", LeagueRulesStore.normalize({"competition_id": "KL2"}))
	assert_true(kl2.has("PLAY-OFFS · 4TH V 5TH, 3RD V WINNER · ONE LEG AT THE HIGHER SEED"),
		"the ladder line is missing: %s" % str(kl2))
	assert_true(kl2.has("LEVEL AFTER 90' → HIGHER SEED · NO EXTRA TIME OR PENALTIES"))
	assert_true(kl2.has("PROMOTION-RELEGATION · K1 11TH V 2ND · K1 10TH V PLAY-OFF WINNER"))
	assert_true(kl2.has("2 LEGS · NO AWAY GOALS · EXTRA TIME THEN PENALTIES · FOREIGN CAP 4 "
		+ "BOTH SIDES"))
	assert_false(kl2.any(func(line): return str(line).begins_with("FINAL A")),
		"K League 2 drew a split line")
	var away := CompetitionProjectionKorea.cross_notes({"ties": [[11, 2]], "away_goals": true})
	assert_true(str(away[1]).contains("AWAY GOALS COUNT"), "the away-goals flag was ignored")
	assert_eq(CompetitionProjectionKorea.rule_notes("PL", {}), [])
	assert_eq(CompetitionProjectionKorea.ladder_notes({}), [])


func test_the_k_league_1_table_marks_its_asian_places() -> void:
	var rules := {"clubs": 12, "relegation_places": 1, "relegation_playoff_places": 2,
		"promotion_places": 0, "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
		"afc": {"ACLE": 2, "ACLE PS": 1, "ACL2": "KORC"}}
	var bands := LeagueTableChrome.bands_for(rules)
	assert_true(bands.has("acle") and bands.has("acle_ps"), "K League 1 lost its Asian bands")
	var zones: Array = []
	for position in [1, 2, 3, 4, 11, 12]:
		zones.append(LeagueTableChrome.zone_for({"position": position, "club_id": "K"}, rules))
	assert_eq(zones.slice(0, 4), ["acle", "acle", "acle_ps", ""],
		"the Asian places are misplaced: %s" % str(zones))
	assert_ne(str(zones[4]), "acle", "the barrage place drew an Asian band")


func test_the_picker_reads_korean_codes() -> void:
	var want := {"KL1": "KOR", "KL2": "KOR2", "KORC": "KORC"}
	for competition_id in want:
		assert_eq(LeagueCompetitionLabels.competition_code({"id": competition_id}),
			want[competition_id], "%s has no Korean code" % competition_id)
