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
		StatsBoardRows.competition_short(str((row["leagues"] as Array)[0])),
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
		TestUiGridProbe.sync(density)
		var row: Array = []
		for i in range(viewports.size()):
			var vp: Vector2 = viewports[i]
			var items := _open(vp, view)
			var grid := TestUiGridProbe.layout(vp)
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
						TestUiGridProbe.cell_x(j % cols, cols, cell_w), 0.01,
						"a %s row left its column at %s" % [kind, vp])
					assert_lte(rect.end.x, vp.x - TestUiGridProbe.MARGIN + 0.01,
						"a %s row ran off the sheet at %s" % [kind, vp])
				for a in range(cells.size()):
					for b in range(a + 1, cells.size()):
						assert_false(((cells[a] as Dictionary)["rect"] as Rect2).intersects(
							(cells[b] as Dictionary)["rect"] as Rect2),
							"two %s rows overlap at %s" % [kind, vp])
			var leaders := _of_kind(items, "leader")
			var bands := StatsBoardRows.leader_bands(cell_w)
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
	TestUiGridProbe.sync(1.0)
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
			TestUiGridProbe.cell_width(TestUiGridProbe.usable_width(Vector2(300, 600)), 1),
			0.01, "the narrow day row left its cell")
	var wide_bands := StatsBoardRows.leader_bands(500.0)
	assert_almost_eq(float(wide_bands["name_w"]), 220.0, 0.01, "the leader name band drifted")
	assert_almost_eq(float(wide_bands["club_x"]), 252.0, 0.01, "the leader club band drifted")
	assert_almost_eq(float(wide_bands["club_w"]), 208.0, 0.01, "the leader club room drifted")
	assert_almost_eq(float(wide_bands["value_right"]), 490.0, 0.01, "the leader value edge drifted")
	var tight := StatsBoardRows.leader_bands(300.0)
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


func _hub_view(tab: String, extra: Dictionary = {}) -> Dictionary:
	var view := {
		"name": "SEASON ONE", "complete": false, "touch": false, "hub": "explorer",
		"hub_kind": tab,
		"filters": {"league": "", "month": "", "team": "", "stat": "goals"},
		"hub_families": [
			{"id": "coefficients", "label": "COEFFICIENTS", "selected": false},
			{"id": "finances", "label": "FINANCES", "selected": true}],
		"hub_metrics": [
			{"id": "club.cash", "label": "CASH", "selected": true},
			{"id": "club.wage_bill", "label": "WAGE BILL", "selected": false}],
		"hub_scopes": [
			{"id": "league", "label": "LEAGUE", "selected": true},
			{"id": "country", "label": "COUNTRY", "selected": false},
			{"id": "continent", "label": "CONTINENT", "selected": false},
			{"id": "world", "label": "WORLD", "selected": false}],
		"hub_scope": "league", "hub_scope_id": "PL",
		"hub_scope_label": "PREMIER LEAGUE", "hub_query": "", "hub_sort_desc": true,
		"hub_positions": [
			{"id": "", "label": "ALL", "selected": true},
			{"id": "GK", "label": "GK", "selected": false},
			{"id": "CB", "label": "CB", "selected": false},
			{"id": "FB", "label": "FB", "selected": false},
			{"id": "PIVOT", "label": "PIVOT", "selected": false},
			{"id": "WING", "label": "WING", "selected": false},
			{"id": "CAM", "label": "CAM", "selected": false},
			{"id": "ST", "label": "ST", "selected": false}],
		"hub_rows": [
			{"id": "ENG-ARS1", "club_id": "ENG-ARS1", "name": "Arsenal",
				"value_text": "£125.0M", "pct_text": "P94", "rank": 1, "focus": false},
			{"id": "ENG-MUN1", "club_id": "ENG-MUN1", "name": "Manchester United",
				"value_text": "£110.0M", "pct_text": "P90", "rank": 2, "focus": true}],
		"hub_available": true, "hub_empty_note": "", "hub_compare_note": "",
		"scroll_focus": true,
	}
	view.merge(extra, true)
	return view


