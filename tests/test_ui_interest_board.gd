extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var sheet := LeagueInterestSheet.new()


func before_all() -> void:
	add_child(sheet.strip)


func after_all() -> void:
	if is_instance_valid(sheet.strip):
		sheet.strip.queue_free()


func _club(id: String, name: String = "Manchester United", abbr: String = "MUN") -> Dictionary:
	return {"id": id, "name": name, "abbr": abbr, "color": UiTheme.color(&"gold")}


func _view(extra: Dictionary = {}) -> Dictionary:
	var view := {"query": "man", "clubs": [_club("ENG-MUN1")], "results": [_club("ENG-MUN1")],
		"touch": false, "focus": ""}
	view.merge(extra, true)
	return view


func _open(vp: Vector2, view: Dictionary) -> Array:
	sheet.strip.size = vp
	var items: Array = sheet.layout(vp, view)
	sheet.settle(items, vp)
	return items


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


func test_every_kind_lands_on_its_layout_rect() -> void:
	for vp in VIEWPORTS:
		var items := _open(vp, _view())
		var results := _of_kind(items, "result")
		var clubs := _of_kind(items, "club")
		var removes := _of_kind(items, "remove")
		assert_eq(_shown(sheet.strip._results).size(), results.size(),
			"a result row lost its Control at %s" % vp)
		assert_eq(_shown(sheet.strip._clubs).size(), clubs.size(),
			"a shortlist row lost its Control at %s" % vp)
		assert_eq(_shown(sheet.strip._removes).size(), removes.size(),
			"a REMOVE door lost its Control at %s" % vp)
		for i in range(results.size()):
			var rect: Rect2 = (results[i] as Dictionary)["rect"]
			var panel := _shown(sheet.strip._results)[i] as Control
			assert_eq(panel.position, rect.position, "result %d left its rect at %s" % [i, vp])
			assert_eq(panel.size, rect.size, "result %d lost its size at %s" % [i, vp])
		for i in range(clubs.size()):
			var rect: Rect2 = (clubs[i] as Dictionary)["rect"]
			var panel := _shown(sheet.strip._clubs)[i] as Control
			assert_eq(panel.position, rect.position, "club %d left its rect at %s" % [i, vp])
			assert_eq(panel.size, rect.size, "club %d lost its size at %s" % [i, vp])
		for i in range(removes.size()):
			var rect: Rect2 = (removes[i] as Dictionary)["rect"]
			var panel := _shown(sheet.strip._removes)[i] as Control
			assert_eq(panel.position, rect.position, "REMOVE %d left its rect at %s" % [i, vp])
			assert_eq(panel.size, rect.size, "REMOVE %d lost its size at %s" % [i, vp])
		var field: Rect2 = (_of_kind(items, "field")[0] as Dictionary)["rect"]
		assert_eq(sheet.strip._field.position, field.position, "the field left its rect at %s" % vp)
		assert_eq(sheet.strip._field.size, field.size, "the field lost its size at %s" % vp)


func test_the_search_reads_the_typed_query_or_the_placeholder() -> void:
	_open(DESKTOP, _view({"query": "ars"}))
	var search := sheet.strip._search
	assert_eq(search.text, "ars", "the field lost the typed query")
	assert_eq(search.get_theme_color("font_color"), UiTheme.color(&"text"),
		"a typed field left its text dim")
	_open(DESKTOP, _view({"query": ""}))
	assert_eq(search.text, "SEARCH CLUBS", "the field lost its placeholder")
	assert_eq(search.get_theme_color("font_color"), UiTheme.color(&"dim"),
		"the placeholder left its dim ink")


func test_the_caret_only_shows_while_the_search_holds_focus() -> void:
	_open(DESKTOP, _view())
	assert_false(sheet.strip._caret.visible, "a resting search drew a caret")
	_open(DESKTOP, _view({"focus": LeagueFieldFocus.INTEREST}))
	assert_true(sheet.strip._caret.visible, "a focused search drew no caret")
	assert_gte(sheet.strip._caret.size.y, 1.0, "the caret collapsed to nothing")
	_open(DESKTOP, _view())
	assert_false(sheet.strip._caret.visible, "the caret outlived the focus")


