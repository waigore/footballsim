extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var sheet := LeagueStatsSheet.new()


func before_all() -> void:
	add_child(sheet.strip)


func after_all() -> void:
	if is_instance_valid(sheet.strip):
		sheet.strip.queue_free()


func _view(extra: Dictionary = {}) -> Dictionary:
	var view := {"name": "SEASON ONE", "complete": false, "played": 3, "touch": false,
		"competitions": [{"id": "PL", "short": "PL"}],
		"filters": {"league": "", "month": "", "stat": "goals", "team": ""},
		"reports": [{"date": "2026-08-15", "label": "SAT 15 AUG", "played": 10,
			"matchday": 1, "leagues": ["PL"]}],
		"leaders": [{"name": "Ada Striker", "club_name": "Arsenal",
			"competition_id": "PL", "stat_value": 7}]}
	view.merge(extra, true)
	return view


func _open(vp: Vector2, view: Dictionary) -> Array:
	sheet.strip.size = vp
	return sheet.layout(vp, view)


func _of_kind(items: Array, kind: String) -> Array:
	var out: Array = []
	for item in items:
		if str(item.get("kind", "")) == kind:
			out.append(item)
	return out


func _shown(pool: Array) -> Array:
	var out: Array = []
	for node in pool:
		if (node as Control).visible:
			out.append(node)
	return out


func _chip_fill(panel: Panel) -> Color:
	return (panel.get_theme_stylebox("panel") as StyleBoxFlat).bg_color


func test_every_kind_lands_on_its_layout_rect() -> void:
	for vp in VIEWPORTS:
		var items := _open(vp, _view())
		var chips: Array = []
		for item in items:
			var kind := str(item.get("kind", ""))
			if kind == "choice" or kind == "chip" or kind == "stepper":
				chips.append(item)
		var doors := _of_kind(items, "door")
		var shown_chips := _shown(sheet.strip._chips)
		var shown_doors := _shown(sheet.strip._doors)
		assert_eq(shown_chips.size(), chips.size(), "a chip lost its Control at %s" % vp)
		assert_eq(shown_doors.size(), doors.size(), "a door lost its Control at %s" % vp)
		for i in range(chips.size()):
			var rect: Rect2 = (chips[i] as Dictionary)["rect"]
			var chip := shown_chips[i] as Control
			assert_eq(chip.position, rect.position, "chip %d left its rect at %s" % [i, vp])
			assert_eq(chip.size, rect.size, "chip %d lost its size at %s" % [i, vp])
		var day: Rect2 = (_of_kind(items, "day")[0] as Dictionary)["rect"]
		var day_panel: Panel = sheet.strip._days[0]["panel"]
		assert_eq(day_panel.position, day.position, "the matchday row left its rect at %s" % vp)
		assert_almost_eq(day_panel.size.x, day.size.x, 0.01,
			"the matchday row lost its width at %s" % vp)
		assert_almost_eq(day_panel.size.y, day.size.y, 0.01,
			"the matchday row lost its height at %s" % vp)
		var field: Rect2 = (_of_kind(items, "field")[0] as Dictionary)["rect"]
		assert_eq(sheet.strip._field.position, field.position, "the team field left its rect at %s" % vp)
		assert_eq(sheet.strip._field.size, field.size, "the team field lost its size at %s" % vp)


func test_the_selected_league_chip_reads_on_gold_and_the_rest_on_panel() -> void:
	var items := _open(DESKTOP, _view({"filters": {"league": "PL", "month": "",
		"stat": "goals", "team": ""}}))
	var choices := _of_kind(items, "choice")
	var chips := _shown(sheet.strip._chips)
	var selected := chips[1] as Panel
	var unselected := chips[0] as Panel
	assert_eq(selected.get_node("Text").text, str((choices[1] as Dictionary)["label"]),
		"the league chip lost its label")
	assert_eq(_chip_fill(selected), UiTheme.color(&"gold").darkened(0.1),
		"the selected league chip lost its gold fill")
	assert_eq(_chip_fill(unselected), UiTheme.color(&"panel"),
		"an unselected chip left its panel fill")


func test_a_second_layout_reuses_the_pool() -> void:
	_open(DESKTOP, _view())
	var nodes: int = sheet.strip.get_child_count()
	var chips: int = sheet.strip._chips.size()
	_open(DESKTOP, _view())
	assert_eq(sheet.strip.get_child_count(), nodes, "a second layout minted new Controls")
	assert_eq(sheet.strip._chips.size(), chips, "a second layout grew the chip pool")
	_open(DESKTOP, _view({"reports": [], "leaders": []}))
	assert_eq(sheet.strip._chips.size(), chips, "an empty board grew the chip pool")
	assert_eq(_shown_rows(sheet.strip._days).size(), 0, "an empty board kept a matchday row")
	assert_eq(_shown_rows(sheet.strip._leaders).size(), 0, "an empty board kept a leader row")