func _ids(items: Array) -> Array:
	var out: Array = []
	for item in items:
		out.append(str((item as Dictionary).get("id", "")))
	return out


func _shown_dicts(pool: Array) -> int:
	var shown := 0
	for entry in pool:
		if ((entry as Dictionary)["root"] as Control).visible:
			shown += 1
	return shown


func _item(items: Array, id: String) -> Dictionary:
	for raw in items:
		if str((raw as Dictionary).get("id", "")) == id:
			return raw as Dictionary
	return {}


func test_the_hub_club_view_lays_out_tabs_filters_and_rows() -> void:
	for vp in VIEWPORTS:
		var touch: bool = vp == PHONE
		var items := _open(vp, _hub_view("clubs", {"touch": touch}))
		var ids := _ids(items)
		for need in ["statstab:clubs", "statstab:players", "statstab:records",
				"statsfamily:finances", "statsmetric:club.cash",
				"statsscope:league", "statscycle:-1", "statscycle:1", "statsquery",
				"statssort:value", "club:ENG-ARS1", "club:ENG-MUN1"]:
			assert_true(ids.has(need), "%s is missing at %s" % [need, vp])
		var head := _item(items, "statssort:value")
		assert_eq(str(head.get("kind", "")), "hubhead", "the header lost its kind")
		assert_eq(str(head.get("name_label", "")), "CLUB", "the header lost its club label")
		assert_eq(int((_item(items, "club:ENG-MUN1")["row"] as Dictionary)["rank"]), 2,
			"the focused row lost its rank")
		var row_h: float = 44.0 if touch else LeagueStatsSheet.ROW_H
		assert_almost_eq((_item(items, "club:ENG-ARS1")["rect"] as Rect2).size.y, row_h, 0.01,
			"a hub row left its pitch at %s" % vp)
		for id in ["statstab:clubs", "statsfamily:finances", "statsmetric:club.cash",
				"statsscope:league", "statscycle:-1", "statsquery", "statssort:value",
				"club:ENG-ARS1"]:
			var rect: Rect2 = _item(items, id)["rect"]
			assert_gte(rect.position.x, 24.0 - 0.01, "%s left the margin at %s" % [id, vp])
			assert_lte(rect.end.x, vp.x - 24.0 + 0.01, "%s ran off the sheet at %s" % [id, vp])
			if touch:
				assert_gte(rect.size.y, UiTokens.TAP_H, "%s is under a finger at %s" % [id, vp])
		assert_eq(_shown_dicts(sheet.strip._hubheads), 1, "the header lost its pooled control")
		assert_eq(_shown_dicts(sheet.strip._hubrows), 2, "the rows lost their pooled controls")
		var focused: Dictionary = sheet.strip._hubrows[1] as Dictionary
		var plain: Dictionary = sheet.strip._hubrows[0] as Dictionary
		assert_true((focused["mark"] as Panel).visible, "the focused row lost its gold dot")
		assert_false((plain["mark"] as Panel).visible, "an unfocused row gained a dot")
		assert_eq((focused["name"] as Label).get_theme_color("font_color"),
			UiTheme.color(&"gold"), "the focused row lost its gold name")


