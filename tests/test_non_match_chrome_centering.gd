extends GdToolsTest


const PROFILES := [
	{"name": "desktop", "density": 1.0, "touch": false, "vp": Vector2(1600, 900)},
	{"name": "touch", "density": 1.0, "touch": true, "vp": Vector2(913, 411)},
	{"name": "high-dpi", "density": 2.0, "touch": false, "vp": Vector2(1600, 900)},
	{"name": "touch-high-dpi", "density": 2.0, "touch": true, "vp": Vector2(913, 411)},
]
const LOAD_ROW_H := {"desktop": 45.0, "touch": 52.0, "high-dpi": 56.0, "touch-high-dpi": 56.0}
var focus: Control = null


func after_each() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func _sync(profile: Dictionary) -> void:
	ChromeDensity.sync(float(profile.get("scale", ChromeDensity.BASE)), null,
		float(profile["density"]))
	if focus != null and is_instance_valid(focus):
		focus.free()
	focus = Control.new()
	focus.theme = UiTheme.theme()
	add_child(focus)


func _baseline(label: Label, font: Font, size: int) -> float:
	return label.position.y + ChromeRhythm.ascent(font, size)


func _label_baseline(label: Label) -> float:
	var px: int = label.get_theme_font_size("font_size")
	var font: Font = label.get_theme_font("font")
	var ascent: float = font.get_ascent(px) if font != null else float(px)
	return label.position.y + ascent


func _hit() -> Dictionary:
	return {"type": EntitySearch.CLUB, "id": "ENG-MUN1",
		"label": "Manchester United", "caption": "PREMIER LEAGUE"}


func test_global_search_field_centres_its_placeholder_query_and_caret() -> void:
	for profile in PROFILES:
		_sync(profile)
		var vp: Vector2 = profile["vp"]
		var touch := bool(profile["touch"])
		var field_rect := Rect2(100.0, 14.0, 320.0, 30.0)
		if touch:
			field_rect = Rect2(24.0, 64.0, 865.0, 44.0)
		var mid: float = field_rect.position.y + field_rect.size.y * 0.5
		var overlay := SearchOverlay.new()
		focus.add_child(overlay)
		var state := EntitySearchState.new()
		state.open = true
		state.expanded = true
		overlay.settle(state, vp, touch, field_rect, -1.0)
		var field: SearchOverlayField = overlay._field
		assert_eq(field.hint.vertical_alignment, VERTICAL_ALIGNMENT_CENTER,
			"the placeholder is not vertically centred at %s" % profile["name"])
		assert_eq(field.hint.position.y, field_rect.position.y,
			"the placeholder box does not start at the bar top at %s" % profile["name"])
		assert_eq(field.hint.size.y, field_rect.size.y,
			"the placeholder box does not span the bar at %s" % profile["name"])
		assert_eq(field.hint.get_theme_font_size("font_size"),
			ChromeDensity.read_size(11),
			"the placeholder font ignored display density at %s" % profile["name"])
		state.query = "manchester"
		state.rows = [_hit()]
		overlay.settle(state, vp, touch, field_rect, -1.0)
		assert_eq(field.text.vertical_alignment, VERTICAL_ALIGNMENT_CENTER,
			"the typed query is not vertically centred at %s" % profile["name"])
		assert_eq(field.text.position.y, field_rect.position.y,
			"the query box does not start at the bar top at %s" % profile["name"])
		assert_eq(field.text.size.y, field_rect.size.y,
			"the query box does not span the bar at %s" % profile["name"])
		assert_eq(field.text.get_theme_font_size("font_size"),
			ChromeDensity.read_size(12),
			"the query font ignored display density at %s" % profile["name"])
		var caret_h: float = clampf(ChromeRhythm.box_h(UiTheme.medium(), 12), 1.0,
			maxf(field_rect.size.y - 8.0, 1.0))
		assert_almost_eq(field.caret.position.y + field.caret.size.y * 0.5, mid, 0.01,
			"the caret left the bar midpoint at %s" % profile["name"])
		assert_almost_eq(field.caret.size.y, caret_h, 0.01,
			"the caret height does not follow its font at %s" % profile["name"])
		assert_lte(field.caret.size.y, field_rect.size.y - 8.0 + 0.01,
			"the caret leaves the bar inset at %s" % profile["name"])
		assert_almost_eq(field.edge.position.y + field.edge.size.y * 0.5, mid, 0.01,
			"the accent stripe left the bar midpoint at %s" % profile["name"])
		assert_almost_eq(field.glass.position.y + field.glass.size.y * 0.5, mid, 0.01,
			"the magnifier left the bar midpoint at %s" % profile["name"])
		if not touch:
			assert_true(field.clear.visible,
				"a typed desktop query lost its clear door at %s" % profile["name"])
			assert_almost_eq(field.clear.position.y + field.clear.size.y * 0.5, mid, 0.01,
				"the clear door left the bar midpoint at %s" % profile["name"])
		else:
			var top := INF
			var bottom := -INF
			for bar in field.collapse_bars:
				var rect := bar as ColorRect
				if not rect.visible:
					continue
				top = minf(top, rect.position.y)
				bottom = maxf(bottom, rect.position.y + rect.size.y)
			assert_almost_eq((top + bottom) * 0.5, mid, 0.01,
				"the collapse button left the bar midpoint at %s" % profile["name"])


func test_global_search_rows_centre_name_and_caption_across_the_full_row() -> void:
	for profile in PROFILES:
		_sync(profile)
		var vp: Vector2 = profile["vp"]
		var touch := bool(profile["touch"])
		var field_rect := Rect2(24.0, 64.0, 865.0, 44.0) if touch \
			else Rect2(100.0, 14.0, 320.0, 30.0)
		var overlay := SearchOverlay.new()
		focus.add_child(overlay)
		var state := EntitySearchState.new()
		state.open = true
		state.expanded = true
		state.query = "manchester"
		state.rows = [_hit()]
		overlay.settle(state, vp, touch, field_rect, -1.0)
		var row: SearchOverlayRow = overlay._list.rows[0] as SearchOverlayRow
		assert_true(row.shown, "the result row never showed at %s" % profile["name"])
		assert_eq(row.skin.size.y, SearchBand.row_h(touch),
			"the result row lost its band height at %s" % profile["name"])
		for label in [row.name, row.caption]:
			assert_eq(label.vertical_alignment, VERTICAL_ALIGNMENT_CENTER,
				"a search row label is not vertically centred at %s" % profile["name"])
			assert_eq(label.position.y, 0.0,
				"a search row label does not start at the row top at %s" % profile["name"])
			assert_eq(label.size.y, row.skin.size.y,
				"a search row label does not span the row at %s" % profile["name"])
		assert_eq(row.name.get_theme_font_size("font_size"),
			ChromeDensity.read_size(12),
			"the result name ignored display density at %s" % profile["name"])
		assert_eq(row.caption.get_theme_font_size("font_size"),
			ChromeDensity.read_size(10),
			"the result caption ignored display density at %s" % profile["name"])