func test_a_result_row_reads_its_club_and_the_add_door() -> void:
	var items := _open(DESKTOP, _view())
	var club: Dictionary = (_of_kind(items, "result")[0] as Dictionary)["club"]
	var panel := _shown(sheet.strip._results)[0] as Panel
	assert_eq((panel.get_node("Name") as Label).text, str(club["name"]),
		"the result lost its club name")
	assert_eq((panel.get_node("Door") as Label).text, "ADD  +", "the result lost its ADD door")


func test_a_shortlist_row_reads_the_club_and_its_abbreviation() -> void:
	var items := _open(DESKTOP, _view())
	var club: Dictionary = (_of_kind(items, "club")[0] as Dictionary)["club"]
	var panel := _shown(sheet.strip._clubs)[0] as Panel
	assert_eq((panel.get_node("Name") as Label).text, str(club["name"]),
		"the shortlist lost its club name")
	assert_eq((panel.get_node("Abbr") as Label).text, str(club["abbr"]),
		"the shortlist lost its club abbreviation")
	assert_eq((panel.get_node("Name") as Label).get_theme_color("font_color"),
		UiTheme.color(&"gold"), "the shortlist left its gold name")
	var remove := _shown(sheet.strip._removes)[0] as Panel
	assert_eq((remove.get_node("Text") as Label).text, "REMOVE", "REMOVE lost its label")
	assert_true((_of_kind(items, "club")[0] as Dictionary)["rect"].encloses(
		_of_kind(items, "remove")[0]["rect"]), "REMOVE left its shortlist row")


func test_a_second_layout_reuses_the_pool() -> void:
	_open(DESKTOP, _view())
	var nodes: int = sheet.strip.get_child_count()
	var results: int = sheet.strip._results.size()
	_open(DESKTOP, _view())
	assert_eq(sheet.strip.get_child_count(), nodes, "a second layout minted new Controls")
	assert_eq(sheet.strip._results.size(), results, "a second layout grew the result pool")
	_open(DESKTOP, _view({"results": [], "clubs": []}))
	assert_eq(sheet.strip._results.size(), results, "an empty sheet grew the result pool")
	assert_eq(_shown(sheet.strip._results).size(), 0, "an empty sheet kept a result row")
	assert_eq(_shown(sheet.strip._clubs).size(), 0, "an empty shortlist kept a club row")
	assert_eq(_shown(sheet.strip._removes).size(), 0, "an empty shortlist kept a REMOVE door")


func test_an_empty_shortlist_and_a_full_search_note_read() -> void:
	var items := _open(DESKTOP, _view({"results": [], "clubs": []}))
	var notes := _of_kind(items, "note")
	assert_eq(notes.size(), 1, "an empty shortlist lost its note")
	assert_eq(_shown(sheet.strip._notes)[0].text, str((notes[0] as Dictionary)["label"]),
		"the note lost its wording")
	var caption: Dictionary = _of_kind(items, "caption")[0]
	assert_eq(_shown(sheet.strip._captions)[0].text, str(caption["label"]),
		"the YOUR CLUBS caption lost its wording")


func test_the_board_stays_inside_both_viewports() -> void:
	for vp in VIEWPORTS:
		_open(vp, _view())
		var controls: Array = []
		controls.append_array(_shown(sheet.strip._results))
		controls.append_array(_shown(sheet.strip._clubs))
		controls.append_array(_shown(sheet.strip._removes))
		for node in controls:
			var rect: Rect2 = (node as Control).get_rect()
			assert_true(rect.position.x >= 0.0 and rect.end.x <= vp.x + 0.5,
				"a Control crossed the viewport edge at %s: %s" % [vp, rect])

func test_the_interest_card_renders_its_parts() -> void:
	var card := InterestCard.new()
	add_child(card)
	var menu := InterestMenu.new()
	menu.show("ENG-MUN1", "Manchester United", "MUN", false, Vector2(400, 300))
	card.show_menu(menu, Vector2(1280, 800))
	assert_true(card.visible, "the card stayed hidden while the menu was open")
	assert_eq(card._name.text, "MANCHESTER UNITED", "the card lost the club name")
	assert_true(card._door_label.text.contains("FOLLOW MUN"), "the door lost its follow label")
	assert_true(card._scrim.visible, "the card drew no scrim")
	menu.close()
	card.show_menu(menu, Vector2(1280, 800))
	assert_false(card.visible, "the card stayed up after the menu closed")
	card.queue_free()


