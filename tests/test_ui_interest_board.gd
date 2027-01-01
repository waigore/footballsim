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


func _label_baseline(label: Label) -> float:
	var px: int = label.get_theme_font_size("font_size")
	var font: Font = label.get_theme_font("font")
	return label.position.y + (font.get_ascent(px) if font != null else float(px))


func _band_box(label: Label, font: Font, size: int, rect: Rect2) -> Rect2:
	var asc: float = font.get_ascent(size)
	var desc: float = font.get_descent(size)
	var top: float = rect.position.y + (rect.size.y - asc - desc) * 0.5
	var width: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		size).x
	return Rect2(label.position.x, top, width, asc + desc)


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
			assert_almost_eq(panel.size.x, rect.size.x, 0.01,
				"result %d lost its width at %s" % [i, vp])
			assert_almost_eq(panel.size.y, rect.size.y, 0.01,
				"result %d lost its height at %s" % [i, vp])
		for i in range(clubs.size()):
			var rect: Rect2 = (clubs[i] as Dictionary)["rect"]
			var panel := _shown(sheet.strip._clubs)[i] as Control
			assert_eq(panel.position, rect.position, "club %d left its rect at %s" % [i, vp])
			assert_almost_eq(panel.size.x, rect.size.x, 0.01,
				"club %d lost its width at %s" % [i, vp])
			assert_almost_eq(panel.size.y, rect.size.y, 0.01,
				"club %d lost its height at %s" % [i, vp])
		for i in range(removes.size()):
			var rect: Rect2 = (removes[i] as Dictionary)["rect"]
			var panel := _shown(sheet.strip._removes)[i] as Control
			assert_eq(panel.position, rect.position, "REMOVE %d left its rect at %s" % [i, vp])
			assert_almost_eq(panel.size.x, rect.size.x, 0.01,
				"REMOVE %d lost its width at %s" % [i, vp])
			assert_almost_eq(panel.size.y, rect.size.y, 0.01,
				"REMOVE %d lost its height at %s" % [i, vp])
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


func test_the_board_places_captions_and_notes_on_their_band_baselines() -> void:
	var cap_role := InterestBoard.CAPTION_SIZE
	var note_role := InterestBoard.NOTE_SIZE
	var cap_font := UiTypography.font(cap_role)
	var note_font := UiTypography.font(note_role)
	var cap_px: int = UiTypography.size(cap_role)
	var note_px: int = UiTypography.size(note_role)
	assert_eq(InterestBoard.caption_h(),
		InterestBoard.band_h(InterestBoard.CAPTION_H, cap_font, cap_role),
		"caption_h drifted from band_h")
	assert_eq(InterestBoard.note_h(),
		InterestBoard.band_h(InterestBoard.NOTE_H, note_font, note_role),
		"note_h drifted from band_h")
	var items := _open(DESKTOP, _view({"clubs": [], "results": []}))
	var caption_item: Dictionary = _of_kind(items, "caption")[0]
	var note_item: Dictionary = _of_kind(items, "note")[0]
	var caption_rect: Rect2 = caption_item["rect"]
	var note_rect: Rect2 = note_item["rect"]
	assert_almost_eq(caption_rect.size.y, InterestBoard.caption_h(), 0.01,
		"the caption band lost its helper height")
	assert_almost_eq(note_rect.size.y, InterestBoard.note_h(), 0.01,
		"the note band lost its helper height")
	var caption := _shown(sheet.strip._captions)[0] as Label
	var note := _shown(sheet.strip._notes)[0] as Label
	assert_eq(caption.get_theme_font_size("font_size"), cap_px,
		"a caption did not take its reading size")
	assert_eq(note.get_theme_font_size("font_size"), note_px,
		"a note did not take its reading size")
	var cap_asc: float = cap_font.get_ascent(cap_px)
	var cap_desc: float = cap_font.get_descent(cap_px)
	var cap_base: float = caption_rect.position.y \
		+ (caption_rect.size.y - cap_asc - cap_desc) * 0.5 + cap_asc
	assert_almost_eq(_label_baseline(caption), cap_base, 0.01,
		"a caption left its band baseline")
	var note_asc: float = note_font.get_ascent(note_px)
	var note_desc: float = note_font.get_descent(note_px)
	var note_base: float = note_rect.position.y \
		+ (note_rect.size.y - note_asc - note_desc) * 0.5 + note_asc
	assert_almost_eq(_label_baseline(note), note_base, 0.01,
		"a note left its band baseline")
	var cap_box := _band_box(caption, cap_font, cap_px, caption_rect)
	var note_box := _band_box(note, note_font, note_px, note_rect)
	assert_gte(note_box.position.y - cap_box.end.y, 8.0 - 0.01,
		"the caption and note kept under 8 units clear")
	assert_gte(cap_box.position.y - caption_rect.position.y, 4.0 - 0.01,
		"a caption clipped its band top")
	assert_lte(cap_box.end.y, caption_rect.end.y - 4.0 + 0.01,
		"a caption clipped its band bottom")
	assert_gte(note_box.position.y - note_rect.position.y, 4.0 - 0.01,
		"a note clipped its band top")
	assert_lte(note_box.end.y, note_rect.end.y - 4.0 + 0.01,
		"a note clipped its band bottom")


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
	for pair in [[card._eyebrow, card._name], [card._name, card._state]]:
		var upper: Label = pair[0]
		var lower: Label = pair[1]
		var upper_font := upper.get_theme_font("font")
		var upper_px := upper.get_theme_font_size("font_size")
		var upper_bottom := upper.position.y + upper_font.get_height(upper_px)
		assert_lte(upper_bottom, lower.position.y + 0.01,
			"the %s line overlapped the %s line" % [upper.name, lower.name])
	var state_font := card._state.get_theme_font("font")
	var state_px := card._state.get_theme_font_size("font_size")
	var state_bottom := card._state.position.y + state_font.get_height(state_px)
	assert_lte(state_bottom, card._door_panel.position.y + 0.01,
		"the gold follow door covered the state line")
	var panel_bottom := card._panel.position.y + card._panel.size.y
	assert_lte(card._door_panel.position.y + card._door_panel.size.y, panel_bottom - 4.0,
		"the follow door left the card")
	menu.close()
	card.show_menu(menu, Vector2(1280, 800))
	assert_false(card.visible, "the card stayed up after the menu closed")
	card.queue_free()