func test_global_search_empty_note_and_rule_use_panel_local_coordinates() -> void:
	for profile in PROFILES:
		_sync(profile)
		var vp: Vector2 = profile["vp"]
		var touch := bool(profile["touch"])
		var field_rect := Rect2(24.0, 64.0, 865.0, 44.0) if touch \
			else Rect2(100.0, 14.0, 320.0, 30.0)
		var overlay := SearchOverlay.new()
		focus.add_child(overlay)
		var state := EntitySearchState.new()
		state.open = true
		state.expanded = true
		state.query = "zzzzz"
		overlay.settle(state, vp, touch, field_rect, -1.0)
		var list: SearchOverlayList = overlay._list
		assert_true(list.note.visible, "the empty-state note never showed at %s" % profile["name"])
		assert_gt(list.skin.position.y, 0.0,
			"the list has no screen offset at %s" % profile["name"])
		assert_eq(list.note.position,
			Vector2(SearchBand.PAD + 8.0, SearchBand.PAD + SearchBand.chips_h(touch)),
			"the empty-state note is not panel-local at %s" % profile["name"])
		assert_eq(list.note.size.y, SearchBand.NOTE_H,
			"the empty-state note does not span its full band at %s" % profile["name"])
		assert_eq(list.note.vertical_alignment, VERTICAL_ALIGNMENT_CENTER,
			"the empty-state note is not vertically centred at %s" % profile["name"])
		assert_eq(list.note.get_theme_font_size("font_size"),
			ChromeDensity.read_size(11),
			"the empty-state note ignored display density at %s" % profile["name"])
		assert_eq(list.rule.position, Vector2(12.0, 4.0),
			"the divider is not panel-local at %s" % profile["name"])
		assert_almost_eq(list.rule.size.x, list.skin.size.x - 24.0, 0.01,
			"the divider lost its panel inset at %s" % profile["name"])


func test_market_field_and_outcome_body_use_the_shared_rhythm() -> void:
	for profile in PROFILES:
		_sync(profile)
		var field := MarketBoardChrome.make_field(focus, 0)
		var rect := Rect2(10.0, 20.0, 240.0, 30.0 if not bool(profile["touch"]) else 44.0)
		MarketBoardChrome.field_at(field, rect,
			{"value": "£12.0M", "hint": "Fee"})
		var value := field["value"] as Label
		assert_eq(value.text, "£12.0M",
			"the market field lost its value at %s" % profile["name"])
		assert_eq(value.get_theme_font_size("font_size"),
			ChromeDensity.read_size(12),
			"the market field ignored display density at %s" % profile["name"])
		assert_almost_eq(_baseline(value, UiTheme.bold(), 12),
			ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), 12), 0.01,
			"the market field left the row baseline at %s" % profile["name"])
		var outcome := MarketBoardChrome.make_outcome(focus, 0)
		var card := Rect2(10.0, 80.0, 300.0, 72.0)
		MarketBoardChrome.outcome_at(outcome, card,
			{"sold": false, "body": "NO BIDS"})
		var body := outcome.get_node("Body") as Label
		assert_true(body.visible,
			"the fallback outcome body hid at %s" % profile["name"])
		assert_eq(body.get_theme_font_size("font_size"),
			ChromeDensity.read_size(12),
			"the fallback outcome body ignored display density at %s" % profile["name"])
		assert_almost_eq(_baseline(body, UiTheme.medium(), 12),
			ChromeRhythm.row_baseline(card.size.y, UiTheme.medium(), 12), 0.01,
			"the fallback outcome body left the row baseline at %s" % profile["name"])


func test_new_league_save_name_field_centres_on_the_row_baseline() -> void:
	for profile in PROFILES:
		_sync(profile)
		var board := StartBoard.new()
		board.hints = DateHints.new()
		focus.add_child(board)
		for height in [30.0, 44.0]:
			var rect := Rect2(24.0, 80.0, 420.0, height)
			board.settle([{"kind": "field", "rect": rect, "value": "Premier League 2026"}],
				true)
			var panel := board.controls("field")[0] as Panel
			var value := panel.get_node("Value") as Label
			assert_eq(value.text, "Premier League 2026",
				"the save-name field lost its value at %s" % profile["name"])
			assert_eq(value.get_theme_font_size("font_size"),
				ChromeDensity.read_size(StartBoard.FIELD_SIZE),
				"the save-name field ignored display density at %s" % profile["name"])
			assert_almost_eq(_baseline(value, UiTheme.bold(), StartBoard.FIELD_SIZE),
				ChromeRhythm.row_baseline(height, UiTheme.bold(), StartBoard.FIELD_SIZE), 0.01,
				"the save-name field left the row baseline at %s" % profile["name"])


func test_cup_draw_pot_chips_and_pair_rows_use_the_shared_rhythm() -> void:
	for profile in PROFILES:
		_sync(profile)
		for row_h in [34.0, 44.0]:
			var board := CupDrawBoard.new()
			focus.add_child(board)
			var pot_rect := Rect2(24.0, 70.0, 500.0, CupDrawBoard.POT_H)
			var pair_rect := Rect2(24.0, 100.0, 800.0, row_h)
			board.settle([
				{"kind": "pots", "pots": ["POT 1", "POT 2"], "rect": pot_rect},
				{"kind": "pair", "pair": {"pot": "POT 1", "home": "A",
					"home_name": "Arsenal", "away": "B", "away_name": "Chelsea"},
					"rect": pair_rect},
			], Vector2(1200.0, 800.0), "")
			var chip_root := board._chips[0] as Control
			var chip_labels: Array = []
			for child in chip_root.get_children():
				if child is Panel:
					chip_labels.append((child as Panel).get_node("Text") as Label)
			assert_eq(chip_labels.size(), 2,
				"the pot chips lost a label at %s" % profile["name"])
			for chip_label in chip_labels:
				var label := chip_label as Label
				assert_eq(label.get_theme_font_size("font_size"),
					ChromeDensity.read_size(CupDrawBoard.CHIP_SIZE),
					"a pot chip ignored display density at %s" % profile["name"])
				assert_almost_eq(_baseline(label, UiTheme.bold(), CupDrawBoard.CHIP_SIZE),
					ChromeRhythm.row_baseline(CupDrawBoard.POT_H, UiTheme.bold(),
						CupDrawBoard.CHIP_SIZE), 0.01,
					"a pot chip left its baseline at %s" % profile["name"])
			var row := board._pairs[0] as SheetRow
			var pot := row.get_node("Left") as Label
			var versus := row.get_node("Versus") as Label
			var home := row.get_node("Home") as Label
			var away := row.get_node("Away") as Label
			assert_almost_eq(_baseline(pot, UiTheme.medium(), CupDrawBoard.POT_SIZE),
				ChromeRhythm.row_baseline(row_h, UiTheme.medium(), CupDrawBoard.POT_SIZE),
				0.01, "the pair pot label left its baseline at %s" % profile["name"])
			assert_almost_eq(_baseline(versus, UiTheme.medium(), CupDrawBoard.POT_SIZE),
				ChromeRhythm.row_baseline(row_h, UiTheme.medium(), CupDrawBoard.POT_SIZE),
				0.01, "the pair versus left its baseline at %s" % profile["name"])
			for name_label in [home, away]:
				assert_eq(name_label.get_theme_font_size("font_size"),
					ChromeDensity.read_size(CupDrawBoard.NAME_SIZE),
					"a pair club name ignored display density at %s" % profile["name"])
				assert_almost_eq(_baseline(name_label, UiTheme.bold(),
					CupDrawBoard.NAME_SIZE),
					ChromeRhythm.row_baseline(row_h, UiTheme.bold(),
						CupDrawBoard.NAME_SIZE), 0.01,
					"a pair club name left its baseline at %s" % profile["name"])