func test_a_followed_club_reads_as_a_release() -> void:
	var card := InterestCard.new()
	add_child(card)
	var menu := InterestMenu.new()
	menu.show("ENG-MUN1", "Manchester United", "MUN", true, Vector2(400, 300))
	card.show_menu(menu, Vector2(1280, 800))
	assert_true(card._door_label.text.contains("STOP FOLLOWING"),
		"a followed club's door did not offer the release")
	card.queue_free()


func test_the_date_tooltip_places_and_hides() -> void:
	var tip := DateTooltip.new()
	add_child(tip)
	tip.show_zone({"rect": Rect2(10, 10, 60, 12), "date": "2026-08-15"}, Vector2(1600, 900))
	assert_true(tip.visible, "a weekday zone drew no tooltip")
	assert_false(tip._label.text.is_empty(), "the tooltip named no weekday")
	tip.show_zone({"rect": Rect2(10, 10, 60, 12), "date": ""}, Vector2(1600, 900))
	assert_false(tip.visible, "an empty date drew a tooltip")
	tip.queue_free()


func test_the_empty_shortlist_speaks_the_verb_its_pointer_owns() -> void:
	assert_eq(LeagueInterestSheet.empty_note(false),
		"No teams yet — search above, or hold a team name anywhere.",
		"a desktop note told a mouse user to long-press")
	assert_eq(LeagueInterestSheet.empty_note(true),
		"No teams yet — search above, or long-press a team name anywhere.",
		"a phone note dropped its long-press word")
	var desk: Array = _open(DESKTOP, _view({"clubs": [], "results": []}))
	var notes := _of_kind(desk, "note")
	assert_eq(notes.size(), 1, "the empty shortlist drew no note")
	assert_eq(str((notes[0] as Dictionary)["label"]), LeagueInterestSheet.empty_note(false),
		"the desktop note did not use the pointer copy")
	var phone: Array = _open(PHONE, _view({"clubs": [], "results": [], "touch": true}))
	assert_eq(str((_of_kind(phone, "note")[0] as Dictionary)["label"]),
		LeagueInterestSheet.empty_note(true), "the phone note did not use the long-press copy")


func test_the_board_renders_the_league_picker_and_its_popover() -> void:
	var england := load("res://assets/icons/flags/gb-eng.svg") as Texture2D
	var items := [
		{"id": "setup:picker", "kind": "floor", "label": "England · Premier League",
			"flag": england, "disabled": false,
			"open": true, "rect": Rect2(24.0, 40.0, 240.0, 34.0)},
		{"id": "setup:list", "kind": "floor_list",
			"entries": [
				{"label": "England", "heading": true, "flag": england},
				{"label": "Premier League", "id": "PL", "indent": 14.0}],
			"chosen": 1, "marked": 1, "visible_cap": 10, "touch": false,
			"rect": Rect2(24.0, 78.0, 240.0, 70.0)},
	]
	sheet.strip.size = DESKTOP
	sheet.strip.settle(items, false)
	var selects := _shown(sheet.strip._selects)
	assert_eq(selects.size(), 1, "the board drew no league select")
	var select = selects[0]
	assert_eq(select.value(), "England · Premier League", "the select lost its copy")
	assert_true((select.get_node("Row/Flag") as TextureRect).visible, "the select lost its flag")
	var list = sheet.strip.pick_list()
	assert_not_null(list, "the board drew no open league list")
	assert_eq(list.visible_rows(), 2, "the board list lost its rows")
	assert_true((list.get_node("ScrollBar") as ColorRect).visible == false,
		"a fitting board list drew a scroll bar")
	sheet.strip.settle([], false)
	assert_null(sheet.strip.pick_list(), "an empty board kept its league list")


func test_the_overlays_paint_nothing_by_hand() -> void:
	for path in ["res://scripts/ui/interest_layer.gd", "res://scripts/ui/interest_menu.gd",
			"res://scripts/ui/date_overlay.gd", "res://scripts/ui/date_hints.gd",
			"res://ui/components/interest_card.gd", "res://ui/components/date_tooltip.gd"]:
		var text := FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s did not load" % path)
		assert_eq(text.find("func _draw("), -1, "%s still owns a _draw" % path)
		assert_eq(text.find("draw_rect"), -1, "%s still draws rectangles" % path)
		assert_eq(text.find("draw_style_box"), -1, "%s still draws style boxes" % path)