func test_the_hub_player_view_offers_position_chips_and_player_rows() -> void:
	var rows: Array = [{"id": "P1", "name": "Kylian Mbappe", "club_name": "Real Madrid",
		"club_id": "RMA", "value_text": "91", "pct_text": "P99", "rank": 1, "focus": true}]
	var items := _open(PHONE, _hub_view("players", {"touch": true, "hub_rows": rows,
		"hub_scope": "world", "hub_scope_label": "WORLD", "hub_sort_desc": false,
		"hub_query": "mba"}))
	var ids := _ids(items)
	for need in ["statstab:players", "statspos:all", "statspos:GK", "statspos:CB",
			"statspos:FB", "statspos:PIVOT", "statspos:WING", "statspos:CAM", "statspos:ST",
			"player:P1", "statssort:value", "statsquery"]:
		assert_true(ids.has(need), "%s is missing from the player hub" % need)
	assert_false(ids.has("statscycle:-1"), "a World cohort drew a cycle arrow")
	assert_eq(str(_item(items, "statssort:value").get("name_label", "")), "PLAYER",
		"the player header lost its label")
	assert_eq(str(_item(items, "statssort:value").get("value_label", "")), "VALUE ▲",
		"the descending sort lost its arrow")
	var field := sheet.strip._field.get_node("Value") as Label
	assert_eq(field.text, "mba", "the player search field lost its query")
	var row := sheet.strip._hubrows[0] as Dictionary
	assert_eq((row["name"] as Label).text, "Kylian Mbappe", "the player row lost its name")
	assert_eq((row["sub"] as Label).text, "Real Madrid", "the player row lost its club")
	assert_true((row["sub"] as Label).visible, "the player row hid its club line")
	assert_eq((row["value"] as Label).text, "91", "the player row lost its value")
	assert_eq((row["pct"] as Label).text, "P99", "the player row lost its percentile")
	assert_true((row["mark"] as Panel).visible, "the focused player row lost its dot")


func test_the_hub_empty_compare_and_unavailable_states_say_so() -> void:
	var missing: Array = []
	var gone := _open(DESKTOP, _hub_view("clubs", {"hub_available": false,
		"hub_rows": [], "hub_empty_note": "NOT AVAILABLE IN THIS SAVE."}))
	for item in gone:
		if str((item as Dictionary).get("kind", "")) == "note":
			missing.append(str((item as Dictionary).get("label", "")))
	assert_has(missing, "NOT AVAILABLE IN THIS SAVE.", "the unavailable state said something else")
	assert_true(_item(gone, "statssort:value").is_empty(),
		"an unavailable metric kept its sort header")
	var empty: Array = []
	var filtered := _open(DESKTOP, _hub_view("clubs", {"hub_rows": [],
		"hub_empty_note": "NO CLUBS MATCH THESE FILTERS."}))
	for item in filtered:
		if str((item as Dictionary).get("kind", "")) == "note":
			empty.append(str((item as Dictionary).get("label", "")))
	assert_has(empty, "NO CLUBS MATCH THESE FILTERS.", "the empty club filter lost its copy")
	var short_rows: Array = [{"id": "ENG-ARS1", "club_id": "ENG-ARS1", "name": "Arsenal",
		"value_text": "£125.0M", "pct_text": "—", "rank": 1, "focus": false}]
	var thin := _open(DESKTOP, _hub_view("clubs", {"hub_rows": short_rows,
		"hub_compare_note": "NOT ENOUGH CLUBS TO COMPARE."}))
	var notes: Array = []
	for item in thin:
		if str((item as Dictionary).get("kind", "")) == "note":
			notes.append(str((item as Dictionary).get("label", "")))
	assert_has(notes, "NOT ENOUGH CLUBS TO COMPARE.", "a one-club cohort lost its note")
	var last := _item(thin, "club:ENG-ARS1")["rect"] as Rect2
	var trailing := 0.0
	for item in thin:
		var rect: Rect2 = (item as Dictionary)["rect"]
		trailing = maxf(trailing, rect.end.y)
	assert_gte(trailing - last.end.y, 24.0 - 0.01, "the table lost its trailing air")


func test_the_legacy_stats_view_without_a_hub_key_stays_matchdays() -> void:
	var ids := _ids(_open(DESKTOP, _view()))
	for gone in ids:
		assert_false(str(gone).begins_with("statstab:"),
			"a synthetic legacy view gained a tab row")
	assert_true(ids.has("statsleague:"), "a legacy view lost its league chips")
	assert_true(ids.has("statssort:value") == false, "a legacy view gained a sort header")


func _with_label(items: Array, label: String) -> Dictionary:
	for raw in items:
		if str((raw as Dictionary).get("label", "")) == label:
			return raw as Dictionary
	return {}