func test_cup_draw_pots_placeholder_and_europe_draw_rows_use_the_shared_rhythm() -> void:
	for profile in PROFILES:
		_sync(profile)
		var cup := CupDrawBoard.new()
		focus.add_child(cup)
		var pot_rect := Rect2(24.0, 70.0, 500.0, CupDrawBoard.POT_H)
		cup.settle([{"kind": "pots", "pots": [], "rect": pot_rect}],
			Vector2(1200.0, 800.0), "")
		var pots_label := (cup._chips[0] as Control).get_node("Label") as Label
		assert_eq(pots_label.text, "POTS",
			"the empty pot header lost its label at %s" % profile["name"])
		assert_almost_eq(_baseline(pots_label, UiTheme.bold(), CupDrawBoard.CHIP_SIZE),
			ChromeRhythm.row_baseline(CupDrawBoard.POT_H, UiTheme.bold(),
				CupDrawBoard.CHIP_SIZE), 0.01,
			"the empty pot header left its baseline at %s" % profile["name"])
		var cup_note_rect := Rect2(24.0, 170.0, 400.0, 18.0)
		cup.settle([{"kind": "note", "label": "THE DRAW IS SETTLED",
			"rect": cup_note_rect}], Vector2(1200.0, 800.0), "")
		var cup_note := cup._notes[0] as Label
		assert_eq(cup_note.get_theme_font_size("font_size"),
			ChromeDensity.read_size(CupDrawBoard.NOTE_SIZE),
			"the cup draw note ignored display density at %s" % profile["name"])
		assert_almost_eq(cup_note.position.y - cup_note_rect.position.y
			+ ChromeRhythm.ascent(UiTheme.medium(), CupDrawBoard.NOTE_SIZE),
			ChromeRhythm.row_baseline(cup_note_rect.size.y, UiTheme.medium(),
				CupDrawBoard.NOTE_SIZE), 0.01,
			"the cup draw note left its baseline at %s" % profile["name"])
		var europe := EuropeDrawBoard.new()
		focus.add_child(europe)
		for row_h in [21.0, 29.0, 43.0]:
			var rect := Rect2(320.0, 100.0, 600.0, row_h)
			var note_rect := Rect2(24.0, 170.0, 400.0, 18.0)
			europe.settle([{"kind": "draw_row",
				"fixture": {"home": "A", "away": "B", "home_name": "Alpha",
					"away_name": "Beta", "matchday": 3},
				"rect": rect},
				{"kind": "note", "label": "THE DRAW IS SETTLED", "rect": note_rect}])
			var europe_note := europe._notes[0] as Label
			assert_eq(europe_note.get_theme_font_size("font_size"),
				ChromeDensity.read_size(EuropeDrawBoard.NOTE_SIZE),
				"the Europe draw note ignored display density at %s" % profile["name"])
			assert_almost_eq(europe_note.position.y - note_rect.position.y
				+ ChromeRhythm.ascent(UiTheme.medium(), EuropeDrawBoard.NOTE_SIZE),
				ChromeRhythm.row_baseline(note_rect.size.y, UiTheme.medium(),
					EuropeDrawBoard.NOTE_SIZE), 0.01,
				"the Europe draw note left its baseline at %s" % profile["name"])
			var panel := europe._rows[0] as Panel
			var home := panel.get_node("Home") as Label
			var away := panel.get_node("Away") as Label
			var between := panel.get_node("Between") as Label
			var md := panel.get_node("MD") as Label
			for label in [home, away]:
				assert_eq(label.get_theme_font_size("font_size"),
					ChromeDensity.read_size(EuropeDrawBoard.ROW_SIZE),
					"a Europe draw club ignored display density at %s" % profile["name"])
				assert_almost_eq(_baseline(label, UiTheme.bold(),
					EuropeDrawBoard.ROW_SIZE),
					ChromeRhythm.row_baseline(row_h, UiTheme.bold(),
						EuropeDrawBoard.ROW_SIZE), 0.01,
					"a Europe draw club left its baseline at %s" % profile["name"])
			assert_almost_eq(_baseline(between, UiTheme.medium(), 9),
				ChromeRhythm.row_baseline(row_h, UiTheme.medium(), 9), 0.01,
				"the Europe draw versus left its baseline at %s" % profile["name"])
			assert_almost_eq(_baseline(md, UiTheme.bold(),
				EuropeDrawBoard.ROW_MD_SIZE),
				ChromeRhythm.row_baseline(row_h, UiTheme.bold(),
					EuropeDrawBoard.ROW_MD_SIZE), 0.01,
				"the Europe draw matchday left its baseline at %s" % profile["name"])


func _europe_row() -> Dictionary:
	return {"position": 1, "club_id": "ENG-ARS1", "club_name": "Arsenal",
		"played": 1, "won": 1, "drawn": 0, "lost": 0, "gf": 2, "ga": 0, "points": 3,
		"gd": 2}


