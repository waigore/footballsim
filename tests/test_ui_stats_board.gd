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
		"leaders": [{"player_id": "P-1", "name": "Ada Striker", "club_name": "Arsenal",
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
		assert_eq(day_panel.size, day.size, "the matchday row lost its size at %s" % vp)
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


func test_a_leader_row_publishes_the_player_name_zone() -> void:
	var items := _open(DESKTOP, _view())
	var box: Rect2 = (_of_kind(items, "leader")[0] as Dictionary)["rect"]
	assert_eq(sheet.names.zones.size(), 1, "the leader published no name zone")
	var zone: Dictionary = sheet.names.zones[0]
	assert_eq(str(zone["kind"]), InterestNames.PLAYER, "the leader zone is not a player")
	assert_eq(str(zone["id"]), "P-1", "the leader zone lost its player")
	var rect: Rect2 = zone["rect"]
	assert_true(rect.position.x >= box.position.x and rect.end.x <= box.end.x,
		"the leader name zone escaped its row")
	assert_eq(str(sheet.names.entity_at(rect.get_center()).get("id", "")), "P-1",
		"the leader name zone did not read back")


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


func test_a_starred_leader_reads_gold() -> void:
	_open(DESKTOP, _view({"player_interests": ["P-1"]}))
	var leader: Dictionary = sheet.strip._leaders[0]
	assert_eq((leader["name"] as Label).get_theme_color("font_color"), UiTheme.color(&"gold"),
		"a starred leader did not turn gold")
	_open(DESKTOP, _view())
	assert_eq((leader["name"] as Label).get_theme_color("font_color"), UiTheme.color(&"text"),
		"an unstarred leader stayed gold")
