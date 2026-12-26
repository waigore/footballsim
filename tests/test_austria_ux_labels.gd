extends GdToolsTest


func test_austrian_competition_short_labels() -> void:
	var want := {"ABL": "BUNDESLIGA AUT", "AL2": "2. LIGA", "OFC": "ÖFB-CUP"}
	for competition_id in want:
		assert_eq(str(WikiCompetitions.SHORT.get(competition_id, "")), want[competition_id],
			"%s has no encyclopedia short label" % competition_id)


func test_austrian_picker_narrow_labels() -> void:
	var want := {"ABL": "AUT", "AL2": "AUT2", "OFC": "OFC"}
	for competition_id in want:
		assert_eq(str(LeagueCompetitionLabels.NARROW_LABELS.get(competition_id, "")),
			want[competition_id], "%s has no narrow picker label" % competition_id)


func test_the_bundesliga_table_draws_its_split_divider() -> void:
	var rows: Array = []
	for i in range(12):
		rows.append({"club_id": "A%d" % i, "position": i + 1, "club_name": "A%d" % i})
	var rules := LeagueRulesStore.normalize({"competition_id": "ABL"})
	var marks := LeagueTableView._split_dividers({"rules": rules}, LeagueTableSort.new(), rows)
	assert_eq(marks.size(), 1, "the Bundesliga table lost its divider")
	var mark: Dictionary = marks[0]
	assert_eq(int(mark.get("after", -1)), 6, "the divider is not after six")
	assert_true(bool(mark.get("locked", false))
		or str(mark.get("label", "")).ends_with("MD 22"),
		"the unlocked divider does not name matchday 22")


func test_the_scottish_divider_still_names_matchday_33() -> void:
	var rows: Array = []
	for i in range(12):
		rows.append({"club_id": "S%d" % i, "position": i + 1, "club_name": "S%d" % i})
	var rules := LeagueRulesStore.normalize({"competition_id": "SPL"})
	var marks := LeagueTableView._split_dividers({"rules": rules}, LeagueTableSort.new(), rows)
	assert_eq(marks.size(), 1, "the Premiership table lost its divider")
	var mark: Dictionary = marks[0]
	assert_true(bool(mark.get("locked", false))
		or str(mark.get("label", "")).ends_with("MD 33"),
		"the unlocked Scottish divider does not name matchday 33")