func test_europe_stage_table_rows_and_header_centre_every_column() -> void:
	for profile in PROFILES:
		_sync(profile)
		for height in [21.0, 43.0]:
			var rect := Rect2(10.0, 10.0, 700.0, height)
			var row_panel := EuropeChromeParts.table_row()
			focus.add_child(row_panel)
			EuropeStageTableView.paint(row_panel, rect,
				{"kind": "eu_row", "row": _europe_row(), "zone": "", "interested": false})
			var pos := row_panel.get_node("Pos") as Label
			var club := row_panel.get_node("Club") as Label
			var col := row_panel.get_node("Col0") as Label
			assert_eq(pos.get_theme_font_size("font_size"),
				ChromeDensity.read_size(EuropeChromeParts.TABLE_ROW_SIZE),
				"the Europe row position ignored display density at %s" % profile["name"])
			assert_almost_eq(_baseline(pos, UiTheme.medium(),
				EuropeChromeParts.TABLE_ROW_SIZE),
				ChromeRhythm.row_baseline(height, UiTheme.medium(),
					EuropeChromeParts.TABLE_ROW_SIZE), 0.01,
				"the Europe row position left its baseline at %s" % profile["name"])
			assert_eq(club.get_theme_font_size("font_size"),
				ChromeDensity.read_size(EuropeChromeParts.TABLE_NAME_SIZE),
				"the Europe row club ignored display density at %s" % profile["name"])
			assert_almost_eq(_baseline(club, UiTheme.bold(),
				EuropeChromeParts.TABLE_NAME_SIZE),
				ChromeRhythm.row_baseline(height, UiTheme.bold(),
					EuropeChromeParts.TABLE_NAME_SIZE), 0.01,
				"the Europe row club left its baseline at %s" % profile["name"])
			assert_almost_eq(_baseline(col, UiTheme.medium(),
				EuropeChromeParts.TABLE_ROW_SIZE),
				ChromeRhythm.row_baseline(height, UiTheme.medium(),
					EuropeChromeParts.TABLE_ROW_SIZE), 0.01,
				"the Europe row column left its baseline at %s" % profile["name"])
			var head_panel := EuropeChromeParts.table_row()
			focus.add_child(head_panel)
			EuropeStageTableView.paint(head_panel, rect, {"kind": "eu_head"})
			var head_pos := head_panel.get_node("Pos") as Label
			var head_club := head_panel.get_node("Club") as Label
			assert_almost_eq(_baseline(head_pos, UiTheme.medium(),
				EuropeChromeParts.TABLE_ROW_SIZE),
				ChromeRhythm.row_baseline(height, UiTheme.medium(),
					EuropeChromeParts.TABLE_ROW_SIZE), 0.01,
				"the Europe header position left its baseline at %s" % profile["name"])
			assert_almost_eq(_baseline(head_club, UiTheme.bold(),
				EuropeChromeParts.TABLE_NAME_SIZE),
				ChromeRhythm.row_baseline(height, UiTheme.bold(),
					EuropeChromeParts.TABLE_NAME_SIZE), 0.01,
				"the Europe header club left its baseline at %s" % profile["name"])


func test_teams_of_interest_rows_and_remove_doors_centre_their_labels() -> void:
	for profile in PROFILES:
		_sync(profile)
		var rows := InterestRows.new()
		var row_h: float = 48.0 if bool(profile["touch"]) else 34.0
		var club := {"name": "Manchester United", "abbr": "MUN",
			"color": UiTheme.color(&"gold")}
		var result_rect := Rect2(10.0, 20.0, 520.0, row_h)
		rows.result_at(focus, 0, result_rect, club)
		var result := rows.controls("result")[0] as Panel
		var name := result.get_node("Name") as Label
		var add_door := result.get_node("Door") as Label
		assert_eq(name.get_theme_font_size("font_size"),
			ChromeDensity.read_size(InterestRows.RESULT_NAME_SIZE),
			"a ToI result name ignored display density at %s" % profile["name"])
		assert_almost_eq(_baseline(name, UiTheme.bold(), InterestRows.RESULT_NAME_SIZE),
			ChromeRhythm.row_baseline(row_h, UiTheme.bold(),
				InterestRows.RESULT_NAME_SIZE), 0.01,
			"a ToI result name left its baseline at %s" % profile["name"])
		assert_eq(add_door.get_theme_font_size("font_size"),
			ChromeDensity.read_size(InterestRows.RESULT_DOOR_SIZE),
			"a ToI ADD door ignored display density at %s" % profile["name"])
		assert_almost_eq(_baseline(add_door, UiTheme.bold(),
			InterestRows.RESULT_DOOR_SIZE),
			ChromeRhythm.row_baseline(row_h, UiTheme.bold(),
				InterestRows.RESULT_DOOR_SIZE), 0.01,
			"a ToI ADD door left its baseline at %s" % profile["name"])
		rows.player_result_at(focus, 0, result_rect,
			{"name": "Alpha", "pos": "ST", "ovr": 80})
		var player_result := rows.controls("result")[0] as Panel
		var player_name := player_result.get_node("Name") as Label
		var player_door := player_result.get_node("Door") as Label
		assert_almost_eq(_baseline(player_name, UiTheme.bold(),
			InterestRows.RESULT_NAME_SIZE),
			ChromeRhythm.row_baseline(row_h, UiTheme.bold(),
				InterestRows.RESULT_NAME_SIZE), 0.01,
			"a ToI player result name left its baseline at %s" % profile["name"])
		assert_almost_eq(_baseline(player_door, UiTheme.bold(),
			InterestRows.RESULT_DOOR_SIZE),
			ChromeRhythm.row_baseline(row_h, UiTheme.bold(),
				InterestRows.RESULT_DOOR_SIZE), 0.01,
			"a ToI player ADD door left its baseline at %s" % profile["name"])
		var club_rect := Rect2(10.0, 70.0, 520.0, row_h)
		rows.club_at(focus, 0, club_rect, club)
		var shortlist := rows.controls("club")[0] as Panel
		var shortlist_name := shortlist.get_node("Name") as Label
		assert_eq(shortlist_name.get_theme_font_size("font_size"),
			ChromeDensity.read_size(InterestRows.CLUB_NAME_SIZE),
			"a ToI shortlist name ignored display density at %s" % profile["name"])
		assert_almost_eq(_baseline(shortlist_name, UiTheme.bold(),
			InterestRows.CLUB_NAME_SIZE),
			ChromeRhythm.row_baseline(row_h, UiTheme.bold(),
				InterestRows.CLUB_NAME_SIZE), 0.01,
			"a ToI shortlist name left its baseline at %s" % profile["name"])
		var remove_rect := Rect2(440.0, 70.0, 88.0, 26.0 if not bool(profile["touch"]) else 44.0)
		rows.remove_at(focus, 0, remove_rect)
		var remove := rows.controls("remove")[0] as Panel
		var remove_label := remove.get_node("Text") as Label
		assert_eq(remove_label.vertical_alignment, VERTICAL_ALIGNMENT_CENTER,
			"the REMOVE label is not vertically centred at %s" % profile["name"])
		assert_eq(remove_label.position, Vector2.ZERO,
			"the REMOVE label left its panel origin at %s" % profile["name"])
		assert_eq(remove_label.size, remove_rect.size,
			"the REMOVE label does not span its door at %s" % profile["name"])
		assert_eq(remove_label.get_theme_font_size("font_size"),
			ChromeDensity.read_size(InterestRows.REMOVE_SIZE),
			"the REMOVE label ignored display density at %s" % profile["name"])
		var player_rect := Rect2(10.0, 130.0, 520.0, 62.0)
		rows.player_at(focus, 0, player_rect,
			{"name": "Alpha", "pos": "ST", "ovr": 80, "status": "FORMING",
				"club": "Manchester United", "next": "2026-09-01"})
		var player_panel := rows.controls("player")[0] as Panel
		var status := player_panel.get_node("Status") as Label
		assert_eq(status.get_theme_font_size("font_size"),
			ChromeDensity.read_size(InterestRows.PLAYER_STATUS_SIZE),
			"a ToI player status ignored display density at %s" % profile["name"])
		assert_almost_eq(_baseline(status, UiTheme.bold(),
			InterestRows.PLAYER_STATUS_SIZE),
			ChromeRhythm.row_baseline(player_rect.size.y, UiTheme.bold(),
				InterestRows.PLAYER_STATUS_SIZE), 0.01,
			"a ToI player status left its baseline at %s" % profile["name"])