func test_the_hub_pager_appears_only_for_multiple_pages() -> void:
	var single := _open(DESKTOP, _hub_view("clubs"))
	for raw in single:
		var item: Dictionary = raw
		assert_false(str(item.get("label", "")).begins_with("PAGE "),
			"a one-page cohort drew a pager")
		assert_false(_ids(single).has("statspage:1"), "a one-page cohort drew a NEXT button")
		assert_false(_ids(single).has("statspage:-1"), "a one-page cohort drew a PREV button")
	for vp in VIEWPORTS:
		var touch: bool = vp == PHONE
		var items := _open(vp, _hub_view("clubs", {"touch": touch, "hub_total": 10582,
			"hub_page": 0, "hub_total_pages": 212}))
		var ids := _ids(items)
		assert_true(ids.has("statspage:1"), "the first page lost its NEXT button at %s" % vp)
		assert_false(ids.has("statspage:-1"), "the first page kept an enabled PREV button")
		var prev := _with_label(items, "< PREV")
		var next := _with_label(items, "NEXT >")
		var readout := _with_label(items, "PAGE 1 / 212 · 1–50 OF 10,582")
		assert_false(prev.is_empty(), "the first page lost its PREV label")
		assert_false(next.is_empty(), "the first page lost its NEXT label")
		assert_false(readout.is_empty(), "the first page lost its full readout at %s" % vp)
		assert_true(bool(prev.get("disabled", false)), "a first-page PREV is not disabled")
		assert_false(bool(next.get("disabled", false)), "a first-page NEXT is disabled")
		var pager_rect: Rect2 = next["rect"]
		if touch:
			assert_gte(pager_rect.size.y, UiTokens.TAP_H, "the pager is under a finger")
		else:
			assert_gte(pager_rect.size.y, 28.0 - 0.01, "the desktop pager is too short")
			assert_lte(pager_rect.size.y, 30.0 + 0.01, "the desktop pager is too tall")
		for raw in [prev, next, readout]:
			var rect: Rect2 = (raw as Dictionary)["rect"]
			assert_gte(rect.position.x, 24.0 - 0.01, "the pager left the left margin")
			assert_lte(rect.end.x, vp.x - 24.0 + 0.01, "the pager ran past the right margin")
		var last_row: Rect2 = _item(items, "club:ENG-MUN1")["rect"]
		assert_gte(pager_rect.position.y, last_row.end.y - 0.01,
			"the pager sat above the last visible row at %s" % vp)
		var narrow := _open(Vector2(320.0, 760.0), _hub_view("clubs", {"touch": true,
			"hub_total": 10582, "hub_page": 0, "hub_total_pages": 212}))
		assert_true(_with_label(narrow, "PAGE 1 / 212 · 1–50 OF 10,582").is_empty(),
			"the full readout did not shorten on a narrow screen")
		assert_false(_with_label(narrow, "PAGE 1 / 212").is_empty(),
			"the narrow screen lost its short readout")
		var last_page := _open(DESKTOP, _hub_view("clubs", {"hub_total": 10582,
			"hub_page": 211, "hub_total_pages": 212}))
		assert_true(_ids(last_page).has("statspage:-1"), "the last page lost its PREV button")
		assert_false(_ids(last_page).has("statspage:1"), "the last page kept an enabled NEXT button")
		assert_false(_with_label(last_page,
			"PAGE 212 / 212 · 10551–10582 OF 10,582").is_empty(),
			"the last page reported the wrong range")


func test_the_hub_row_pool_stays_bounded_to_a_page() -> void:
	var rows: Array = []
	for i in range(50):
		rows.append({"id": "ENG-C%d" % i, "club_id": "ENG-C%d" % i, "name": "Club %d" % i,
			"value_text": str(100 - i), "pct_text": "P50", "rank": i + 1, "focus": false})
		_open(DESKTOP, _hub_view("clubs", {"hub_rows": rows, "hub_total": 5000,
			"hub_page": i % 3, "hub_total_pages": 100}))
	assert_lte((sheet.strip._hubrows as Array).size(), 50,
		"the hub row pool grew past one page")
	assert_eq(_shown_dicts(sheet.strip._hubrows), 50, "a full page lost rows")