func test_the_interest_card_always_shows_its_close_door_and_no_hint() -> void:
	var card := InterestCard.new()
	add_child(card)
	var menu := InterestMenu.new()
	menu.show("ENG-MUN1", "Manchester United", "MUN", false, Vector2(400, 300))
	card.show_menu(menu, Vector2(1280, 800))
	assert_true(card._close_panel.visible, "the close door hid until hovered")
	assert_null(card.find_child("Hint", true, false), "the card kept its close hint line")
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


func _club_row(id: String, name: String, abbr: String) -> Dictionary:
	return {"id": id, "name": name, "abbr": abbr, "club_id": id,
		"color": UiTheme.color(&"gold")}


func _player_row(id: String) -> Dictionary:
	return {"id": id, "name": "Bukayo Saka", "pos": "RW", "ovr": 88, "club_id": "ENG-ARS1",
		"club": "Arsenal", "next": "v MUN · 12/AUG", "status": "IN STAR",
		"color": UiTheme.color(&"gold")}


func _news_event() -> Dictionary:
	return {"id": 1, "badge": "INJURY", "date": "2026-12-27", "club_id": "ENG-MUN1",
		"club_name": "Manchester United", "headline": "SAKA INJURED",
		"detail": "ARSENAL · 3 WEEKS", "new": true, "door": "player:P1"}