func test_calendar_day_numbers_and_day_headings_use_the_shared_rhythm() -> void:
	for profile in PROFILES:
		_sync(profile)
		var vp: Vector2 = profile["vp"]
		var touch := bool(profile["touch"])
		var view := LeagueCalendarView.new()
		var board := view.board
		focus.add_child(board)
		var fixture := {"id": "gw01-ARS-CFC", "matchday": 1, "kickoff": "2026-08-15",
			"kickoff_time": "15:00", "home_club_id": "ARS", "away_club_id": "CFC",
			"home_name": "Arsenal", "away_name": "Chelsea", "home_goals": 0,
			"away_goals": 0, "status": "pending", "competition_id": "PL"}
		var euro := {"id": "gw01-LIV-MCI", "matchday": 1, "kickoff": "2026-08-15",
			"kickoff_time": "15:00", "home_club_id": "LIV", "away_club_id": "MCI",
			"home_name": "Liverpool", "away_name": "Man City", "home_goals": 0,
			"away_goals": 0, "status": "pending", "competition_id": "UCL"}
		var data := {"month": "2026-08", "day": "2026-08-15", "touch": touch, "filters": [],
			"days": {"2026-08-15": {"n": 2, "played": 0,
				"by_league": {"PL": {"n": 1, "played": 0},
					"UCL": {"n": 1, "played": 0}}}},
			"day_fixtures": [fixture, euro], "interests": []}
		board.size = vp
		var items: Array = view.layout(vp, data)
		var cell_panel := board._cells[0]["panel"] as Panel
		var day := board._cells[0]["day"] as Label
		assert_almost_eq(_label_baseline(day),
			ChromeRhythm.row_baseline(cell_panel.size.y * 0.5, UiTheme.medium(),
				LeagueCalendarBoard.ROW_SIZE), 0.01,
			"the calendar day number left its top band midpoint at %s" % profile["name"])
		var marked_cell: Dictionary = board._cells[14]
		var marks: Array = marked_cell["marks"]
		assert_true(not marks.is_empty(),
			"the mixed calendar day drew no mark at %s" % profile["name"])
		assert_true((marks[0] as Label).visible,
			"the mixed calendar mark stayed hidden at %s" % profile["name"])
		var head_rect := Rect2()
		for item in items:
			if str(item.get("kind", "")) == "league_head":
				head_rect = item["rect"]
				break
		assert_gt(head_rect.size.y, 0.0,
			"the calendar laid out no league heading at %s" % profile["name"])
		var head := board._heads[0] as Label
		assert_eq(head.get_theme_font_size("font_size"),
			ChromeDensity.read_size(LeagueCalendarBoard.HEAD_SIZE),
			"the calendar heading ignored display density at %s" % profile["name"])
		assert_almost_eq(_baseline(head, UiTheme.bold(), LeagueCalendarBoard.HEAD_SIZE),
			head_rect.position.y + ChromeRhythm.row_baseline(head_rect.size.y,
				UiTheme.bold(), LeagueCalendarBoard.HEAD_SIZE), 0.01,
			"the calendar heading left its row midpoint at %s" % profile["name"])


func test_hub_plan_suggest_chips_use_the_shared_rhythm() -> void:
	for profile in PROFILES:
		_sync(profile)
		var strip := PlanRowStrip.new()
		focus.add_child(strip)
		for size in [0, ChromeDensity.read_size(ChipPill.READ_SIZE)]:
			var rect := Rect2(24.0, 100.0, 170.0, 44.0)
			strip.settle([{"kind": "chip", "label": "SUGGEST WATCHES", "rect": rect,
				"text_size": size}])
			var label := (strip._suggests[0] as Panel).get_node("Text") as Label
			var design: int = 10 if size <= 0 else size
			assert_eq(label.get_theme_font_size("font_size"),
				ChromeDensity.read_size(design),
				"the suggest chip ignored display density at %s" % profile["name"])
			assert_almost_eq(_baseline(label, UiTheme.bold(), design),
				ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), design), 0.01,
				"the suggest chip left its row midpoint at %s" % profile["name"])


func _visible(pool: Array) -> Array:
	var out: Array = []
	for node in pool:
		if (node as Control).visible:
			out.append(node)
	return out


func _glyph_box(label: Label, font: Font, size: int) -> Rect2:
	var base: float = label.position.y + ChromeRhythm.ascent(font, size)
	var asc := ChromeRhythm.ascent(font, size)
	return Rect2(label.position.x, base - asc, ChromeRhythm.width(font, label.text, size),
		ChromeRhythm.box_h(font, size))


func _load_sheet(profile: Dictionary, saves: Array) -> Dictionary:
	_sync(profile)
	var sheet := LeagueLoadSheet.new()
	focus.add_child(sheet.board)
	sheet.load_layout(profile["vp"], {"saves": saves, "touch": bool(profile["touch"])})
	var rows := _visible(sheet.board.controls("save_row"))
	var deletes := _visible(sheet.board.controls("delete"))
	assert_eq(rows.size(), 1, "the load sheet lost its save row at %s" % profile["name"])
	assert_eq(deletes.size(), 1, "the load sheet lost its delete plate at %s" % profile["name"])
	return {"sheet": sheet, "row": rows[0] as Panel, "delete": deletes[0] as Panel}