func _shown_rows(pool: Array) -> Array:
	var out: Array = []
	for row in pool:
		if (row["panel" if row.has("panel") else "root"] as Control).visible:
			out.append(row)
	return out


func test_the_team_field_reads_the_typed_team_or_the_placeholder() -> void:
	_open(DESKTOP, _view({"filters": {"league": "", "month": "", "stat": "goals",
		"team": "ARS"}}))
	var typed := sheet.strip._field.get_node("Value") as Label
	assert_eq(typed.text, "ARS", "the field lost the typed team")
	assert_eq(typed.get_theme_color("font_color"), UiTheme.color(&"text"),
		"a typed field left its text dim")
	_open(DESKTOP, _view())
	assert_eq(typed.text, "FILTER TEAMS (TYPE A CLUB)", "the field lost its placeholder")
	assert_eq(typed.get_theme_color("font_color"), UiTheme.color(&"dim"),
		"the placeholder left its dim ink")


func test_a_matchday_row_names_its_day_its_leagues_and_its_results() -> void:
	var items := _open(DESKTOP, _view())
	var row: Dictionary = (_of_kind(items, "day")[0] as Dictionary)["row"]
	var day: Dictionary = sheet.strip._days[0]
	assert_eq((day["title"] as Label).text, "MATCHDAY 1", "the row lost its matchday")
	assert_eq((day["label"] as Label).text, "SAT 15 AUG", "the row lost its date label")
	assert_eq((day["count"] as Label).text, "10 RESULTS", "the row lost its result count")
	assert_true((day["marks"] as Label).visible, "the row hid its competitions")
	assert_eq((day["marks"] as Label).text,
		StatsBoard.competition_short(str((row["leagues"] as Array)[0])),
		"the row lost its competition mark")


func test_a_leader_row_names_rank_name_club_and_value() -> void:
	var items := _open(DESKTOP, _view())
	var leader: Dictionary = sheet.strip._leaders[0]
	assert_eq((leader["rank"] as Label).text, "1", "the leader lost its rank")
	assert_eq((leader["name"] as Label).text, "Ada Striker", "the leader lost its name")
	assert_true((leader["club"] as Label).text.contains("Arsenal"),
		"the leader lost its club: %s" % (leader["club"] as Label).text)
	assert_eq((leader["value"] as Label).text, "7", "the leader lost its stat value")


func test_a_note_arrives_when_no_matchday_matches_the_filters() -> void:
	var items := _open(DESKTOP, _view({"reports": [], "leaders": [], "played": 2}))
	var notes := _of_kind(items, "note")
	assert_eq(notes.size(), 1, "an empty board lost its note")
	assert_eq((_shown(sheet.strip._notes)[0] as Label).text,
		"No matchdays match these filters.", "the note lost its wording")


func test_the_board_stays_inside_both_viewports() -> void:
	for vp in VIEWPORTS:
		_open(vp, _view())
		var controls: Array = []
		controls.append_array(_shown(sheet.strip._chips))
		controls.append_array(_shown(sheet.strip._doors))
		for day in sheet.strip._days:
			if (day["panel"] as Control).visible:
				controls.append(day["panel"])
		for leader in sheet.strip._leaders:
			if (leader["root"] as Control).visible:
				controls.append(leader["root"])
		for node in controls:
			var rect: Rect2 = (node as Control).get_rect()
			assert_true(rect.position.x >= 0.0 and rect.end.x <= vp.x + 0.5,
				"a Control crossed the viewport edge at %s: %s" % [vp, rect])


func _grid_view() -> Dictionary:
	var reports: Array = []
	var leaders: Array = []
	for i in range(5):
		reports.append({"date": "2026-08-%02d" % (i + 1), "label": "DAY %d" % i,
			"played": 10, "matchday": i + 1, "leagues": ["PL"]})
		leaders.append({"player_id": "P-%d" % i, "club_id": "ENG-C%d" % i,
			"name": "Player %d" % i, "club_name": "Club %d" % i,
			"competition_id": "PL", "stat_value": 7 - i})
	return {"name": "SEASON ONE", "complete": false, "played": 5, "touch": false,
		"competitions": [{"id": "PL", "short": "PL"}],
		"filters": {"league": "", "month": "", "stat": "goals", "team": ""},
		"reports": reports, "leaders": leaders, "player_interests": []}