func _assert_layers(board: InterestBoard) -> void:
	var back := board.get_node_or_null("Back") as Control
	var overlay := board.get_node_or_null("Overlay") as Control
	var popover := board.get_node_or_null("Popover") as Control
	assert_not_null(back, "the board lost its Back layer")
	assert_not_null(overlay, "the board lost its Overlay layer")
	assert_not_null(popover, "the board lost its Popover layer")
	assert_eq(back.get_index(), 0, "Back is not the bottom layer")
	assert_eq(overlay.get_index(), 1, "Overlay is not the middle layer")
	assert_eq(popover.get_index(), 2, "Popover is not the top layer")
	assert_true(overlay.get_index() > back.get_index(),
		"the overlay layer paints behind the row plates")
	assert_true(popover.get_index() > overlay.get_index(),
		"the popover layer paints behind the overlay layer")
	assert_eq(back.size, board.size, "Back does not fill the board")
	assert_eq(overlay.size, board.size, "Overlay does not fill the board")
	assert_eq(popover.size, board.size, "Popover does not fill the board")
	for layer in [back, overlay, popover]:
		assert_eq((layer as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE,
			"%s takes mouse input" % (layer as Control).name)
	for node in board._chips:
		assert_true((node as Control).get_parent() == overlay,
			"%s is not parented to Overlay" % (node as Control).name)
	for node in board._removes:
		assert_true((node as Control).get_parent() == overlay,
			"%s is not parented to Overlay" % (node as Control).name)
	for node in board._lists:
		assert_true((node as Control).get_parent() == popover,
			"%s is not parented to Popover" % (node as Control).name)
	for pool in [board._results, board._clubs, board._players, board._news_cards,
			board._ticks, board._selects, board._captions, board._notes]:
		for node in pool:
			assert_true((node as Control).get_parent() == back,
				"%s is not parented to Back" % (node as Control).name)
	assert_true(board._field.get_parent() == back, "the search field is not on Back")
	for raw in board._more_fields:
		var panel: Control = (raw as Dictionary)["panel"]
		assert_true(panel.get_parent() == back, "a second search field is not on Back")


func test_a_chip_minted_before_the_rows_still_paints_above_their_plates() -> void:
	var board := InterestBoard.new()
	add_child(board)
	board.size = Vector2(600.0, 400.0)
	board.settle([{"kind": "chip", "label": "FILTER", "rect": Rect2(24.0, 40.0, 88.0, 28.0)}],
		false)
	assert_eq(board._chips.size(), 1, "the chip-only settle minted no chip")
	assert_eq((board._chips[0] as Control).name, "Chip0",
		"the chip-first settle did not mint Chip0")
	var rows: Array = [
		{"id": "interest:add:ENG-ARS1", "kind": "result",
			"club": _club("ENG-ARS1", "Arsenal", "ARS"),
			"rect": Rect2(24.0, 76.0, 600.0, 40.0)},
		{"id": "club:ENG-MUN1", "kind": "club",
			"club": _club_row("ENG-MUN1", "Manchester United", "MUN"),
			"rect": Rect2(24.0, 126.0, 600.0, 48.0)},
		{"id": "interest:remove:ENG-MUN1", "kind": "remove",
			"rect": Rect2(536.0, 134.0, 88.0, 32.0)},
		{"id": "interest:follow:ENG-MUN1", "kind": "chip", "label": "FOLLOWING",
			"rect": Rect2(440.0, 134.0, 88.0, 28.0)},
		{"id": "interest:alerts:ENG-MUN1", "kind": "chip", "label": "ALERTS ▾",
			"rect": Rect2(340.0, 134.0, 94.0, 28.0)},
		{"id": "club:custom:1", "kind": "club",
			"club": _club_row("custom:1", "Waigore Athletic", "WAI"),
			"rect": Rect2(24.0, 182.0, 600.0, 48.0)},
		{"id": "interest:remove:custom:1", "kind": "remove",
			"rect": Rect2(536.0, 190.0, 88.0, 32.0)},
		{"id": "interest:alerts:custom:1", "kind": "chip", "label": "ALERTS ▾",
			"rect": Rect2(340.0, 190.0, 94.0, 28.0)},
	]
	board.settle(rows, false)
	_assert_layers(board)
	assert_true((board._chips[0] as Control).get_parent() == board._overlay,
		"the earlier-minted Chip0 did not sit on the overlay layer")
	assert_eq(board._chips.size(), 3, "the rows did not reuse the Chip0 pool")
	assert_eq(board._clubs.size(), 2, "the built-in and custom rows did not pool two plates")
	assert_eq(board._removes.size(), 2, "the two rows did not pool two REMOVE doors")
	assert_eq(board._results.size(), 1, "the result row lost its plate")
	var counts := [board._chips.size(), board._clubs.size(), board._removes.size(),
		board._results.size(), board._ticks.size(), board._selects.size(),
		board._lists.size(), board.get_child_count()]
	board.settle(rows, false)
	assert_eq([board._chips.size(), board._clubs.size(), board._removes.size(),
		board._results.size(), board._ticks.size(), board._selects.size(),
		board._lists.size(), board.get_child_count()], counts,
		"a second identical settle grew the pools")
	board.queue_free()


func _grid_view(alerts: String = "") -> Dictionary:
	var clubs: Array = []
	var results: Array = []
	for i in range(5):
		clubs.append(_club("ENG-C%d" % i, "Club %d" % i, "C%d" % i))
		results.append(_club("ENG-R%d" % i, "Result %d" % i, "R%d" % i))
	return {"query": "x", "clubs": clubs, "results": results, "touch": false,
		"focus": "", "auto": false, "alerts": alerts, "mask": 0,
		"categories": LeagueInterestAlerts.CATEGORIES}


func test_the_interest_grid_uses_responsive_columns_and_keeps_controls_in_cells() -> void:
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
			var items: Array = sheet.layout(vp, view)
			var grid := TestUiGridProbe.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			assert_eq(cols, expected[i], "interest chose the wrong columns at %s" % vp)
			for kind in ["result", "club"]:
				var cells := _of_kind(items, kind)
				assert_eq(cells.size(), 5, "the %s grid lost a row at %s" % [kind, vp])
				for j in range(cells.size()):
					var rect: Rect2 = (cells[j] as Dictionary)["rect"]
					assert_almost_eq(rect.size.x, cell_w, 0.01,
						"a %s cell width drifted at %s" % [kind, vp])
					assert_almost_eq(rect.position.x,
						TestUiGridProbe.cell_x(j % cols, cols, cell_w), 0.01,
						"a %s cell left its column at %s" % [kind, vp])
					assert_lte(rect.end.x, vp.x - TestUiGridProbe.MARGIN + 0.01,
						"a %s cell ran off the sheet at %s" % [kind, vp])
			var controls: Array = []
			controls.append_array(_of_kind(items, "remove"))
			controls.append_array(_of_kind(items, "chip"))
			for j in range(5):
				var cell: Rect2 = (_of_kind(items, "club")[j] as Dictionary)["rect"]
				for raw in controls:
					var item: Dictionary = raw
					var id := str(item.get("id", ""))
					if id != "interest:remove:ENG-C%d" % j \
							and id != "interest:alerts:ENG-C%d" % j \
							and id != "interest:watchall:ENG-C%d" % j:
						continue
					assert_true(cell.encloses(item["rect"] as Rect2),
						"a club control left its cell at %s" % vp)
			row.append([cols, cell_w, (_of_kind(items, "club")[0] as Dictionary)["rect"].position.x])
		seen.append(row)
	TestUiGridProbe.sync(1.0)
	assert_eq(seen[0], seen[1], "the interest grid columns moved with display density")


func test_an_open_alert_panel_flushes_full_width_below_its_grid_row() -> void:
	var vp := Vector2(1600, 900)
	var cards: Array = []
	for i in range(4):
		cards.append(_club("ENG-C%d" % i, "Club %d" % i, "C%d" % i))
	var view := {"query": "x", "clubs": cards, "results": [], "touch": false,
		"focus": "", "auto": false, "alerts": "ENG-C1", "mask": 0,
		"categories": LeagueInterestAlerts.CATEGORIES}
	var items: Array = sheet.layout(vp, view)
	var clubs := _of_kind(items, "club")
	assert_eq(clubs.size(), 4, "the grid lost a club row")
	var first_row_bottom := maxf((clubs[0]["rect"] as Rect2).end.y,
		maxf((clubs[1]["rect"] as Rect2).end.y, (clubs[2]["rect"] as Rect2).end.y))
	var ticks: Array = []
	var reset := Rect2()
	for raw in items:
		var item: Dictionary = raw
		var id := str(item.get("id", ""))
		if id.begins_with("interest:alert:ENG-C1:"):
			ticks.append(item["rect"] as Rect2)
		elif id == "interest:alertreset:ENG-C1":
			reset = item["rect"] as Rect2
	assert_eq(ticks.size(), LeagueInterestAlerts.CATEGORIES.size(),
		"the open alert panel dropped a category")
	var usable := TestUiGridProbe.usable_width(vp)
	for rect in ticks:
		assert_eq((rect as Rect2).position.x, TestUiGridProbe.MARGIN,
			"an alert tick left the sheet margin")
		assert_almost_eq((rect as Rect2).size.x, usable, 0.01,
			"an alert tick is not full width")
		assert_gte((rect as Rect2).position.y, first_row_bottom - 0.01,
			"an alert tick rose into its club row")
		assert_lte((rect as Rect2).end.y, (clubs[3]["rect"] as Rect2).position.y + 0.01,
			"the next club row rose into the alert panel")
	assert_gt(reset.size.x, 0.0, "the alert panel lost RESET DEFAULTS")
	assert_eq(reset.position.x, TestUiGridProbe.MARGIN,
		"RESET DEFAULTS left the sheet margin")
	assert_almost_eq(reset.size.x, usable, 0.01, "RESET DEFAULTS is not full width")
	assert_lte(reset.end.y, (clubs[3]["rect"] as Rect2).position.y + 0.01,
		"the next club row rose into RESET DEFAULTS")
	assert_true(ticks.size() > 0 and (ticks[0] as Rect2).position.y >= first_row_bottom - 0.01,
		"the alert panel did not flush under its own visual row")


func test_every_shared_surface_paints_overlays_above_plates_and_cards() -> void:
	var toi := InterestBoard.new()
	add_child(toi)
	toi.size = Vector2(600.0, 400.0)
	toi.settle([
		{"kind": "result", "club": _club("ENG-ARS1", "Arsenal", "ARS"),
			"rect": Rect2(24.0, 40.0, 600.0, 40.0)},
		{"kind": "tick", "label": "AUTO ADVANCE", "checked": false,
			"rect": Rect2(24.0, 84.0, 600.0, 36.0)},
		{"kind": "club", "club": _club_row("ENG-MUN1", "Manchester United", "MUN"),
			"rect": Rect2(24.0, 130.0, 600.0, 48.0)},
		{"kind": "remove", "rect": Rect2(536.0, 138.0, 88.0, 32.0)},
		{"kind": "chip", "label": "WATCH ALL", "rect": Rect2(346.0, 138.0, 88.0, 28.0)},
		{"kind": "chip", "label": "ALERTS ▾", "rect": Rect2(438.0, 138.0, 94.0, 28.0)},
		{"kind": "tick", "label": "Transfers", "checked": true,
			"rect": Rect2(40.0, 184.0, 500.0, 34.0)},
		{"kind": "chip", "label": "RESET DEFAULTS", "rect": Rect2(40.0, 222.0, 180.0, 28.0)},
	], false)
	_assert_layers(toi)
	toi.queue_free()
	var place := InterestBoard.new()
	add_child(place)
	place.size = Vector2(600.0, 440.0)
	place.settle([
		{"kind": "field", "value": "ars", "placeholder": "SEARCH CLUBS",
			"rect": Rect2(24.0, 40.0, 400.0, 34.0)},
		{"kind": "floor", "label": "England · Premier League",
			"rect": Rect2(24.0, 78.0, 240.0, 34.0)},
		{"kind": "floor_list", "entries": [{"label": "England", "heading": true}],
			"chosen": 0, "marked": -1, "visible_cap": 10, "touch": false,
			"rect": Rect2(24.0, 116.0, 240.0, 70.0)},
		{"kind": "club", "club": _club_row("custom:1", "Harbour Rovers", "HAR"),
			"rect": Rect2(24.0, 200.0, 600.0, 48.0)},
		{"kind": "chip", "label": "SELECTED", "rect": Rect2(432.0, 210.0, 96.0, 28.0)},
		{"kind": "club", "club": _club_row("ENG-ARS1", "Arsenal", "ARS"),
			"rect": Rect2(24.0, 252.0, 600.0, 48.0)},
		{"kind": "chip", "label": "SWAP", "rect": Rect2(432.0, 262.0, 96.0, 28.0)},
		{"kind": "club", "club": _club_row("ENG-EVE1", "Everton", "EVE"),
			"rect": Rect2(24.0, 304.0, 600.0, 48.0)},
		{"kind": "chip", "label": "UNDO  ×", "rect": Rect2(432.0, 314.0, 96.0, 28.0)},
		{"kind": "chip", "label": "FINANCES ▾", "rect": Rect2(24.0, 360.0, 116.0, 28.0)},
		{"kind": "chip", "label": "DONE", "rect": Rect2(150.0, 360.0, 96.0, 28.0)},
	], false)
	_assert_layers(place)
	assert_eq(place._selects.size(), 1, "the place board drew no league select")
	assert_eq(place._lists.size(), 1, "the place board drew no open league list")
	place.queue_free()
	var players := InterestBoard.new()
	add_child(players)
	players.size = Vector2(600.0, 400.0)
	players.settle([
		{"kind": "player_result", "player": _player_row("P-1"),
			"rect": Rect2(24.0, 40.0, 600.0, 40.0)},
		{"kind": "player", "player": _player_row("P-2"),
			"rect": Rect2(24.0, 90.0, 600.0, 62.0)},
		{"kind": "remove", "rect": Rect2(536.0, 104.0, 88.0, 32.0)},
	], false)
	_assert_layers(players)
	players.queue_free()
	var news := InterestNewsBoard.new()
	add_child(news)
	news.size = Vector2(600.0, 400.0)
	news.settle([
		{"kind": "chip", "label": "ALL 12", "rect": Rect2(24.0, 40.0, 80.0, 28.0)},
		{"kind": "chip", "label": "TRANSFERS 5", "rect": Rect2(112.0, 40.0, 110.0, 28.0)},
		{"kind": "interest_card", "event": _news_event(),
			"rect": Rect2(24.0, 80.0, 300.0, 96.0)},
		{"kind": "interest_card", "event": _news_event(),
			"rect": Rect2(334.0, 80.0, 300.0, 96.0)},
	], false)
	_assert_layers(news)
	news.queue_free()