func test_load_league_save_rows_follow_the_shared_rhythm() -> void:
	var saves := [{"slug": "a", "name": "My League Sim", "status": "in_progress",
		"current_date": "2026-09-05", "competitions": "PL", "uefa": "off", "modified": 0}]
	for profile in PROFILES:
		var laid := _load_sheet(profile, saves)
		var row: Panel = laid["row"]
		var delete: Panel = laid["delete"]
		var touch := bool(profile["touch"])
		var tag := str(profile["name"])
		var row_rect := Rect2(row.position, row.size)
		var delete_rect := Rect2(delete.position, delete.size)
		assert_almost_eq(row.size.y, float(LOAD_ROW_H[tag]), 0.01,
			"the save row lost its %s pitch" % tag)
		assert_almost_eq(row.size.y, StartSaveRows.row_height(touch), 0.01,
			"the save row left the content-driven pitch at %s" % tag)
		assert_gte(row.size.y, ChromeRhythm.stack_pitch(40.0, ChromeRhythm.INSET_Y,
			UiTheme.bold(), StartSaveRows.SAVE_NAME_SIZE, StartSaveRows.SAVE_LINE_SIZE),
			"the save row fell under the two-line stack at %s" % tag)
		assert_gte(row.size.y, StartSaveRows.delete_min_h(touch) + 8.0,
			"the save row fell under the delete floor at %s" % tag)
		var name_label := row.get_node("Name") as Label
		var line_label := row.get_node("Line") as Label
		assert_eq(name_label.get_theme_font_size("font_size"),
			ChromeDensity.read_size(StartSaveRows.SAVE_NAME_SIZE),
			"the save name ignored display density at %s" % tag)
		assert_eq(line_label.get_theme_font_size("font_size"),
			ChromeDensity.read_size(StartSaveRows.SAVE_LINE_SIZE),
			"the save subtitle ignored display density at %s" % tag)
		var bases: Array = ChromeRhythm.stack_baselines(row.size.y, ChromeRhythm.INSET_Y,
			UiTheme.bold(), StartSaveRows.SAVE_NAME_SIZE, StartSaveRows.SAVE_LINE_SIZE,
			ChromeRhythm.CLEAR)
		assert_almost_eq(_baseline(name_label, UiTheme.bold(), StartSaveRows.SAVE_NAME_SIZE),
			float(bases[0]), 0.01, "the save name left its stack baseline at %s" % tag)
		assert_almost_eq(_baseline(line_label, UiTheme.medium(), StartSaveRows.SAVE_LINE_SIZE),
			float(bases[1]), 0.01, "the save subtitle left its stack baseline at %s" % tag)
		var name_box := _glyph_box(name_label, UiTheme.bold(), StartSaveRows.SAVE_NAME_SIZE)
		var line_box := _glyph_box(line_label, UiTheme.medium(), StartSaveRows.SAVE_LINE_SIZE)
		assert_false(name_box.intersects(line_box),
			"the save name collided with its subtitle at %s" % tag)
		assert_gte(line_box.position.y - name_box.end.y, 8.0 - 0.01,
			"the save name and subtitle kept under 8 units clear at %s" % tag)
		assert_gte(name_box.position.y, 4.0 - 0.01,
			"the save name clipped the top border at %s" % tag)
		assert_lte(line_box.end.y, row.size.y - 4.0 + 0.01,
			"the save subtitle clipped the bottom border at %s" % tag)
		for entry in [[name_label, UiTheme.bold(), StartSaveRows.SAVE_NAME_SIZE],
				[line_label, UiTheme.medium(), StartSaveRows.SAVE_LINE_SIZE]]:
			var label: Label = entry[0]
			var font: Font = entry[1]
			var size: int = entry[2]
			assert_almost_eq(label.position.x, StartSaveRows.ROW_INSET, 0.01,
				"a save label left its text inset at %s" % tag)
			assert_lte(label.position.x + ChromeRhythm.width(font, label.text, size),
				delete_rect.position.x - ChromeRhythm.CLEAR + 0.01,
				"a save label ran under the delete plate at %s" % tag)
			assert_lte(label.position.x + label.size.x,
				delete_rect.position.x - ChromeRhythm.CLEAR + 0.01,
				"a save label claimed room behind the delete plate at %s" % tag)
		assert_true(row_rect.encloses(delete_rect),
			"the delete plate left its row at %s" % tag)
		assert_almost_eq(delete_rect.position.y - row_rect.position.y, 4.0, 0.01,
			"the delete plate lost its top padding at %s" % tag)
		assert_almost_eq(row_rect.end.x - delete_rect.end.x, 4.0, 0.01,
			"the delete plate lost its right padding at %s" % tag)
		assert_almost_eq(row_rect.end.y - delete_rect.end.y, 4.0, 0.01,
			"the delete plate lost its bottom padding at %s" % tag)
		assert_almost_eq(delete_rect.size.x, StartSaveRows.delete_w(touch), 0.01,
			"the delete plate lost its width at %s" % tag)
		assert_almost_eq(delete_rect.size.y, row.size.y - 8.0, 0.01,
			"the delete plate did not grow with its row at %s" % tag)
		var x := delete.get_node("Text") as Label
		assert_eq(x.get_theme_font_size("font_size"),
			ChromeDensity.read_size(StartSaveRows.FIELD_SIZE),
			"the delete glyph ignored display density at %s" % tag)
		assert_almost_eq(_baseline(x, UiTheme.bold(), StartSaveRows.FIELD_SIZE),
			ChromeRhythm.row_baseline(delete_rect.size.y, UiTheme.bold(),
				StartSaveRows.FIELD_SIZE), 0.01,
			"the delete glyph left the plate baseline at %s" % tag)
		var x_box := _glyph_box(x, UiTheme.bold(), StartSaveRows.FIELD_SIZE)
		assert_gte(x_box.position.y, -0.01,
			"the delete glyph clipped the plate top at %s" % tag)
		assert_lte(x_box.end.y, delete_rect.size.y + 0.01,
			"the delete glyph clipped the plate bottom at %s" % tag)
		assert_gte(x_box.position.x, -0.01,
			"the delete glyph clipped the plate left at %s" % tag)
		assert_lte(x_box.end.x, delete_rect.size.x + 0.01,
			"the delete glyph clipped the plate right at %s" % tag)
		assert_almost_eq(x_box.get_center().x, delete_rect.size.x * 0.5, 0.01,
			"the delete glyph left the plate centre at %s" % tag)