func test_the_matchday_and_leader_grids_follow_the_responsive_grid() -> void:
	var view := _grid_view()
	var viewports := [Vector2(1600, 900), Vector2(1649, 900), Vector2(1280, 720),
		Vector2(1024, 600), Vector2(913, 411), Vector2(411, 914)]
	var expected := [3, 3, 2, 2, 1, 1]
	var seen: Array = []
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		var row: Array = []
		for i in range(viewports.size()):
			var vp: Vector2 = viewports[i]
			var items := _open(vp, view)
			var grid := ResponsiveGrid.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			assert_eq(cols, expected[i], "stats chose the wrong columns at %s" % vp)
			for kind in ["day", "leader"]:
				var cells := _of_kind(items, kind)
				assert_eq(cells.size(), 5, "the %s grid lost a row at %s" % [kind, vp])
				for j in range(cells.size()):
					var rect: Rect2 = (cells[j] as Dictionary)["rect"]
					assert_almost_eq(rect.size.x, cell_w, 0.01,
						"a %s row width drifted at %s" % [kind, vp])
					assert_almost_eq(rect.position.x,
						ResponsiveGrid.cell_x(j % cols, cols, cell_w), 0.01,
						"a %s row left its column at %s" % [kind, vp])
					assert_lte(rect.end.x, vp.x - ResponsiveGrid.MARGIN + 0.01,
						"a %s row ran off the sheet at %s" % [kind, vp])
				for a in range(cells.size()):
					for b in range(a + 1, cells.size()):
						assert_false(((cells[a] as Dictionary)["rect"] as Rect2).intersects(
							(cells[b] as Dictionary)["rect"] as Rect2),
							"two %s rows overlap at %s" % [kind, vp])
			var leaders := _of_kind(items, "leader")
			var bands := StatsBoard.leader_bands(cell_w)
			for j in range(leaders.size()):
				var box: Rect2 = (leaders[j] as Dictionary)["rect"]
				var club_id := "club:ENG-C%d" % j
				var club_item := {}
				for raw in items:
					if str((raw as Dictionary).get("id", "")) == club_id:
						club_item = raw
						break
				assert_false(club_item.is_empty(), "a leader lost its club door at %s" % vp)
				var club_rect: Rect2 = club_item["rect"]
				assert_almost_eq(club_rect.position.x, box.position.x + float(bands["club_x"]),
					0.01, "a leader club door moved off its band at %s" % vp)
				assert_almost_eq(club_rect.size.x, float(bands["club_w"]), 0.01,
					"a leader club door width drifted at %s" % vp)
				assert_true(box.encloses(club_rect), "a leader club door left its cell at %s" % vp)
			row.append([cols, cell_w, (_of_kind(items, "day")[0] as Dictionary)["rect"].position.x])
		seen.append(row)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	assert_eq(seen[0], seen[1], "the stats grid columns moved with display density")


func test_matchday_marks_clear_the_result_count_and_hide_when_short() -> void:
	var items := _open(DESKTOP, _grid_view())
	var day: Dictionary = sheet.strip._days[0]
	var marks: Label = day["marks"]
	var count: Label = day["count"]
	assert_true(marks.visible, "a matchday with competitions hid its marks")
	assert_lte(marks.position.x + marks.size.x, count.position.x - 8.0 + 0.01,
		"the matchday marks ran into the result count")
	var narrow := _open(Vector2(300, 600), _grid_view())
	var narrow_day: Dictionary = sheet.strip._days[0]
	var narrow_marks: Label = narrow_day["marks"]
	if narrow_marks.visible:
		var narrow_count: Label = narrow_day["count"]
		assert_lte(narrow_marks.position.x + narrow_marks.size.x,
			narrow_count.position.x - 8.0 + 0.01,
			"the narrow matchday marks ran into the result count")
	else:
		assert_almost_eq((_of_kind(narrow, "day")[0] as Dictionary)["rect"].size.x,
			ResponsiveGrid.cell_width(ResponsiveGrid.usable_width(Vector2(300, 600)), 1),
			0.01, "the narrow day row left its cell")
	var wide_bands := StatsBoard.leader_bands(500.0)
	assert_almost_eq(float(wide_bands["name_w"]), 220.0, 0.01, "the leader name band drifted")
	assert_almost_eq(float(wide_bands["club_x"]), 252.0, 0.01, "the leader club band drifted")
	assert_almost_eq(float(wide_bands["club_w"]), 208.0, 0.01, "the leader club room drifted")
	assert_almost_eq(float(wide_bands["value_right"]), 490.0, 0.01, "the leader value edge drifted")
	var tight := StatsBoard.leader_bands(300.0)
	assert_almost_eq(float(tight["name_w"]), 140.0, 0.01, "the narrow leader name floor drifted")
	assert_almost_eq(float(tight["club_w"]), 88.0, 0.01, "the narrow leader club room drifted")


func test_a_complete_board_offers_the_podium_door() -> void:
	var items := _open(DESKTOP, _view({"complete": true}))
	var doors := _of_kind(items, "door")
	assert_eq(doors.size(), 2, "a complete season lost its podium door")
	var shown := _shown(sheet.strip._doors)
	var podium := shown[1] as Panel
	assert_eq(podium.get_node("Text").text, "PODIUM", "the podium door lost its label")
	assert_eq(_chip_fill(podium), UiTheme.color(&"panel_light"),
		"the secondary door left its panel fill")
	assert_eq((podium.get_node("Text") as Label).get_theme_color("font_color"),
		UiTheme.color(&"text"), "the secondary door left its text ink")