func test_a_pooled_save_row_follows_a_density_change() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	if focus != null and is_instance_valid(focus):
		focus.free()
	focus = Control.new()
	focus.theme = UiTheme.theme()
	add_child(focus)
	var sheet := LeagueLoadSheet.new()
	focus.add_child(sheet.board)
	var saves := [{"slug": "a", "name": "My League Sim", "status": "in_progress",
		"current_date": "2026-09-05", "competitions": "PL", "uefa": "off", "modified": 0}]
	sheet.load_layout(Vector2(1600, 900), {"saves": saves, "touch": false})
	var row := _visible(sheet.board.controls("save_row"))[0] as Panel
	var delete := _visible(sheet.board.controls("delete"))[0] as Panel
	assert_almost_eq(row.size.y, 45.0, 0.01, "the desktop save row lost its normal-density pitch")
	assert_eq((row.get_node("Name") as Label).get_theme_font_size("font_size"), 14,
		"the desktop save name lost its normal-density size")
	assert_eq((delete.get_node("Text") as Label).get_theme_font_size("font_size"), 15,
		"the desktop delete glyph lost its normal-density size")
	ChromeDensity.sync(ChromeDensity.BASE, null, 2.0)
	sheet.load_layout(Vector2(1600, 900), {"saves": saves, "touch": false})
	var tall := _visible(sheet.board.controls("save_row"))[0] as Panel
	var tall_delete := _visible(sheet.board.controls("delete"))[0] as Panel
	assert_is(tall, row, "the save row did not reuse its pooled panel")
	assert_almost_eq(tall.size.y, 56.0, 0.01, "the pooled save row did not grow with the density")
	assert_eq((tall.get_node("Name") as Label).get_theme_font_size("font_size"), 16,
		"the pooled save name ignored the density change")
	assert_eq((tall.get_node("Line") as Label).get_theme_font_size("font_size"), 16,
		"the pooled save subtitle ignored the density change")
	assert_eq((tall_delete.get_node("Text") as Label).get_theme_font_size("font_size"), 16,
		"the pooled delete glyph ignored the density change")
	assert_almost_eq(tall_delete.size.y, 48.0, 0.01,
		"the pooled delete plate did not grow with the density")
	assert_almost_eq(tall_delete.position.y - tall.position.y, 4.0, 0.01,
		"the pooled delete plate lost its top padding")


func _war_floor_view() -> Dictionary:
	var bid := {"id": "bid:a", "state": MarketWars.ACTIVE, "buyer_name": "Buyer A",
		"buyer_id": "ENG-ARS1", "buyer_country": "ENG", "fee": 7_000_000,
		"score": 0.8, "lead": true, "live": true, "weight": 1.0}
	return {
		"empty": false, "war_id": "war:floor:1", "date": "2026-08-20",
		"state": MarketWars.OPEN, "player_id": "probe-player", "player_name": "Probe",
		"closes_on": "2026-08-31", "opens_on": "2026-08-20", "can_act": false,
		"touch": false, "ask": 8_000_000, "seller_id": "ENG-LIV1",
		"seller_name": "Liverpool", "seller_country": "ENG", "total": 1,
		"sole_bidder": true, "bids": [bid], "top": [bid], "rest": [],
		"timeline": [{"date": "2026-08-20", "kind": "open", "detail": ""}],
	}


func _war_item(items: Array, kind: String, label_text: String) -> Dictionary:
	for item in items:
		if str(item.get("kind", "")) == kind and str(item.get("label", "")) == label_text:
			return item
	return {}


func _board_label(board: Node, text: String) -> Label:
	for child in board.get_children():
		if child is Label and (child as Label).visible and (child as Label).text == text:
			return child as Label
	return null


func test_war_sheet_captions_and_bid_cards_hold_their_bands_at_every_readable_floor() -> void:
	var floors := [
		{"tag": "min-10", "scale": ChromeDensity.BASE, "density": 1.0},
		{"tag": "min-16", "scale": ChromeDensity.BASE, "density": 2.0},
		{"tag": "min-20", "scale": 1.0, "density": 2.0},
	]
	for floor in floors:
		for vp in [Vector2(1600, 900), Vector2(360, 640)]:
			var profile := {"name": "%s %s" % [str(floor["tag"]), str(vp)],
				"scale": float(floor["scale"]), "density": float(floor["density"]),
				"touch": vp.x < LeagueWarSheet.WIDE_AT, "vp": vp}
			_sync(profile)
			var sheet := LeagueWarSheet.new()
			var board: Control = sheet.body_board()
			focus.add_child(board)
			var items: Array = sheet.layout(vp, _war_floor_view())
			sheet.settle(items, vp)
			var seller := _war_item(items, "seller", "")
			var header_item: Dictionary = {}
			for item in items:
				if str(item.get("kind", "")) == "caption" \
						and str(item.get("label", "")).begins_with("LIVE BIDS"):
					header_item = item
			var bubble := _war_item(items, "bubble", "")
			assert_false(seller.is_empty(), "the seller card vanished at %s" % profile["name"])
			assert_false(header_item.is_empty(),
				"the live-bids header band vanished at %s" % profile["name"])
			assert_false(bubble.is_empty(), "the bid card vanished at %s" % profile["name"])
			if seller.is_empty() or header_item.is_empty() or bubble.is_empty():
				board.queue_free()
				continue
			var seller_rect: Rect2 = seller["rect"]
			var header_rect: Rect2 = header_item["rect"]
			var bubble_rect: Rect2 = bubble["rect"]
			if vp.x >= LeagueWarSheet.WIDE_AT:
				assert_almost_eq(header_rect.position.y, seller_rect.position.y, 0.01,
					"the live-bids header left the seller top at %s" % profile["name"])
			else:
				assert_almost_eq(header_rect.position.y, seller_rect.end.y + 10.0, 0.01,
					"the bid column lost its 10-unit gap at %s" % profile["name"])
			assert_almost_eq((bubble_rect as Rect2).size.y,
				MarketBoardChrome.card_height(LeagueWarSheet.BUBBLE_H, bool(profile["touch"])),
				0.01, "the bid card height ignored the readable floor at %s" % profile["name"])
			var bands := [
				{"item": header_item,
					"label": _board_label(board, "LIVE BIDS · 1 LIVE — SOLE BIDDER"),
					"font": UiTheme.bold(), "name": "LIVE BIDS header",
					"next": bubble_rect.position.y},
			]
			for band in bands:
				var band_item: Dictionary = band["item"]
				var band_label: Label = band["label"]
				var font: Font = band["font"]
				var band_name := str(band["name"])
				assert_not_null(band_label, "the sheet did not paint %s at %s" % [
					band_name, profile["name"]])
				if band_label == null:
					continue
				assert_eq(band_label.get_theme_font_size("font_size"),
					ChromeDensity.read_size(10),
					"a caption ignored the readable floor at %s" % profile["name"])
				var band_rect: Rect2 = band_item["rect"]
				var glyph := _glyph_box(band_label, font, 10)
				assert_gte(glyph.position.x, band_rect.position.x - 0.01,
					"%s started left of its band at %s" % [band_name, profile["name"]])
				assert_lte(glyph.end.x, band_rect.end.x + 0.01,
					"%s ran past its band right edge at %s" % [band_name, profile["name"]])
				assert_gte(glyph.position.y, band_rect.position.y - 0.01,
					"%s rose above its band at %s" % [band_name, profile["name"]])
				assert_lte(glyph.end.y, band_rect.end.y + 0.01,
					"%s crossed its band bottom at %s" % [band_name, profile["name"]])
				assert_gte(float(band["next"]) - glyph.end.y, 8.0 - 0.01,
					"%s did not clear the next row by 8 units at %s" % [
						band_name, profile["name"]])
			var cards := 0
			for child in board.get_children():
				if not (child is Panel) or not (child as Control).visible:
					continue
				var panel := child as Panel
				if not panel.has_node("Name") or not panel.has_node("Note"):
					continue
				cards += 1
				var specs := [
					[panel.get_node("Name") as Label, MarketBoardChrome.NAME_SIZE],
					[panel.get_node("Value") as Label, MarketBoardChrome.VALUE_SIZE],
					[panel.get_node("Note") as Label, MarketBoardChrome.NOTE_SIZE],
				]
				for spec in specs:
					var callout: Label = spec[0]
					var size: int = spec[1]
					if not callout.visible:
						continue
					assert_eq(callout.get_theme_font_size("font_size"),
						ChromeDensity.read_size(size),
						"a card label ignored the readable floor at %s" % profile["name"])
					var box := _glyph_box(callout, UiTheme.bold(), size)
					assert_gte(box.position.x, -0.01,
						"a card label started outside its card at %s" % profile["name"])
					assert_lte(box.end.x, panel.size.x + 0.01,
						"a card label ran past its card at %s" % profile["name"])
					assert_gte(box.position.y, -0.01,
						"a card label rose above its card at %s" % profile["name"])
					assert_lte(box.end.y, panel.size.y + 0.01,
						"a card label crossed its card border at %s" % profile["name"])
			assert_gte(cards, 2, "the sheet lost its seller or bid card at %s" % profile["name"])
			board.queue_free()


func test_market_captions_align_opt_in_and_headers_stay_at_the_lane_edge_after_relayout() -> void:
	for profile in PROFILES:
		_sync(profile)
		var band_h: float = ChromeRhythm.pitch(18.0, UiTheme.bold(), 10)
		var rect := Rect2(40.0, 20.0, 300.0, band_h)
		var left_label := WikiText.new_label(10, true, UiTheme.color(&"dim"))
		focus.add_child(left_label)
		MarketBoardChrome.text_at(left_label, rect, "caption",
			{"label": "LIVE BIDS · 2 LIVE"}, 10)
		assert_almost_eq(left_label.position.x, rect.position.x, 0.01,
			"the default caption moved off its left edge at %s" % profile["name"])
		var left_box := _glyph_box(left_label, UiTheme.bold(), 10)
		assert_gte(left_box.position.y, rect.position.y - 0.01,
			"a default caption rose above its band at %s" % profile["name"])
		assert_lte(left_box.end.y, rect.end.y + 0.01,
			"a default caption crossed its band bottom at %s" % profile["name"])
		var right_label := WikiText.new_label(10, true, UiTheme.color(&"dim"))
		focus.add_child(right_label)
		MarketBoardChrome.text_at(right_label, rect, "caption",
			{"label": "LIVE BIDS · 2 LIVE", "align": "right"}, 10)
		var width: float = ChromeRhythm.width(UiTheme.bold(), "LIVE BIDS · 2 LIVE", 10)
		assert_almost_eq(right_label.position.x, rect.end.x - width, 0.01,
			"a right caption is not flush with its band right edge at %s" % profile["name"])
		assert_almost_eq(right_label.position.x + width, rect.end.x, 0.01,
			"a right caption box left its band right edge at %s" % profile["name"])
	var sheet := LeagueWarSheet.new()
	var board: Control = sheet.body_board()
	add_child(board)
	for config in [["10", ChromeDensity.BASE, 1.0, 1600.0],
			["16", ChromeDensity.BASE, 2.0, 1600.0],
			["20", 1.0, 2.0, 1600.0],
			["20-phone", 1.0, 2.0, 360.0]]:
		ChromeDensity.sync(float(config[1]), null, float(config[2]))
		var vp := Vector2(float(config[3]), 900.0 if float(config[3]) >= 1000.0 else 640.0)
		sheet.settle(sheet.layout(vp, _war_floor_view()), vp)
		var header_label := _board_label(board, "LIVE BIDS · 1 LIVE — SOLE BIDDER")
		assert_not_null(header_label,
			"the pooled board lost its live-bids header at %s" % str(config[0]))
		if header_label == null:
			continue
		var lane_x := 24.0
		if vp.x >= LeagueWarSheet.WIDE_AT:
			lane_x = 24.0 + minf(LeagueWarSheet.SELLER_W, vp.x - 48.0) + LeagueWarSheet.LANE_GAP
		assert_almost_eq(header_label.position.x, lane_x, 0.01,
			"the relaid live-bids header left the bid lane edge at %s" % str(config[0]))
		assert_eq(header_label.get_theme_font_size("font_size"),
			ChromeDensity.read_size(10),
			"the relaid header ignored the readable floor at %s" % str(config[0]))
	board.queue_free()


func test_long_load_league_save_text_ellipsizes_before_the_delete_plate() -> void:
	var long_name := "A Very Long Named Season ".repeat(16)
	var long_status := "a_very_long_status_that_keeps_going_".repeat(16)
	var saves := [{"slug": "a", "name": long_name, "status": long_status,
		"current_date": "2026-09-05", "competitions": "PL,CH,L1,L2,NL", "uefa": "on",
		"modified": 0}]
	for profile in PROFILES:
		var laid := _load_sheet(profile, saves)
		var row: Panel = laid["row"]
		var delete: Panel = laid["delete"]
		var tag := str(profile["name"])
		var room: float = delete.position.x - ChromeRhythm.CLEAR \
			- (row.position.x + StartSaveRows.ROW_INSET)
		var name_label := row.get_node("Name") as Label
		var line_label := row.get_node("Line") as Label
		assert_true(name_label.text.ends_with(ChromeRhythm.ELLIPSIS),
			"a long save name did not ellipsize at %s" % tag)
		assert_true(line_label.text.ends_with(ChromeRhythm.ELLIPSIS),
			"a long save subtitle did not ellipsize at %s" % tag)
		assert_almost_eq(name_label.size.x, room, 0.01,
			"the save name did not claim the full text room at %s" % tag)
		assert_almost_eq(line_label.size.x, room, 0.01,
			"the save subtitle did not claim the full text room at %s" % tag)
		assert_lte(name_label.position.x + ChromeRhythm.width(UiTheme.bold(),
			name_label.text, StartSaveRows.SAVE_NAME_SIZE),
			room + StartSaveRows.ROW_INSET + 0.01,
			"the ellipsized save name ran under the delete plate at %s" % tag)
		assert_lte(line_label.position.x + ChromeRhythm.width(UiTheme.medium(),
			line_label.text, StartSaveRows.SAVE_LINE_SIZE),
			room + StartSaveRows.ROW_INSET + 0.01,
			"the ellipsized save subtitle ran under the delete plate at %s" % tag)
		assert_lte(name_label.position.x + name_label.size.x,
			delete.position.x - ChromeRhythm.CLEAR + 0.01,
			"the save name reserved room behind the delete plate at %s" % tag)
		assert_lte(line_label.position.x + line_label.size.x,
			delete.position.x - ChromeRhythm.CLEAR + 0.01,
			"the save subtitle reserved room behind the delete plate at %s" % tag)
