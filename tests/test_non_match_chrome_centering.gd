extends GdToolsTest


const PROFILES := [
	{"name": "desktop", "density": 1.0, "touch": false, "vp": Vector2(1600, 900)},
	{"name": "touch", "density": 1.0, "touch": true, "vp": Vector2(913, 411)},
	{"name": "high-dpi", "density": 2.0, "touch": false, "vp": Vector2(1600, 900)},
	{"name": "touch-high-dpi", "density": 2.0, "touch": true, "vp": Vector2(913, 411)},
	{"name": "readable-20", "density": 2.5, "touch": false, "vp": Vector2(1649, 900)},
]
const LOAD_ROW_H := {"desktop": 46.0, "touch": 52.0, "high-dpi": 56.0,
	"touch-high-dpi": 56.0, "readable-20": 64.0}
var focus: Control = null
var CHROME_CACHE := TestScratch.dir("cache_test_non_match_chrome_centering")


func before_all() -> void:
	PLDatabase.cache_dir = CHROME_CACHE
	TestScratch.clear(CHROME_CACHE)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.reset()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	TestScratch.clear(CHROME_CACHE)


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


func _baseline(label: Label, font: Font, size: Variant) -> float:
	return label.position.y + ChromeRhythm.ascent(font, size)


func _two_pane(vp: Vector2) -> bool:
	return int(ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W, 2,
		ResponsiveGrid.GUTTER)["cols"]) >= 2


func _bid_lane_x(vp: Vector2) -> float:
	var split := ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W, 2, ResponsiveGrid.GUTTER)
	return 24.0 + minf(LeagueWarSheet.SELLER_W, float(split["cell_w"])) \
		+ float(split["gutter"])


func _tap_h(base: float, touch: bool) -> float:
	return maxf(base, 44.0) if touch else base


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
			UiTypography.resolve(&"body"),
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
			UiTypography.resolve(&"body"),
			"the query font ignored display density at %s" % profile["name"])
		var caret_h: float = clampf(ChromeRhythm.box_h(UiTheme.medium(), &"body"), 1.0,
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
			UiTypography.resolve(&"body"),
			"the result name ignored display density at %s" % profile["name"])
		assert_eq(row.caption.get_theme_font_size("font_size"),
			UiTypography.resolve(&"caption"),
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
			UiTypography.resolve(&"caption"),
			"the empty-state note ignored display density at %s" % profile["name"])
		assert_eq(list.rule.position, Vector2(12.0, 4.0),
			"the divider is not panel-local at %s" % profile["name"])
		assert_almost_eq(list.rule.size.x, list.skin.size.x - 24.0, 0.01,
			"the divider lost its panel inset at %s" % profile["name"])


func test_compact_rows_keep_symmetric_baseline_inset_at_every_density() -> void:
	for profile in PROFILES:
		_sync(profile)
		for role in [&"caption", &"meta", &"body", &"label", &"section"]:
			var font := UiTypography.font(role)
			var box := ChromeRhythm.box_h(font, role)
			for row_h in [box * 0.25, box * 0.5, box]:
				var base: float = ChromeRhythm.row_baseline(float(row_h), font, role)
				var above: float = base - ChromeRhythm.ascent(font, role)
				var below: float = float(row_h) - (base + ChromeRhythm.descent(font, role))
				assert_almost_eq(above, below, 0.01,
					"a compact row baseline pinned ink to one edge at %s" % profile["name"])
			var fitted: float = box + ChromeRhythm.INSET_Y * 2.0
			var fitted_base: float = ChromeRhythm.row_baseline(fitted, font, role)
			var fitted_above: float = fitted_base - ChromeRhythm.ascent(font, role)
			var fitted_below: float = fitted - (fitted_base \
				+ ChromeRhythm.descent(font, role))
			assert_almost_eq(fitted_above, ChromeRhythm.INSET_Y, 0.01,
				"a fitted row lost its top inset at %s" % profile["name"])
			assert_almost_eq(fitted_below, ChromeRhythm.INSET_Y, 0.01,
				"a fitted row lost its bottom inset at %s" % profile["name"])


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
			UiTypography.resolve(12),
			"the market field ignored display density at %s" % profile["name"])
		assert_almost_eq(_baseline(value, UiTheme.bold(), 12),
			ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), 12), 0.01,
			"the market field left the row baseline at %s" % profile["name"])
		var outcome := MarketBoardOutcome.make_outcome(focus, 0)
		var card := Rect2(10.0, 80.0, 300.0, 72.0)
		MarketBoardOutcome.outcome_at(outcome, card,
			{"sold": false, "body": "NO BIDS"})
		var body := outcome.get_node("Body") as Label
		assert_true(body.visible,
			"the fallback outcome body hid at %s" % profile["name"])
		assert_eq(body.get_theme_font_size("font_size"),
			UiTypography.resolve(12),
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
				UiTypography.resolve(StartBoard.FIELD_SIZE),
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
					UiTypography.resolve(CupDrawBoard.CHIP_SIZE),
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
					UiTypography.resolve(CupDrawBoard.NAME_SIZE),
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
			UiTypography.resolve(CupDrawBoard.NOTE_SIZE),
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
				UiTypography.resolve(EuropeDrawBoard.NOTE_SIZE),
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
					UiTypography.resolve(EuropeDrawBoard.ROW_SIZE),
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
				UiTypography.resolve(EuropeChromeParts.TABLE_ROW_SIZE),
				"the Europe row position ignored display density at %s" % profile["name"])
			assert_almost_eq(_baseline(pos, UiTheme.medium(),
				EuropeChromeParts.TABLE_ROW_SIZE),
				ChromeRhythm.row_baseline(height, UiTheme.medium(),
					EuropeChromeParts.TABLE_ROW_SIZE), 0.01,
				"the Europe row position left its baseline at %s" % profile["name"])
			assert_eq(club.get_theme_font_size("font_size"),
				UiTypography.resolve(EuropeChromeParts.TABLE_NAME_SIZE),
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
		var tag := str(profile["name"])
		var touch := bool(profile["touch"])
		var rows := InterestRows.new()
		var row_h: float = 48.0 if touch else 34.0
		var club := {"name": "Manchester United", "abbr": "MUN",
			"color": UiTheme.color(&"gold")}
		var result_rect := Rect2(10.0, 20.0, 520.0, row_h)
		rows.result_at(focus, 0, result_rect, club)
		var result := rows.controls("result")[0] as Panel
		var name := result.get_node("Name") as Label
		var add_door := result.get_node("Door") as Label
		var result_pair := UiTypography.pair(InterestRows.RESULT_NAME_SIZE,
			InterestRows.RESULT_DOOR_SIZE)
		var result_name_font := UiTypography.font(InterestRows.RESULT_NAME_SIZE)
		var result_door_font := UiTypography.font(InterestRows.RESULT_DOOR_SIZE)
		var result_name_px: int = result_pair.x
		var result_door_px: int = result_pair.y
		assert_eq(name.get_theme_font_size("font_size"), result_name_px,
			"a ToI result name ignored display density at %s" % tag)
		assert_almost_eq(_baseline(name, result_name_font, result_name_px),
			ChromeRhythm.row_baseline(row_h, result_name_font,
				result_name_px), 0.01,
			"a ToI result name left its baseline at %s" % tag)
		assert_eq(add_door.get_theme_font_size("font_size"), result_door_px,
			"a ToI ADD door ignored display density at %s" % tag)
		assert_almost_eq(_baseline(add_door, result_door_font, result_door_px),
			ChromeRhythm.row_baseline(row_h, result_door_font,
				result_door_px), 0.01,
			"a ToI ADD door left its baseline at %s" % tag)
		rows.player_result_at(focus, 0, result_rect,
			{"name": "Alpha", "pos": "ST", "ovr": 80})
		var player_result := rows.controls("result")[0] as Panel
		var player_name := player_result.get_node("Name") as Label
		var player_door := player_result.get_node("Door") as Label
		assert_almost_eq(_baseline(player_name, result_name_font, result_name_px),
			ChromeRhythm.row_baseline(row_h, result_name_font,
				result_name_px), 0.01,
			"a ToI player result name left its baseline at %s" % tag)
		assert_almost_eq(_baseline(player_door, result_door_font, result_door_px),
			ChromeRhythm.row_baseline(row_h, result_door_font,
				result_door_px), 0.01,
			"a ToI player ADD door left its baseline at %s" % tag)

		var club_sizes := InterestRows.club_sizes()
		var club_h: float = InterestRows.club_height(48.0 if touch else LeagueExtra.ROW_H)
		var club_rect := Rect2(10.0, 70.0, 520.0, club_h)
		var reserve := LeaguePlaceSheet.ROW_RESERVE
		rows.club_at(focus, 0, club_rect, {
			"name": "Wolverhampton Wanderers Athletic Club",
			"abbr": "WOLVERHAMPTON ATHLETIC", "color": UiTheme.color(&"gold")}, reserve)
		var shortlist := rows.controls("club")[0] as Panel
		var shortlist_name := shortlist.get_node("Name") as Label
		var shortlist_abbr := shortlist.get_node("Abbr") as Label
		assert_eq(shortlist_name.get_theme_font_size("font_size"), club_sizes.x,
			"a ToI shortlist name did not take the primary pair size at %s" % tag)
		assert_eq(shortlist_abbr.get_theme_font_size("font_size"), club_sizes.y,
			"a ToI shortlist abbr did not take the secondary pair size at %s" % tag)
		var club_name_font := UiTypography.font(InterestRows.CLUB_NAME_SIZE)
		var club_abbr_font := UiTypography.font(InterestRows.CLUB_ABBR_SIZE)
		var club_bases: Array = ChromeRhythm.stack_baselines(club_rect.size.y,
			ChromeRhythm.ROW_PAD, club_name_font, club_sizes.x, club_sizes.y,
			ChromeRhythm.CLEAR)
		assert_almost_eq(_baseline(shortlist_name, club_name_font, club_sizes.x),
			float(club_bases[0]), 0.01,
			"a ToI shortlist name left its top stack baseline at %s" % tag)
		assert_almost_eq(_baseline(shortlist_abbr, club_abbr_font, club_sizes.y),
			float(club_bases[1]), 0.01,
			"a ToI shortlist abbr left its bottom stack baseline at %s" % tag)
		var name_box := _glyph_box(shortlist_name, club_name_font, club_sizes.x)
		var abbr_box := _glyph_box(shortlist_abbr, club_abbr_font, club_sizes.y)
		assert_false(name_box.intersects(abbr_box),
			"a ToI shortlist name collided with its abbreviation at %s" % tag)
		assert_gte(abbr_box.position.y - name_box.end.y, 8.0 - 0.01,
			"a ToI shortlist stack kept under 8 units clear at %s" % tag)
		assert_gte(name_box.position.y, 4.0 - 0.01,
			"a ToI shortlist name clipped the top border at %s" % tag)
		assert_lte(abbr_box.end.y, club_rect.size.y - 4.0 + 0.01,
			"a ToI shortlist abbr clipped the bottom border at %s" % tag)
		assert_lte(name_box.end.x, club_rect.size.x - reserve + 0.01,
			"a ToI shortlist name ran past its right-hand reserve at %s" % tag)
		assert_lte(abbr_box.end.x, club_rect.size.x - reserve + 0.01,
			"a ToI shortlist abbr ran past its right-hand reserve at %s" % tag)
		var remove_rect := Rect2(440.0, 70.0, 88.0, 26.0 if not touch else 44.0)
		rows.remove_at(focus, 0, remove_rect)
		var remove := rows.controls("remove")[0] as Panel
		var remove_label := remove.get_node("Text") as Label
		assert_eq(remove_label.vertical_alignment, VERTICAL_ALIGNMENT_CENTER,
			"the REMOVE label is not vertically centred at %s" % tag)
		assert_eq(remove_label.position, Vector2.ZERO,
			"the REMOVE label left its panel origin at %s" % tag)
		assert_eq(remove_label.size, remove_rect.size,
			"the REMOVE label does not span its door at %s" % tag)
		assert_eq(remove_label.get_theme_font_size("font_size"),
			UiTypography.size(InterestRows.REMOVE_SIZE),
			"the REMOVE label ignored display density at %s" % tag)

		var player_sizes := InterestRows.player_sizes()
		var player_h: float = _tap_h(InterestRows.player_height(62.0), touch)
		var player_rect := Rect2(10.0, 130.0, 520.0, player_h)
		rows.player_at(focus, 0, player_rect,
			{"name": "Bukayo Saka Alexander Henry", "pos": "RW", "ovr": 88,
				"status": "IN DEMAND · 3 BIDS",
				"club": "Manchester United Football Club", "next": "v MCI · 12/AUG"})
		var player_panel := rows.controls("player")[0] as Panel
		var p_name := player_panel.get_node("Name") as Label
		var p_meta := player_panel.get_node("Meta") as Label
		var status := player_panel.get_node("Status") as Label
		assert_eq(p_name.get_theme_font_size("font_size"), player_sizes.x,
			"a ToI player name did not take the primary pair size at %s" % tag)
		assert_eq(p_meta.get_theme_font_size("font_size"), player_sizes.y,
			"a ToI player meta did not take the secondary pair size at %s" % tag)
		assert_eq(status.get_theme_font_size("font_size"), player_sizes.y,
			"a ToI player status did not take the secondary pair size at %s" % tag)
		var player_name_font := UiTypography.font(InterestRows.PLAYER_NAME_SIZE)
		var player_meta_font := UiTypography.font(InterestRows.PLAYER_META_SIZE)
		var status_font := UiTypography.font(InterestRows.PLAYER_STATUS_SIZE)
		var status_px := UiTypography.size(InterestRows.PLAYER_STATUS_SIZE)
		var p_bases: Array = ChromeRhythm.stack_baselines(player_rect.size.y,
			ChromeRhythm.ROW_PAD, player_name_font, player_sizes.x, player_sizes.y,
			ChromeRhythm.CLEAR)
		assert_almost_eq(_baseline(p_name, player_name_font, player_sizes.x),
			float(p_bases[0]), 0.01,
			"a ToI player name left its top stack baseline at %s" % tag)
		assert_almost_eq(_baseline(p_meta, player_meta_font, player_sizes.y),
			float(p_bases[1]), 0.01,
			"a ToI player meta left its bottom stack baseline at %s" % tag)
		assert_almost_eq(_baseline(status, status_font, status_px),
			float(p_bases[0]), 0.01,
			"a ToI player status left its top stack baseline at %s" % tag)
		var p_name_box := _glyph_box(p_name, player_name_font, player_sizes.x)
		var p_meta_box := _glyph_box(p_meta, player_meta_font, player_sizes.y)
		var p_status_box := _glyph_box(status, status_font, status_px)
		assert_false(p_name_box.intersects(p_meta_box),
			"a ToI player name collided with its meta line at %s" % tag)
		assert_gte(p_meta_box.position.y - p_name_box.end.y, 8.0 - 0.01,
			"a ToI player stack kept under 8 units clear at %s" % tag)
		assert_gte(p_name_box.position.y, 4.0 - 0.01,
			"a ToI player name clipped the top border at %s" % tag)
		assert_lte(p_meta_box.end.y, player_rect.size.y - 4.0 + 0.01,
			"a ToI player meta clipped the bottom border at %s" % tag)
		assert_lte(p_status_box.end.x, player_rect.size.x - 100.0 + 0.01,
			"a ToI player status ran past its right edge at %s" % tag)
		assert_lte(p_name_box.end.x, p_status_box.position.x - 8.0 + 0.01,
			"a ToI player name ran into its status at %s" % tag)
		assert_lte(p_meta_box.end.x, player_rect.size.x - 104.0 + 0.01,
			"a ToI player meta ran into REMOVE at %s" % tag)

		rows.player_at(focus, 1, player_rect,
			{"name": "Bukayo Saka Alexander Henry", "pos": "RW", "ovr": 88,
				"status": "", "club": "Manchester United Football Club",
				"next": "v MCI · 12/AUG"})
		var bare_panel := rows.controls("player")[1] as Panel
		var bare_name := bare_panel.get_node("Name") as Label
		var bare_box := _glyph_box(bare_name, player_name_font, player_sizes.x)
		assert_lte(bare_box.end.x, player_rect.size.x - 104.0 + 0.01,
			"a statusless ToI player name ran into REMOVE at %s" % tag)


func test_long_interest_text_shortens_before_its_right_hand_reserve() -> void:
	for profile in PROFILES:
		_sync(profile)
		var tag := str(profile["name"])
		var touch := bool(profile["touch"])
		var rows := InterestRows.new()
		var club_rect := Rect2(0.0, 0.0, 260.0,
			InterestRows.club_height(48.0 if touch else 34.0))
		rows.club_at(focus, 0, club_rect, {
			"name": "Wolverhampton Wanderers Athletic Club of the Midlands",
			"abbr": "WOLVERHAMPTON WANDERERS ATHLETIC CLUB",
			"color": UiTheme.color(&"gold")}, 112.0)
		var club_panel := rows.controls("club")[0] as Panel
		assert_true((club_panel.get_node("Name") as Label).text.ends_with("…"),
			"a long interest club name was not shortened at %s" % tag)
		assert_true((club_panel.get_node("Abbr") as Label).text.ends_with("…"),
			"a long interest club abbreviation was not shortened at %s" % tag)
		var player_rect := Rect2(0.0, 0.0, 260.0,
			_tap_h(InterestRows.player_height(62.0), touch))
		rows.player_at(focus, 0, player_rect, {
			"name": "Bukayo Saka Alexander Henry Junior Okafor", "pos": "RW", "ovr": 88,
			"status": "IN STAR",
			"club": "Manchester United Football Club of the North",
			"next": "v MCI · 12/AUG"})
		var player_panel := rows.controls("player")[0] as Panel
		assert_true((player_panel.get_node("Name") as Label).text.ends_with("…"),
			"a long interest player name was not shortened at %s" % tag)
		assert_true((player_panel.get_node("Meta") as Label).text.ends_with("…"),
			"a long interest player meta line was not shortened at %s" % tag)


func test_a_pooled_interest_caption_and_note_follow_a_density_change() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	var host := Control.new()
	host.theme = UiTheme.theme()
	add_child(host)
	var board := InterestBoard.new()
	host.add_child(board)
	board.size = Vector2(1600.0, 900.0)
	var first := [
		{"id": "", "kind": "caption", "label": "YOUR CLUBS",
			"rect": Rect2(24.0, 40.0, 400.0, InterestBoard.caption_h())},
		{"id": "", "kind": "note", "label": "No teams yet — search above.",
			"rect": Rect2(24.0, 68.0, 400.0, InterestBoard.note_h())},
	]
	board.settle(first, false)
	var caption := board._captions[0] as Label
	var note := board._notes[0] as Label
	var cap_role := InterestBoard.CAPTION_SIZE
	var note_role := InterestBoard.NOTE_SIZE
	var cap_font := UiTypography.font(cap_role)
	var note_font := UiTypography.font(note_role)
	assert_eq(caption.get_theme_font_size("font_size"),
		UiTypography.size(cap_role),
		"a caption ignored display density")
	assert_eq(note.get_theme_font_size("font_size"),
		UiTypography.size(note_role),
		"a note ignored display density")
	var cap_rect: Rect2 = first[0]["rect"]
	var note_rect: Rect2 = first[1]["rect"]
	assert_almost_eq(_label_baseline(caption), cap_rect.position.y
		+ ChromeRhythm.row_baseline(cap_rect.size.y, cap_font, cap_role), 0.01,
		"a caption left its band baseline")
	assert_almost_eq(_label_baseline(note), note_rect.position.y
		+ ChromeRhythm.row_baseline(note_rect.size.y, note_font, note_role), 0.01,
		"a note left its band baseline")
	var low_baseline := _label_baseline(caption)
	ChromeDensity.sync(ChromeDensity.BASE, null, 2.0)
	var tall := [
		{"id": "", "kind": "caption", "label": "YOUR CLUBS",
			"rect": Rect2(24.0, 40.0, 400.0, InterestBoard.caption_h())},
		{"id": "", "kind": "note", "label": "No teams yet — search above.",
			"rect": Rect2(24.0, 90.0, 400.0, InterestBoard.note_h())},
	]
	assert_gt(float(tall[0]["rect"].size.y), cap_rect.size.y,
		"a caption band did not grow with the readable floor")
	assert_gt(float(tall[1]["rect"].size.y), note_rect.size.y,
		"a note band did not grow with the readable floor")
	board.settle(tall, false)
	assert_eq(caption.get_theme_font_size("font_size"),
		UiTypography.size(cap_role),
		"a pooled caption kept the old font size")
	assert_eq(note.get_theme_font_size("font_size"),
		UiTypography.size(note_role),
		"a pooled note kept the old font size")
	var tall_cap: Rect2 = tall[0]["rect"]
	var tall_note: Rect2 = tall[1]["rect"]
	assert_almost_eq(_label_baseline(caption), tall_cap.position.y
		+ ChromeRhythm.row_baseline(tall_cap.size.y, cap_font, cap_role), 0.01,
		"a pooled caption kept the old baseline")
	assert_almost_eq(_label_baseline(note), tall_note.position.y
		+ ChromeRhythm.row_baseline(tall_note.size.y, note_font, note_role), 0.01,
		"a pooled note kept the old baseline")
	assert_gt(_label_baseline(caption), low_baseline,
		"the caption baseline did not follow density")
	var cap_box := _glyph_box(caption, cap_font, UiTypography.size(cap_role))
	assert_gte(cap_box.position.y, tall_cap.position.y + 4.0 - 0.01,
		"a caption clipped its band top")
	assert_lte(cap_box.end.y, tall_cap.end.y - 4.0 + 0.01,
		"a caption clipped its band bottom")
	host.queue_free()
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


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
				LeagueCalendarBoard.DAY_SIZE), 0.01,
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
			UiTypography.size(LeagueCalendarBoard.HEAD_SIZE),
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
		for size in [0, UiTypography.size(ChipPill.READ_SIZE)]:
			var rect := Rect2(24.0, 100.0, 170.0, 44.0)
			strip.settle([{"kind": "chip", "label": "SUGGEST WATCHES", "rect": rect,
				"text_size": size}])
			var label := (strip._suggests[0] as Panel).get_node("Text") as Label
			var design: int = 10 if size <= 0 else size
			assert_eq(label.get_theme_font_size("font_size"),
				UiTypography.resolve(design),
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


func _glyph_box(label: Label, font: Font, size: Variant) -> Rect2:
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
			UiTypography.resolve(StartSaveRows.SAVE_NAME_SIZE),
			"the save name ignored display density at %s" % tag)
		assert_eq(line_label.get_theme_font_size("font_size"),
			UiTypography.resolve(StartSaveRows.SAVE_LINE_SIZE),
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
			var size: Variant = entry[2]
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
			UiTypography.resolve(StartSaveRows.FIELD_SIZE),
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
	assert_almost_eq(row.size.y, 46.0, 0.01, "the desktop save row lost its normal-density pitch")
	assert_eq((row.get_node("Name") as Label).get_theme_font_size("font_size"), 15,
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
				"touch": not _two_pane(vp), "vp": vp}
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
			if _two_pane(vp):
				assert_almost_eq(header_rect.position.y, seller_rect.position.y, 0.01,
					"the live-bids header left the seller top at %s" % profile["name"])
			else:
				assert_almost_eq(header_rect.position.y, seller_rect.end.y + 10.0, 0.01,
					"the bid column lost its 10-unit gap at %s" % profile["name"])
			var bubble_extra := MarketBoardLayout.card_extra(
				str(bubble.get("rationale", "")), bubble_rect.size.x,
				bool(bubble.get("pickable", false)), str(bubble.get("note", "")))
			assert_almost_eq(bubble_rect.size.y,
				MarketBoardLayout.card_height(LeagueWarSheet.BUBBLE_H,
					bool(profile["touch"]), bubble_extra),
				0.01, "the bid card height ignored the readable floor at %s" % profile["name"])
			var bands := [
				{"item": header_item,
					"label": _board_label(board, "LIVE BIDS · 1 LIVE — SOLE BIDDER"),
					"font": UiTypography.font(&"caption"), "name": "LIVE BIDS header",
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
					UiTypography.resolve(&"caption"),
					"a caption ignored the readable floor at %s" % profile["name"])
				var band_rect: Rect2 = band_item["rect"]
				var glyph := _glyph_box(band_label, font, &"caption")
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
					[panel.get_node("Name") as Label, MarketBoardLayout.NAME_SIZE],
					[panel.get_node("Value") as Label, MarketBoardLayout.VALUE_SIZE],
					[panel.get_node("Note") as Label, MarketBoardLayout.NOTE_SIZE],
				]
				for spec in specs:
					var callout: Label = spec[0]
					var size: Variant = spec[1]
					if not callout.visible:
						continue
					assert_eq(callout.get_theme_font_size("font_size"),
						UiTypography.resolve(size),
						"a card label ignored the readable floor at %s" % profile["name"])
					var font: Font = UiTypography.font(StringName(size))
					var box := _glyph_box(callout, font, size)
					var wrapped := callout.autowrap_mode != TextServer.AUTOWRAP_OFF
					var box_w := callout.size.x if wrapped else box.size.x
					var box_h := box.size.y
					if wrapped:
						box_h = float(WikiWrap.lines(font, callout.text,
							UiTypography.size(StringName(size)), callout.size.x)) \
							* ChromeRhythm.box_h(font, StringName(size))
					assert_gte(box.position.x, -0.01,
						"a card label started outside its card at %s" % profile["name"])
					assert_lte(box.position.x + box_w, panel.size.x + 0.01,
						"a card label ran past its card at %s" % profile["name"])
					assert_gte(box.position.y, -0.01,
						"a card label rose above its card at %s" % profile["name"])
					assert_lte(box.position.y + box_h, panel.size.y + 0.01,
						"a card label crossed its card border at %s" % profile["name"])
			assert_gte(cards, 2, "the sheet lost its seller or bid card at %s" % profile["name"])
			board.queue_free()


func test_market_captions_align_opt_in_and_headers_stay_at_the_lane_edge_after_relayout() -> void:
	for profile in PROFILES:
		_sync(profile)
		var caption_role := &"caption"
		var caption_font: Font = UiTypography.font(caption_role)
		var band_h: float = ChromeRhythm.pitch(18.0, caption_font, caption_role)
		var rect := Rect2(40.0, 20.0, 300.0, band_h)
		var left_label := WikiText.new_label(caption_role, true, UiTheme.color(&"dim"))
		focus.add_child(left_label)
		MarketBoardChrome.text_at(left_label, rect, "caption",
			{"label": "LIVE BIDS · 2 LIVE"}, caption_role)
		assert_almost_eq(left_label.position.x, rect.position.x, 0.01,
			"the default caption moved off its left edge at %s" % profile["name"])
		var left_box := _glyph_box(left_label, caption_font, caption_role)
		assert_gte(left_box.position.y, rect.position.y - 0.01,
			"a default caption rose above its band at %s" % profile["name"])
		assert_lte(left_box.end.y, rect.end.y + 0.01,
			"a default caption crossed its band bottom at %s" % profile["name"])
		var right_label := WikiText.new_label(caption_role, true, UiTheme.color(&"dim"))
		focus.add_child(right_label)
		MarketBoardChrome.text_at(right_label, rect, "caption",
			{"label": "LIVE BIDS · 2 LIVE", "align": "right"}, caption_role)
		var width: float = ChromeRhythm.width(caption_font, "LIVE BIDS · 2 LIVE", caption_role)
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
		if _two_pane(vp):
			lane_x = _bid_lane_x(vp)
		assert_almost_eq(header_label.position.x, lane_x, 0.01,
			"the relaid live-bids header left the bid lane edge at %s" % str(config[0]))
		assert_eq(header_label.get_theme_font_size("font_size"),
			UiTypography.resolve(10),
			"the relaid header ignored the readable floor at %s" % str(config[0]))
	board.queue_free()


func test_wrapped_notes_measure_and_toggle_autowrap_at_every_density() -> void:
	var text := "Seller pricing: Prized homegrown prospect · Key first-XI player · "
	text += "Wealthy seller — no pressure to sell · Direct domestic rival premium."
	for profile in PROFILES:
		_sync(profile)
		var tag := str(profile["name"])
		var lane := SheetLane.new(Vector2(360, 640), 0.0, 20.0, 6.0)
		var items: Array = []
		var box := lane.wrapped_note(items, text, 22.0, 8.0)
		assert_eq(items.size(), 1, "the wrapped note was not appended at %s" % tag)
		var item: Dictionary = items[0]
		assert_true(bool(item.get("wrap", false)),
			"the wrapped note item did not set wrap at %s" % tag)
		var font: Font = UiTypography.font(&"caption")
		var px := UiTypography.size(&"caption")
		var count := WikiWrap.lines(font, text, px, maxf(lane.width(), 1.0))
		assert_gt(count, 1, "the long note did not wrap in a narrow lane at %s" % tag)
		var expected_h := SheetLane.line_h(22.0, 8.0, font, px) \
			+ float(count - 1) * ChromeRhythm.box_h(font, px)
		assert_almost_eq(box.size.y, expected_h, 0.01,
			"the wrapped note height drifted at %s" % tag)
		assert_gt(box.size.y, SheetLane.NOTE_H,
			"the wrapped note stayed single-line at %s" % tag)
		var label := WikiText.new_label(&"caption", false, UiTheme.color(&"dim"))
		focus.add_child(label)
		var rect := Rect2(24.0, 40.0, box.size.x, box.size.y)
		MarketBoardChrome.text_at(label, rect, "note",
			{"label": text, "wrap": true}, &"caption")
		assert_eq(label.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART,
			"the wrapped label lost AUTOWRAP_WORD_SMART at %s" % tag)
		assert_eq(label.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING,
			"the wrapped label trimmed its overrun at %s" % tag)
		assert_false(label.clip_text, "the wrapped label stayed clipped at %s" % tag)
		assert_eq(label.vertical_alignment, VERTICAL_ALIGNMENT_TOP,
			"the wrapped label is not top-aligned at %s" % tag)
		assert_almost_eq(label.position.x, rect.position.x, 0.01,
			"the wrapped label left its left edge at %s" % tag)
		assert_almost_eq(label.position.y, rect.position.y, 0.01,
			"the wrapped label left its top edge at %s" % tag)
		assert_almost_eq(label.size.x, rect.size.x, 0.01,
			"the wrapped label did not claim the full width at %s" % tag)
		assert_almost_eq(label.size.y, rect.size.y, 0.01,
			"the wrapped label did not claim the full height at %s" % tag)
		MarketBoardChrome.text_at(label, rect, "note",
			{"label": "SELLER · ASK"}, &"caption")
		assert_eq(label.autowrap_mode, TextServer.AUTOWRAP_OFF,
			"a reused label kept autowrap at %s" % tag)
		assert_true(label.clip_text, "a reused label stayed unclipped at %s" % tag)


func test_seller_card_seller_reasons_fit_without_clipping_at_every_density() -> void:
	var reasons := "Prized homegrown prospect · Key first-XI player · "
	reasons += "Wealthy seller — no pressure to sell"
	for profile in PROFILES:
		_sync(profile)
		var vp: Vector2 = profile["vp"]
		var touch := bool(profile["touch"])
		var tag := str(profile["name"])
		var view := _war_floor_view()
		view["touch"] = touch
		view["seller_reasons"] = reasons
		var sheet := LeagueWarSheet.new()
		var board: Control = sheet.body_board()
		focus.add_child(board)
		var items: Array = sheet.layout(vp, view)
		sheet.settle(items, vp)
		var seller := _war_item(items, "seller", "")
		assert_false(seller.is_empty(), "the seller card vanished at %s" % tag)
		if seller.is_empty():
			board.queue_free()
			continue
		var seller_rect: Rect2 = seller["rect"]
		var extra: float = MarketBoardLayout.card_extra(reasons, seller_rect.size.x, false)
		assert_gt(extra, 0.0, "the seller reasons measured no extra height at %s" % tag)
		assert_almost_eq(seller_rect.size.y,
			MarketBoardLayout.card_height(LeagueWarSheet.SELLER_H, touch, extra), 0.01,
			"the seller card height drifted at %s" % tag)
		assert_gt(seller_rect.size.y,
			MarketBoardLayout.card_height(LeagueWarSheet.SELLER_H, touch),
			"the seller card did not grow for its reasons at %s" % tag)
		var panel: Panel = null
		for child in board.get_children():
			if not (child is Panel) or not (child as Control).visible:
				continue
			var candidate := child as Panel
			if not candidate.has_node("Note") or not candidate.has_node("Rationale"):
				continue
			if (candidate.get_node("Note") as Label).text == "SELLER · ASK":
				panel = candidate
				break
		assert_not_null(panel, "the seller card did not paint at %s" % tag)
		if panel == null:
			board.queue_free()
			continue
		assert_almost_eq(panel.size.y, seller_rect.size.y, 0.01,
			"the painted seller panel height drifted at %s" % tag)
		var rationale := panel.get_node("Rationale") as Label
		assert_true(rationale.visible, "the seller rationale is hidden at %s" % tag)
		assert_eq(rationale.text, reasons, "the seller rationale text drifted at %s" % tag)
		assert_eq(rationale.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART,
			"the seller rationale lost autowrap at %s" % tag)
		assert_false(rationale.clip_text,
			"the seller rationale stayed clipped at %s" % tag)
		var font: Font = UiTypography.font(MarketBoardLayout.NOTE_SIZE)
		var role := MarketBoardLayout.NOTE_SIZE
		var room: float = maxf(panel.size.x - MarketBoardLayout.PAD_X * 2.0, 1.0)
		var count := WikiWrap.lines(font, reasons, UiTypography.resolve(role), room)
		var band := float(count) * ChromeRhythm.box_h(font, role)
		assert_gte(rationale.size.y + 0.01, band,
			"the seller rationale band cannot fit %d wrapped lines at %s" % [count, tag])
		assert_gte(rationale.position.y, -0.01,
			"the seller rationale rose above its card at %s" % tag)
		assert_lte(rationale.position.y + rationale.size.y, panel.size.y + 0.01,
			"the seller rationale crossed its card bottom at %s" % tag)
		assert_gte(rationale.position.x, -0.01,
			"the seller rationale started outside its card at %s" % tag)
		assert_lte(rationale.position.x + rationale.size.x, panel.size.x + 0.01,
			"the seller rationale crossed its card right edge at %s" % tag)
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


func _check_box(label: Label, font: Font, size: Variant, rect: Rect2, tag: String,
		what: String) -> void:
	var box := _glyph_box(label, font, size)
	assert_gte(box.position.y, rect.position.y - 0.01,
		"%s clips the top at %s" % [what, tag])
	assert_lte(box.end.y, rect.end.y + 0.01,
		"%s clips the bottom at %s" % [what, tag])
	assert_gte(box.position.x, rect.position.x - 0.01,
		"%s clips the left at %s" % [what, tag])
	assert_lte(box.end.x, rect.end.x + 0.01,
		"%s clips the right at %s" % [what, tag])


func test_market_card_geometry_helpers_track_density_and_touch() -> void:
	var cases := [
		{"density": 1.0, "touch": false, "seller": 74.0, "bid": 56.0, "route": 34.0,
			"metrics": 32.0, "package": 103.0, "deal": 103.0},
		{"density": 2.0, "touch": false, "seller": 74.0, "bid": 64.0, "route": 34.0,
			"metrics": 42.0, "package": 124.0, "deal": 124.0},
		{"density": 2.5, "touch": false, "seller": 74.0, "bid": 72.0, "route": 34.0,
			"metrics": 50.0, "package": 136.0, "deal": 136.0},
		{"density": 1.0, "touch": true, "seller": 74.0, "bid": 56.0, "route": 44.0,
			"metrics": 44.0, "package": 103.0, "deal": 103.0},
		{"density": 2.0, "touch": true, "seller": 74.0, "bid": 64.0, "route": 44.0,
			"metrics": 44.0, "package": 124.0, "deal": 124.0},
	]
	for entry in cases:
		ChromeDensity.sync(ChromeDensity.BASE, null, float(entry["density"]))
		var touch := bool(entry["touch"])
		var tag := "density %.1f touch %s" % [float(entry["density"]), str(touch)]
		assert_almost_eq(MarketBoardLayout.card_height(74.0, touch), float(entry["seller"]),
			0.01, "the seller card height at %s" % tag)
		assert_almost_eq(MarketBoardLayout.card_height(56.0, touch), float(entry["bid"]),
			0.01, "the bid bubble height at %s" % tag)
		assert_almost_eq(MarketBoardLayout.outcome_route_h(touch), float(entry["route"]),
			0.01, "the outcome route height at %s" % tag)
		assert_almost_eq(MarketBoardLayout.outcome_metrics_h(touch), float(entry["metrics"]),
			0.01, "the outcome metrics height at %s" % tag)
		assert_almost_eq(MarketBoardLayout.package_height(), float(entry["package"]), 0.01,
			"the package height at %s" % tag)
		assert_almost_eq(MarketBoardLayout.deal_card_height(touch), float(entry["deal"]), 0.01,
			"the deal card height at %s" % tag)
		var deal_h := 44.0
		var sold_h: float = MarketBoardLayout.outcome_height(true, touch, deal_h)
		assert_almost_eq(sold_h, float(entry["route"]) + float(entry["metrics"]) + 12.0 + 2.0
			+ 14.0 + 8.0 + deal_h, 0.01, "the sold outcome height at %s" % tag)
		assert_almost_eq(MarketBoardLayout.outcome_height(false, touch, deal_h),
			sold_h - 8.0 - deal_h, 0.01, "the open outcome height at %s" % tag)


func test_market_cards_scale_type_fit_names_and_contain_flags() -> void:
	var flag := EntityLabel.flag("ENG")
	assert_not_null(flag, "ENG lost its flag")
	var long_name := "A Very Long Club Name That Keeps Going ".repeat(4)
	for profile in PROFILES:
		_sync(profile)
		var touch := bool(profile["touch"])
		var tag := str(profile["name"])
		for spec in [{"kind": "seller", "floor": 74.0, "lead": false},
				{"kind": "bubble", "floor": 56.0, "lead": true}]:
			var kind := str(spec["kind"])
			var height: float = MarketBoardLayout.card_height(float(spec["floor"]), touch)
			var rect := Rect2(24.0, 90.0, 380.0, height)
			var card := MarketBoardChrome.make_card(focus, 0)
			MarketBoardChrome.card_at(card, rect, {"name": long_name, "value": "£123.4M",
				"note": "LEAD · +£1.4M (+6%) · SELECTED", "flag": flag,
				"lead": bool(spec["lead"]), "selected": true, "live": true})
			var name_font: Font = UiTypography.font(MarketBoardLayout.NAME_SIZE)
			var value_font: Font = UiTypography.font(MarketBoardLayout.VALUE_SIZE)
			var note_font: Font = UiTypography.font(MarketBoardLayout.NOTE_SIZE)
			var name := card["name"] as Label
			var value := card["value"] as Label
			var note := card["note"] as Label
			var icon := card["icon"] as TextureRect
			assert_eq(name.get_theme_font_size("font_size"),
				UiTypography.resolve(MarketBoardLayout.NAME_SIZE),
				"the %s name ignored density at %s" % [kind, tag])
			assert_eq(value.get_theme_font_size("font_size"),
				UiTypography.resolve(MarketBoardLayout.VALUE_SIZE),
				"the %s value ignored density at %s" % [kind, tag])
			assert_eq(note.get_theme_font_size("font_size"),
				UiTypography.resolve(MarketBoardLayout.NOTE_SIZE),
				"the %s note ignored density at %s" % [kind, tag])
			var bases: Array = ChromeRhythm.stack_baselines(rect.size.y, MarketBoardLayout.PAD_Y,
				name_font, MarketBoardLayout.NAME_SIZE, MarketBoardLayout.NOTE_SIZE)
			assert_almost_eq(_baseline(name, name_font, MarketBoardLayout.NAME_SIZE),
				float(bases[0]), 0.01,
				"the %s name left its stacked baseline at %s" % [kind, tag])
			assert_almost_eq(_baseline(value, value_font, MarketBoardLayout.VALUE_SIZE),
				float(bases[0]), 0.01,
				"the %s value left the name baseline at %s" % [kind, tag])
			assert_almost_eq(_baseline(note, note_font, MarketBoardLayout.NOTE_SIZE),
				float(bases[1]), 0.01,
				"the %s note left its stacked baseline at %s" % [kind, tag])
			assert_true(name.text.ends_with(ChromeRhythm.ELLIPSIS),
				"the long %s name did not ellipsize at %s" % [kind, tag])
			_check_box(name, name_font, MarketBoardLayout.NAME_SIZE, Rect2(Vector2.ZERO, rect.size),
				tag, "%s name" % kind)
			_check_box(value, value_font, MarketBoardLayout.VALUE_SIZE,
				Rect2(Vector2.ZERO, rect.size), tag, "%s value" % kind)
			_check_box(note, note_font, MarketBoardLayout.NOTE_SIZE, Rect2(Vector2.ZERO, rect.size),
				tag, "%s note" % kind)
			var name_box := _glyph_box(name, name_font, MarketBoardLayout.NAME_SIZE)
			var value_box := _glyph_box(value, value_font, MarketBoardLayout.VALUE_SIZE)
			assert_lte(name_box.end.x, value_box.position.x - MarketBoardLayout.FEE_GAP + 0.01,
				"the %s name ran under the fee at %s" % [kind, tag])
			assert_almost_eq(value_box.end.x, rect.size.x - MarketBoardLayout.PAD_X, 0.01,
				"the %s fee left the card right padding at %s" % [kind, tag])
			assert_true(icon.visible, "the %s lost its club flag at %s" % [kind, tag])
			assert_almost_eq(icon.position.x, MarketBoardLayout.PAD_X, 0.01,
				"the %s flag left the card left padding at %s" % [kind, tag])
			assert_almost_eq(icon.size.y, minf(float(UiTypography.resolve(
				MarketBoardLayout.NAME_SIZE)), MarketBoardLayout.FLAG_CAP), 0.01,
				"the %s flag ignored the name size at %s" % [kind, tag])
			var name_top: float = float(bases[0]) - ChromeRhythm.ascent(name_font,
				MarketBoardLayout.NAME_SIZE)
			var name_center: float = name_top + ChromeRhythm.box_h(name_font,
				MarketBoardLayout.NAME_SIZE) * 0.5
			assert_almost_eq(icon.position.y + icon.size.y * 0.5, name_center, 0.01,
				"the %s flag left the name line at %s" % [kind, tag])
			assert_gte(icon.position.y, -0.01,
				"the %s flag clipped the card top at %s" % [kind, tag])
			assert_lte(icon.position.y + icon.size.y, rect.size.y + 0.01,
				"the %s flag clipped the card bottom at %s" % [kind, tag])


func test_sold_outcome_card_scales_metrics_and_contains_its_labels() -> void:
	var seller_flag := EntityLabel.flag("ENG")
	var buyer_flag := EntityLabel.flag("ESP")
	assert_not_null(seller_flag, "ENG lost its flag")
	assert_not_null(buyer_flag, "ESP lost its flag")
	var long_seller := "A Very Long Selling Club Name ".repeat(4)
	var long_buyer := "Another Very Long Buying Club Name ".repeat(4)
	for profile in PROFILES:
		_sync(profile)
		var touch := bool(profile["touch"])
		var tag := str(profile["name"])
		var pad := MarketBoardLayout.PAD_X
		var card := Rect2(24.0, 80.0, 520.0,
			MarketBoardLayout.outcome_height(true, touch, 44.0))
		var route := Rect2(card.position.x + pad, card.position.y + 12.0,
			card.size.x - pad * 2.0, MarketBoardLayout.outcome_route_h(touch))
		var metrics := Rect2(card.position.x + pad, route.end.y + 2.0,
			card.size.x - pad * 2.0, MarketBoardLayout.outcome_metrics_h(touch))
		var panel := MarketBoardOutcome.make_outcome(focus, 0)
		MarketBoardOutcome.outcome_at(panel, card, {"sold": true,
			"seller_name": long_seller, "buyer_name": long_buyer,
			"seller_flag": seller_flag, "buyer_flag": buyer_flag,
			"metrics": "Asking price £123.4M · Fee £123.4M", "delta": "£600K below asking price (−3%)",
			"route_rect": route, "metrics_rect": metrics})
		var route_font: Font = UiTypography.font(MarketBoardLayout.ROUTE_SIZE)
		var metrics_font: Font = UiTypography.font(MarketBoardLayout.METRICS_SIZE)
		var route_y := 12.0
		var route_base: float = route_y + ChromeRhythm.row_baseline(route.size.y, route_font,
			MarketBoardLayout.ROUTE_SIZE)
		var metrics_y: float = route_y + route.size.y + 2.0
		var bases := ChromeRhythm.stack_baselines(metrics.size.y, 0.0, metrics_font,
			MarketBoardLayout.METRICS_SIZE, MarketBoardLayout.METRICS_SIZE,
			MarketBoardLayout.OUTCOME_GAP)
		var band_base: float = metrics_y + float(bases[0])
		var delta_base: float = metrics_y + float(bases[1])
		var local := Rect2(Vector2.ZERO, card.size)
		var seller := panel.get_node("Seller") as Label
		var buyer := panel.get_node("Buyer") as Label
		var arrow := panel.get_node("Arrow") as Label
		var band := panel.get_node("Metrics") as Label
		var delta := panel.get_node("Delta") as Label
		for entry in [[seller, MarketBoardLayout.ROUTE_SIZE, route_font, route_base, "seller"],
				[buyer, MarketBoardLayout.ROUTE_SIZE, route_font, route_base, "buyer"],
				[arrow, MarketBoardLayout.ROUTE_SIZE, route_font, route_base, "arrow"],
				[band, MarketBoardLayout.METRICS_SIZE, metrics_font, band_base, "metrics"],
				[delta, MarketBoardLayout.METRICS_SIZE, metrics_font, delta_base, "delta"]]:
			var label := entry[0] as Label
			var role: Variant = entry[1]
			var font: Font = entry[2] as Font
			var what := "outcome %s" % str(entry[4])
			assert_true(label.visible, "the %s hid at %s" % [what, tag])
			assert_eq(label.get_theme_font_size("font_size"), UiTypography.resolve(role),
				"the %s ignored density at %s" % [what, tag])
			assert_almost_eq(_baseline(label, font, role), float(entry[3]), 0.01,
				"the %s left its band baseline at %s" % [what, tag])
			_check_box(label, font, role, local, tag, what)
		assert_true(seller.text.ends_with(ChromeRhythm.ELLIPSIS),
			"the long seller name did not ellipsize at %s" % tag)
		assert_true(buyer.text.ends_with(ChromeRhythm.ELLIPSIS),
			"the long buyer name did not ellipsize at %s" % tag)
		var seller_box := _glyph_box(seller, route_font, MarketBoardLayout.ROUTE_SIZE)
		var buyer_box := _glyph_box(buyer, route_font, MarketBoardLayout.ROUTE_SIZE)
		var arrow_box := _glyph_box(arrow, route_font, MarketBoardLayout.ROUTE_SIZE)
		var band_box := _glyph_box(band, metrics_font, MarketBoardLayout.METRICS_SIZE)
		var delta_box := _glyph_box(delta, metrics_font, MarketBoardLayout.METRICS_SIZE)
		var mid_x: float = pad + route.size.x * 0.5
		assert_lte(seller_box.end.x, mid_x + 0.01,
			"the outcome seller name crossed the middle at %s" % tag)
		assert_gte(buyer_box.position.x, mid_x - 0.01,
			"the outcome buyer name crossed the middle at %s" % tag)
		assert_almost_eq(arrow_box.get_center().x, mid_x, 0.01,
			"the outcome arrow left the middle at %s" % tag)
		assert_almost_eq(delta_box.position.x, band_box.position.x, 0.01,
			"the outcome delta did not share the metrics left edge at %s" % tag)
		assert_lte(delta_box.end.x, pad + metrics.size.x + 0.01,
			"the outcome delta ran past the metrics right edge at %s" % tag)
		assert_lte(band_box.end.x, pad + metrics.size.x + 0.01,
			"the outcome metrics text ran past the metrics right edge at %s" % tag)
		assert_almost_eq(delta_base - band_base,
			ChromeRhythm.box_h(metrics_font, MarketBoardLayout.METRICS_SIZE)
			+ MarketBoardLayout.OUTCOME_GAP, 0.01,
			"the outcome delta did not sit on the second metrics line at %s" % tag)
		var seller_icon := panel.get_node("SellerFlag") as TextureRect
		var buyer_icon := panel.get_node("BuyerFlag") as TextureRect
		var flag_h: float = minf(float(UiTypography.resolve(MarketBoardLayout.ROUTE_SIZE)),
			MarketBoardLayout.FLAG_CAP)
		for pair in [[seller_icon, "seller"], [buyer_icon, "buyer"]]:
			var icon := pair[0] as TextureRect
			var what := "outcome %s flag" % str(pair[1])
			assert_true(icon.visible, "the %s hid at %s" % [what, tag])
			assert_almost_eq(icon.size.y, flag_h, 0.01,
				"the %s ignored the route font at %s" % [what, tag])
			assert_almost_eq(icon.position.y + icon.size.y * 0.5,
				route_y + route.size.y * 0.5, 0.01,
				"the %s left the route band centre at %s" % [what, tag])
			assert_gte(icon.position.y, -0.01, "the %s clipped the card top at %s" % [what, tag])
			assert_lte(icon.position.y + icon.size.y, card.size.y + 0.01,
				"the %s clipped the card bottom at %s" % [what, tag])
		assert_almost_eq(seller_icon.position.x + seller_icon.size.x
			+ MarketBoardLayout.FLAG_GAP, seller.position.x, 0.01,
			"the seller flag is not ahead of the fitted name at %s" % tag)
		assert_almost_eq(buyer_icon.position.x + buyer_icon.size.x
			+ MarketBoardLayout.FLAG_GAP, buyer_box.position.x, 0.01,
			"the buyer flag is not ahead of the fitted name at %s" % tag)
		assert_gte(buyer_icon.position.x, mid_x - 0.01,
			"the buyer flag crossed into the seller half at %s" % tag)


func test_package_card_scales_centres_and_fits_every_line() -> void:
	var long_line := "£250K/WK · 5 YEARS · A VERY LONG CONTRACT LINE THAT KEEPS GOING ".repeat(3)
	var long_foot := "AGENT £1.2M · BONUS £500K · SELL-ON 10% ".repeat(4)
	for profile in PROFILES:
		_sync(profile)
		var tag := str(profile["name"])
		var height: float = MarketBoardLayout.deal_card_height(bool(profile["touch"]))
		for extra in [0.0, 20.0]:
			var rect := Rect2(24.0, 80.0, 420.0, height + extra)
			var panel := MarketBoardOutcome.make_package(focus, 0)
			MarketBoardOutcome.package_at(panel, rect, {"caption": "FEE",
				"fee": "£123,456,789", "line": long_line, "foot": long_foot})
			var bases: Array = MarketBoardLayout.package_baselines(rect.size.y)
			var local := Rect2(Vector2.ZERO, rect.size)
			var room := maxf(rect.size.x - MarketBoardLayout.PAD_X * 2.0, 0.0)
			var entries := [
				[panel.get_node("Caption") as Label, MarketBoardLayout.PACKAGE_CAPTION_SIZE,
					"caption"],
				[panel.get_node("Fee") as Label, MarketBoardLayout.PACKAGE_FEE_SIZE, "fee"],
				[panel.get_node("Line") as Label, MarketBoardLayout.PACKAGE_LINE_SIZE, "line"],
				[panel.get_node("Foot") as Label, MarketBoardLayout.PACKAGE_FOOT_SIZE, "foot"],
			]
			for i in range(entries.size()):
				var label := entries[i][0] as Label
				var role: Variant = entries[i][1]
				var font: Font = UiTypography.font(StringName(role))
				var what := "package %s at %s (+%s)" % [str(entries[i][2]), tag, str(extra)]
				assert_eq(label.get_theme_font_size("font_size"), UiTypography.resolve(role),
					"the %s ignored density" % what)
				assert_almost_eq(_baseline(label, font, role), float(bases[i]), 0.01,
					"the %s left its stack baseline" % what)
				_check_box(label, font, role, local, tag, what)
				assert_almost_eq(label.position.x, MarketBoardLayout.PAD_X, 0.01,
					"the %s left the card left padding" % what)
				assert_almost_eq(label.size.x, room, 0.01,
					"the %s did not claim the full room" % what)
			var line := entries[2][0] as Label
			var foot := entries[3][0] as Label
			assert_true(line.text.ends_with(ChromeRhythm.ELLIPSIS),
				"the long package line did not ellipsize at %s" % tag)
			assert_true(foot.text.ends_with(ChromeRhythm.ELLIPSIS),
				"the long package foot did not ellipsize at %s" % tag)
			var caption_font: Font = UiTypography.font(MarketBoardLayout.PACKAGE_CAPTION_SIZE)
			var first_box := _glyph_box(entries[0][0] as Label, caption_font,
				MarketBoardLayout.PACKAGE_CAPTION_SIZE)
			var last_box := _glyph_box(foot, caption_font, MarketBoardLayout.PACKAGE_FOOT_SIZE)
			assert_gte(first_box.position.y, 8.0 - 0.01,
				"the package stack clipped the top padding at %s" % tag)
			assert_lte(last_box.end.y, rect.size.y - 8.0 + 0.01,
				"the package stack clipped the bottom padding at %s" % tag)
			assert_almost_eq(first_box.position.y,
				rect.size.y - last_box.end.y, 0.01,
				"the package stack is not vertically centred at %s" % tag)


func test_market_war_sheet_cards_and_wide_bids_follow_density() -> void:
	var bids: Array = []
	for i in range(2):
		bids.append({"id": "bid:%d" % i, "state": MarketWars.ACTIVE,
			"buyer_name": "Buyer %d" % i, "buyer_id": "ENG-C%d" % i,
			"buyer_country": "ENG", "fee": 8_000_000 - i * 1_000_000,
			"score": 0.8 - i * 0.1, "lead": i == 0, "live": true,
			"weight": 0.8 - i * 0.2})
	for profile in PROFILES:
		_sync(profile)
		var vp: Vector2 = profile["vp"]
		var touch := bool(profile["touch"])
		var tag := str(profile["name"])
		var view := {"empty": false, "layout": "open", "state": MarketWars.OPEN,
			"can_act": false, "touch": touch, "player_name": "Probe", "player_id": "p1",
			"seller_id": "ENG-LIV1", "seller_name": "Liverpool",
			"seller_country": "ENG", "ask": 8_000_000, "total": 2, "top": bids,
			"rest": [], "timeline": []}
		var items: Array = LeagueWarSheet.new().layout(vp, view)
		var seller: Dictionary = {}
		var bubbles: Array = []
		var bids_caption: Dictionary = {}
		var timeline: Dictionary = {}
		for item in items:
			var kind := str(item.get("kind", ""))
			if kind == "seller":
				seller = item
			if kind == "bubble":
				bubbles.append(item)
			if kind == "caption" and str(item.get("label", "")).begins_with("LIVE BIDS"):
				bids_caption = item
			if kind == "caption" and str(item.get("label", "")) == "TIMELINE":
				timeline = item
		assert_false(seller.is_empty(), "the open sheet lost its seller card at %s" % tag)
		assert_eq(bubbles.size(), 2, "the open sheet lost its bid bubbles at %s" % tag)
		assert_false(bids_caption.is_empty(), "the open sheet lost its BIDS caption at %s" % tag)
		assert_false(timeline.is_empty(), "the open sheet lost its TIMELINE caption at %s" % tag)
		var seller_rect: Rect2 = seller["rect"]
		assert_almost_eq(seller_rect.size.y,
			MarketBoardLayout.card_height(LeagueWarSheet.SELLER_H, touch), 0.01,
			"the seller card left the shared height at %s" % tag)
		var bid_rects: Array = []
		for item in bubbles:
			var rect: Rect2 = item["rect"]
			bid_rects.append(rect)
			var bubble: Dictionary = item
			var expected_extra := MarketBoardLayout.card_extra(
				str(bubble.get("rationale", "")), rect.size.x,
				bool(bubble.get("pickable", false)), str(bubble.get("note", "")))
			assert_almost_eq(rect.size.y,
				MarketBoardLayout.card_height(LeagueWarSheet.BUBBLE_H, touch, expected_extra),
				0.01, "a bid bubble left the shared height at %s" % tag)
		var bids_rect: Rect2 = bids_caption["rect"]
		var timeline_rect: Rect2 = timeline["rect"]
		var first_bid: Rect2 = bid_rects[0]
		var last_bubble: Rect2 = bid_rects[bid_rects.size() - 1]
		if _two_pane(vp):
			assert_almost_eq(bids_rect.position.y, seller_rect.position.y, 0.01,
				"wide BIDS does not start at the seller top at %s" % tag)
			assert_gt(first_bid.position.x, seller_rect.end.x,
				"the wide bid column does not sit beside the seller at %s" % tag)
			assert_almost_eq(timeline_rect.position.y,
				maxf(last_bubble.end.y + 4.0, seller_rect.end.y) + 12.0, 0.01,
				"the lane did not continue past both columns at %s" % tag)
		else:
			assert_almost_eq(bids_rect.position.y, seller_rect.end.y + 10.0, 0.01,
				"narrow BIDS did not drop 10 units under the seller at %s" % tag)
			assert_almost_eq(timeline_rect.position.y, last_bubble.end.y + 16.0, 0.01,
				"the narrow lane did not continue after the bids at %s" % tag)


func test_market_war_outcome_card_and_bands_follow_density() -> void:
	for profile in PROFILES:
		_sync(profile)
		var touch := bool(profile["touch"])
		var tag := str(profile["name"])
		for sold in [false, true]:
			var view := {"empty": false, "layout": "outcome",
				"outcome_kind": "sold" if sold else "collapsed",
				"state": MarketWars.SETTLED if sold else MarketWars.COLLAPSED,
				"status_line": "SOLD · 2026-08-21", "player_id": "p1",
				"player_name": "Probe", "opens_on": "2026-08-20", "can_act": false,
				"touch": touch, "ask": 10_000_000, "fee": 9_000_000,
				"ask_delta": "£1.0M below asking price (−10%)" if sold else "",
				"deal_id": "deal:probe:1" if sold else "",
				"can_open_deal": sold, "outcome_note": "" if sold else "NO BIDS",
				"seller_id": "ENG-MUN1", "seller_name": "Man Utd",
				"seller_country": "ENG", "winner_id": "ENG-NFO1",
				"winner_name": "Forest", "winner_country": "ENG", "total": 0,
				"top": [], "rest": [], "timeline": []}
			var items: Array = LeagueWarSheet.new().layout(Vector2(1600, 900), view)
			var outcome: Dictionary = {}
			var deal: Dictionary = {}
			for item in items:
				if str(item.get("kind", "")) == "outcome":
					outcome = item
				if str(item.get("label", "")) == "OPEN DEAL":
					deal = item
			assert_false(outcome.is_empty(), "the sold war lost its outcome card at %s" % tag)
			var rect: Rect2 = outcome["rect"]
			var deal_h: float = 44.0
			assert_almost_eq(rect.size.y,
				MarketBoardLayout.outcome_height(sold, touch, deal_h), 0.01,
				"the war outcome card left its shared height at %s" % tag)
			var route: Rect2 = outcome["route_rect"]
			var metrics: Rect2 = outcome["metrics_rect"]
			assert_almost_eq(route.size.y, MarketBoardLayout.outcome_route_h(touch), 0.01,
				"the war route band left its shared height at %s" % tag)
			assert_almost_eq(metrics.size.y, MarketBoardLayout.outcome_metrics_h(touch), 0.01,
				"the war metrics band left its shared height at %s" % tag)
			assert_almost_eq(route.position.y, rect.position.y + 12.0, 0.01,
				"the war route band lost its top inset at %s" % tag)
			assert_almost_eq(metrics.position.y, route.end.y + 2.0, 0.01,
				"the war metrics band lost its gap under the route at %s" % tag)
			if sold:
				assert_false(deal.is_empty(), "the sold war lost its deal door at %s" % tag)
				var deal_rect: Rect2 = deal["rect"]
				assert_almost_eq(deal_rect.position.y, metrics.end.y + 8.0, 0.01,
					"the war deal door lost its gap under the metrics at %s" % tag)
			else:
				assert_true(deal.is_empty(), "the collapsed war offered a deal door at %s" % tag)


func test_a_six_bid_war_fits_on_dense_desktops_and_scrolls_on_phones() -> void:
	var bids: Array = []
	for i in range(6):
		bids.append({"id": "bid:%d" % i, "state": MarketWars.ACTIVE if i % 2 == 0
			else MarketWars.WITHDRAWN, "buyer_name": "Buyer %d" % i,
			"buyer_id": "ENG-C%d" % i, "buyer_country": "ENG",
			"fee": 9_000_000 - i * 500_000, "score": 0.9 - float(i) * 0.1,
			"lead": i == 0, "live": i % 2 == 0, "weight": 1.0 - float(i) * 0.14})
	var timeline: Array = []
	for i in range(6):
		timeline.append({"date": "2026-08-20", "kind": "raise", "detail": "step %d" % i})
	var base := {
		"empty": false, "war_id": "war:dense:1", "date": "2026-08-20",
		"state": MarketWars.OPEN, "player_id": "probe-player", "player_name": "Probe",
		"closes_on": "2026-08-31", "opens_on": "2026-08-20", "can_act": true,
		"bids": bids, "top": bids.slice(0, 3), "rest": bids.slice(3), "total": 6,
		"ask": 8_000_000, "seller_id": "ENG-LIV1", "seller_name": "Liverpool",
		"seller_country": "ENG", "timeline": timeline,
	}
	for density in [1.0, 2.0, 2.5]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		var desktop: Dictionary = base.duplicate(true)
		desktop["touch"] = false
		var desk_items: Array = LeagueWarSheet.new().layout(Vector2(1600, 900), desktop)
		var desk_body := LeagueBody.new()
		desk_body.set_sheet(desk_items, Vector2(1600, 900), true, 0.0)
		assert_eq(desk_body.max_scroll(), 0.0,
			"a six-bid war needs a desktop scroll at density %s" % str(density))
		desk_body.free()
		for vp in [Vector2(360, 640), Vector2(411, 914)]:
			var phone: Dictionary = base.duplicate(true)
			phone["touch"] = true
			var phone_items: Array = LeagueWarSheet.new().layout(vp, phone)
			for item in phone_items:
				var rect: Rect2 = item["rect"]
				assert_gte(rect.position.x, 0.0,
					"a dense war row starts left of the phone at %s" % str(vp))
				assert_lte(rect.end.x, vp.x,
					"a dense war row runs past the phone at %s" % str(vp))
			var phone_body := LeagueBody.new()
			phone_body.set_sheet(phone_items, vp, true, 0.0)
			if vp.x <= 360.0:
				assert_gt(phone_body.max_scroll(), 0.0,
					"a six-bid war does not scroll on a 360x640 phone at density %s" % str(density))
			assert_eq(phone_body.max_hscroll(), 0.0,
				"a six-bid war scrolls sideways at %s" % str(vp))
			phone_body.free()


func test_market_deal_sheet_cards_share_the_card_height_across_density() -> void:
	var phone := {"name": "phone-360", "density": 1.0, "touch": true,
		"vp": Vector2(360, 640)}
	var cases: Array = PROFILES.duplicate()
	cases.append(phone)
	for profile in cases:
		_sync(profile)
		var vp: Vector2 = profile["vp"]
		var touch := bool(profile["touch"])
		var tag := str(profile["name"])
		var view := {"empty": false, "deal_id": "deal:card:1", "deal": {},
			"player_id": "P-1", "player_name": "Ada", "from_name": "Arsenal",
			"to_name": "Chelsea", "from_id": "ENG-ARS1", "to_id": "ENG-CHE1",
			"from_country": "ENG", "to_country": "ENG", "fee_text": "£5.0M",
			"wage_text": "£20K/WK", "agent_text": "£0", "bonus_text": "£0",
			"sell_on_text": "0%", "years": 3, "date": "2026-08-20", "state": "signed",
			"reason": "", "clears_on": "", "details": false, "trail": false,
			"can_act": false, "touch": touch, "window": {"open": true},
			"timeline": [], "checks": []}
		var route: Dictionary = {}
		var pkg: Dictionary = {}
		for item in LeagueDealSheet.new().layout(vp, view):
			if str(item["kind"]) == "outcome":
				route = item
			if str(item["kind"]) == "package":
				pkg = item
		assert_false(route.is_empty(), "the deal lost its route card at %s" % tag)
		assert_false(pkg.is_empty(), "the deal lost its package card at %s" % tag)
		var want: float = MarketBoardLayout.deal_card_height(touch)
		var route_rect: Rect2 = route["rect"]
		var pkg_rect: Rect2 = pkg["rect"]
		assert_almost_eq(route_rect.size.y, want, 0.01,
			"the route card left the shared deal height at %s" % tag)
		assert_almost_eq(pkg_rect.size.y, want, 0.01,
			"the package card left the shared deal height at %s" % tag)
		assert_gte(route_rect.size.y, MarketBoardLayout.package_height() - 0.01,
			"the deal cards fell under the package stack at %s" % tag)
		var inner: Rect2 = route["route_rect"]
		var route_h: float = MarketBoardLayout.outcome_route_h(touch)
		var pad: float = MarketBoardLayout.PAD_X
		assert_almost_eq(inner.size.y, route_h, 0.01,
			"the route band left its shared height at %s" % tag)
		assert_almost_eq(inner.position.y,
			route_rect.position.y + (route_rect.size.y - route_h) * 0.5, 0.01,
			"the route band is not centred in its card at %s" % tag)
		assert_almost_eq(inner.position.x, route_rect.position.x + pad, 0.01,
			"the route band left the card left padding at %s" % tag)
		assert_almost_eq(inner.size.x, route_rect.size.x - pad * 2.0, 0.01,
			"the route band left the card right padding at %s" % tag)
		if _two_pane(vp):
			assert_almost_eq(route_rect.position.y, pkg_rect.position.y, 0.01,
				"the wide deal cards do not sit side by side at %s" % tag)
		else:
			assert_gt(pkg_rect.position.y, route_rect.end.y,
				"the phone package is not below the route at %s" % tag)


func _war_line_view(touch: bool) -> Dictionary:
	var bids: Array = []
	for i in range(2):
		bids.append({"id": "bid:%d" % i, "state": MarketWars.ACTIVE,
			"buyer_name": "Buyer %d" % i, "buyer_id": "ENG-C%d" % i,
			"buyer_country": "ENG", "fee": 8_000_000 - i * 1_000_000,
			"score": 0.8 - i * 0.1, "lead": i == 0, "live": true,
			"weight": 0.8 - i * 0.2})
	return {"empty": false, "layout": "open", "state": MarketWars.OPEN,
		"can_act": true, "touch": touch, "player_name": "Probe", "player_id": "p1",
		"seller_id": "ENG-LIV1", "seller_name": "Liverpool", "seller_country": "ENG",
		"ask": 8_000_000, "total": 2, "top": bids, "rest": [],
		"timeline": [{"date": "2026-08-20", "kind": "open", "detail": ""}]}


func _text_ink(item: Dictionary) -> Rect2:
	var kind := str(item.get("kind", ""))
	var rect: Rect2 = item.get("rect", Rect2())
	var font: Font = UiTheme.bold() if kind != "note" else UiTheme.medium()
	var size: int = SheetLane.NOTE_TEXT_SIZE
	if kind == "caption":
		size = SheetLane.CAPTION_SIZE
	elif kind == "title":
		size = SheetLane.TITLE_SIZE
	var asc: float = ChromeRhythm.ascent(font, size)
	var desc: float = ChromeRhythm.descent(font, size)
	var base: float = maxf(16.0 if kind == "title" else 14.0, asc)
	return Rect2(rect.position.x, rect.position.y + base - asc, rect.size.x, asc + desc)


func test_market_sheet_lines_scale_with_the_readable_text_floor() -> void:
	for density in [1.0, 2.0, 2.5]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		var tag := "density %.1f" % density
		var floor_px: int = ChromeDensity.min_units()
		assert_true(floor_px == 10 or floor_px == 16 or floor_px == 20,
			"the readable floor changed (%d)" % floor_px)
		var box10: float = ChromeRhythm.box_h(UiTheme.bold(), 10)
		var want_title_step: float = maxf(28.0, box10 + ChromeRhythm.CLEAR)
		var want_tail_step: float = maxf(24.0, box10 + ChromeRhythm.CLEAR)
		for vp in [Vector2(1600, 900), Vector2(360, 640)]:
			var items: Array = LeagueWarSheet.new().layout(vp, _war_line_view(vp.x < 500.0))
			var title: Dictionary = {}
			var status: Dictionary = {}
			var header: Dictionary = {}
			var helper: Dictionary = {}
			var timeline: Dictionary = {}
			var first_bubble: Rect2 = Rect2()
			var first_button := Rect2()
			for item in items:
				var kind := str((item as Dictionary).get("kind", ""))
				var label := str((item as Dictionary).get("label", ""))
				if kind == "title":
					title = item
				elif kind == "note" and label.begins_with("OPEN"):
					status = item
				elif kind == "caption" and label.begins_with("LIVE BIDS"):
					header = item
				elif kind == "note" and label.begins_with("SELECT A LIVE BID"):
					helper = item
				elif kind == "caption" and label == "TIMELINE":
					timeline = item
				elif kind == "bubble" and first_bubble == Rect2():
					first_bubble = (item as Dictionary)["rect"]
				if str((item as Dictionary).get("id", "")).begins_with(MarketMenu.ACT) \
						and first_button == Rect2():
					first_button = (item as Dictionary)["rect"]
			for need in [[title, "title"], [status, "status"], [header, "header"],
					[helper, "helper"], [timeline, "timeline"]]:
				assert_false((need[0] as Dictionary).is_empty(),
					"the war lost its %s line at %s %s" % [str(need[1]), tag, str(vp)])
			var title_ink := _text_ink(title)
			var status_ink := _text_ink(status)
			var header_ink := _text_ink(header)
			var helper_ink := _text_ink(helper)
			var timeline_ink := _text_ink(timeline)
			assert_gte(status_ink.position.y - title_ink.end.y, ChromeRhythm.CLEAR - 0.01,
				"the title does not clear the status line at %s %s" % [tag, str(vp)])
			assert_gte(timeline_ink.position.y - helper_ink.end.y, ChromeRhythm.CLEAR - 0.01,
				"the helper does not clear TIMELINE at %s %s" % [tag, str(vp)])
			assert_false(first_button == Rect2(), "the war lost its action strip at %s %s"
				% [tag, str(vp)])
			assert_almost_eq(first_button.position.y, (helper["rect"] as Rect2).end.y
				+ MarketMenu.LINE_AFTER, 0.01,
				"the action strip does not sit under its text line at %s %s" % [tag, str(vp)])
			assert_gte((timeline["rect"] as Rect2).position.y,
				first_button.end.y + ChromeRhythm.CLEAR - 0.01,
				"the action strip does not clear TIMELINE at %s %s" % [tag, str(vp)])
			if density > 1.0:
				assert_gte(first_bubble.position.y - header_ink.end.y,
					ChromeRhythm.CLEAR - 0.01,
					"the bid heading does not clear the next row at %s %s" % [tag, str(vp)])
			var title_step: float = (status["rect"] as Rect2).position.y \
				- (title["rect"] as Rect2).position.y
			var tail_step: float = first_button.position.y \
				- (helper["rect"] as Rect2).position.y
			assert_almost_eq(title_step, want_title_step, 0.01,
				"the title step is not the shared step at %s %s" % [tag, str(vp)])
			assert_almost_eq(tail_step, want_tail_step, 0.01,
				"the helper step is not the shared step at %s %s" % [tag, str(vp)])
			if density == 1.0:
				assert_almost_eq((title["rect"] as Rect2).size.y, 24.0, 0.01,
					"the title line moved at readable floor 10")
				assert_almost_eq((status["rect"] as Rect2).size.y, 18.0, 0.01,
					"the status line moved at readable floor 10")
				assert_almost_eq((helper["rect"] as Rect2).size.y, 18.0, 0.01,
					"the helper line moved at readable floor 10")
				assert_almost_eq((timeline["rect"] as Rect2).size.y, 18.0, 0.01,
					"the timeline line moved at readable floor 10")
			if density == 2.5:
				assert_almost_eq((title["rect"] as Rect2).size.y, 28.0, 0.01,
					"the title line did not grow at readable floor 20")
				assert_almost_eq((timeline["rect"] as Rect2).size.y, 28.0, 0.01,
					"the timeline line did not grow at readable floor 20")
		var holder := Control.new()
		holder.theme = UiTheme.theme()
		add_child(holder)
		for kind in ["note", "caption", "title"]:
			var role: Variant = &"subhead" if kind == "title" else &"caption"
			var label := WikiText.label(holder, "L_" + str(kind), role, kind != "note",
				UiTheme.color(&"text"))
			var r := Rect2(24.0, 100.0, 300.0, 24.0)
			MarketBoardChrome.text_at(label, r, str(kind), {"label": "Probe"}, role)
			var want: float = maxf(16.0 if kind == "title" else 14.0,
				ChromeRhythm.ascent(UiTypography.font(StringName(role)), role))
			assert_almost_eq(_label_baseline(label), r.position.y + want, 0.01,
				"the %s baseline ignored the readable text at %s" % [str(kind), tag])
		holder.free()
		var lane := SheetLane.new(Vector2(360, 640), 10.0, 34.0, 6.0)
		var lane_items: Array = []
		lane.caption(lane_items, "TIMELINE", 18.0)
		var want_caption_step: float = maxf(22.0, box10 + ChromeRhythm.CLEAR)
		assert_almost_eq(lane.y, 10.0 + want_caption_step, 0.01,
			"an explicit caption step ignored the readable text at %s" % tag)
		lane.note(lane_items, "THIS NEGOTIATION IS CLOSED · OPENED 2026-08-20", 20.0, 6.0)
		var want_note_step: float = maxf(26.0,
			ChromeRhythm.box_h(UiTheme.medium(), 10) + ChromeRhythm.CLEAR)
		assert_almost_eq(lane.y, 10.0 + want_caption_step + want_note_step, 0.01,
			"the closed footer step ignored the readable text at %s" % tag)


func _strip_war_view() -> Dictionary:
	var bids: Array = []
	for i in range(3):
		bids.append({"id": "bid:%d" % i, "state": MarketWars.ACTIVE,
			"buyer_name": "Buyer %d" % i, "buyer_id": "ENG-C%d" % i,
			"buyer_country": "ENG", "fee": 8_000_000 - i * 100_000,
			"score": 0.9 - float(i) * 0.1, "lead": i == 0, "live": true,
			"weight": 1.0 - float(i) * 0.12})
	return {"empty": false, "layout": "open", "state": MarketWars.OPEN, "can_act": true,
		"touch": false, "player_name": "Probe", "player_id": "p1", "seller_id": "ENG-LIV1",
		"seller_name": "Liverpool", "seller_country": "ENG", "ask": 8_000_000,
		"total": 3, "top": bids, "rest": [], "bids": bids, "timeline": [],
		"closes_on": "2026-08-31", "opens_on": "2026-08-20", "date": "2026-08-20"}


func _strip_deal_view(state: String, touch: bool) -> Dictionary:
	return {"empty": false, "deal_id": "deal:strip:1", "deal": {"kind": "permanent"},
		"player_id": "P-1", "player_name": "Ada", "from_name": "Arsenal",
		"to_name": "Chelsea", "from_id": "ENG-ARS1", "to_id": "ENG-CHE1",
		"from_country": "ENG", "to_country": "ENG", "fee_text": "£5.0M",
		"wage_text": "£20K/WK", "agent_text": "£0", "bonus_text": "£0",
		"sell_on_text": "0%", "years": 3, "date": "2026-08-20", "state": state,
		"reason": "", "clears_on": "", "details": false, "trail": false, "can_act": true,
		"touch": touch, "window": {"open": true}, "free_agent": false, "timeline": [],
		"checks": []}


func _strip_hub_view(loan: Dictionary, touch: bool) -> Dictionary:
	return {"windows": [], "any_open": true, "wars": [], "recent_wars": [], "news": [],
		"free_agents": [], "movers": [], "pipelines": [], "corridors": [],
		"loans": [loan], "loans_page": {}, "loan_pick": "loan:probe", "touch": touch,
		"date": "2026-08-20"}


func _assert_strip_buttons(items: Array, vp: Vector2, touch: bool, tag: String) -> void:
	var buttons: Array = []
	for item in items:
		var entry: Dictionary = item
		var full: Rect2 = entry.get("rect", Rect2())
		assert_gte(full.position.x, -0.01, "a sheet row starts left of the screen %s" % tag)
		assert_lte(full.end.x, vp.x + 0.01, "a sheet row runs past the right edge %s" % tag)
		if str(entry.get("id", "")).begins_with(MarketMenu.ACT):
			buttons.append(entry)
	for entry in buttons:
		var rect: Rect2 = entry["rect"]
		var label := str(entry.get("label", ""))
		var size := 15 if bool(entry.get("primary", false)) else 12
		assert_false(bool(entry.get("pinned", false)), "a strip button is pinned %s" % tag)
		assert_gte(rect.position.x, 24.0 - 0.01, "a strip button starts left of the margin %s" % tag)
		assert_lte(rect.end.x, vp.x - 24.0 + 0.01, "a strip button runs past the margin %s" % tag)
		if touch:
			assert_gte(rect.size.y, 44.0, "a touch strip button is under 44 %s" % tag)
		assert_gte(rect.size.y, 44.0, "a strip button is under 44 %s" % tag)
		assert_true(ChromeRhythm.holds(label, UiTheme.bold(), size,
			rect.size.x - ChromeRhythm.INSET_X * 2.0),
			"a strip button cuts its label %s %s" % [label, tag])
	for i in range(buttons.size()):
		for j in range(i + 1, buttons.size()):
			var a: Rect2 = (buttons[i] as Dictionary)["rect"]
			var b: Rect2 = (buttons[j] as Dictionary)["rect"]
			assert_lte(a.intersection(b).get_area(), 0.01,
				"two strip buttons overlap %s" % tag)
	for i in range(1, buttons.size()):
		var first: Rect2 = (buttons[0] as Dictionary)["rect"]
		var other: Rect2 = (buttons[i] as Dictionary)["rect"]
		if is_equal_approx(first.position.y, other.position.y):
			assert_almost_eq(other.size.x, first.size.x, 0.01,
				"buttons in one row differ in width %s" % tag)


func _assert_strip_line(items: Array, label: String, vp: Vector2, tag: String) -> void:
	var found := false
	for item in items:
		var entry: Dictionary = item
		if str(entry.get("kind", "")) != "note" or str(entry.get("label", "")) != label:
			continue
		found = true
		var rect: Rect2 = entry["rect"]
		assert_gte(rect.position.x, 24.0 - 0.01, "a strip line starts left of the margin %s" % tag)
		assert_lte(rect.end.x, vp.x - 24.0 + 0.01, "a strip line runs past the margin %s" % tag)
		assert_true(ChromeRhythm.holds(label, UiTheme.medium(), SheetLane.NOTE_TEXT_SIZE,
			rect.size.x), "a strip line clips its words %s %s" % [label, tag])
	assert_true(found, "the strip lost its line %s %s" % [label, tag])


func test_market_strips_fit_every_size_and_readable_floor() -> void:
	for density in [1.0, 2.0, 2.5]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		for raw_vp in [Vector2(1600, 900), Vector2(1000, 700), Vector2(999, 700),
				Vector2(913, 411), Vector2(411, 914), Vector2(360, 640)]:
			var vp: Vector2 = raw_vp
			for touch in [false, true]:
				var tag := "density %s at %s touch %s" % [str(density), str(vp), str(touch)]
				var war := _strip_war_view()
				war["touch"] = touch
				var war_items: Array = LeagueWarSheet.new().layout(vp, war)
				_assert_strip_buttons(war_items, vp, touch, "war idle " + tag)
				_assert_strip_line(war_items, "SELECT A LIVE BID TO FORCE A WINNER", vp,
					"war idle " + tag)
				war["pick"] = "bid:0"
				var selected_items: Array = LeagueWarSheet.new().layout(vp, war)
				_assert_strip_buttons(selected_items, vp, touch, "war selected " + tag)
				_assert_strip_line(selected_items,
					"SELECTED · BUYER 0 · %s" % MarketCurrency.format(8_000_000), vp,
					"war selected " + tag)
				var deal := _strip_deal_view("proposed", touch)
				var deal_items: Array = LeagueDealSheet.new().layout(vp, deal)
				_assert_strip_buttons(deal_items, vp, touch, "deal " + tag)
				_assert_strip_line(deal_items, "STEP IN ON THIS DEAL", vp, "deal " + tag)
				var stopped := _strip_deal_view("failed", touch)
				var stopped_items: Array = LeagueDealSheet.new().layout(vp, stopped)
				_assert_strip_buttons(stopped_items, vp, touch, "deal failed " + tag)
				_assert_strip_line(stopped_items, "REWRITE TERMS TO RE-OPEN THIS DEAL", vp,
					"deal failed " + tag)
				var shut := _strip_deal_view("clearance_pending", touch)
				shut["window"] = {"open": false, "opens_on": "2027-01-01"}
				shut["free_agent"] = false
				var shut_items: Array = LeagueDealSheet.new().layout(vp, shut)
				_assert_strip_buttons(shut_items, vp, touch, "deal shut " + tag)
				_assert_strip_line(shut_items, "WINDOW SHUT · TERMS CANNOT CHANGE", vp,
					"deal shut " + tag)
				var loan := {"id": "loan:probe", "player_id": "p1", "player_name": "Player",
					"loanee_name": "Arsenal", "loanee_club_id": "ENG-ARS1",
					"loanee_country": "ENG", "end_date": "2027-05-31", "exercise_deal": "",
					"can_recall": true, "can_exercise": false}
				var hub := _strip_hub_view(loan, touch)
				var hub_items: Array = LeagueTransferSheet.new().layout(vp, hub)
				_assert_strip_buttons(hub_items, vp, touch, "hub " + tag)
				_assert_strip_line(hub_items, "RECALL ONLY · NO OPTION TO BUY", vp,
					"hub " + tag)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_the_responsive_grid_columns_ignore_display_density() -> void:
	var viewports := [Vector2(1600, 900), Vector2(1649, 900), Vector2(1280, 720),
		Vector2(1024, 600), Vector2(913, 411), Vector2(411, 914)]
	var expected := [3, 3, 2, 2, 1, 1]
	var seen: Array = []
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		var row: Array = []
		for i in range(viewports.size()):
			var vp: Vector2 = viewports[i]
			var usable := ResponsiveGrid.usable_width(vp)
			assert_eq(ResponsiveGrid.columns(usable), int(expected[i]),
				"columns drifted at %s density %s" % [vp, density])
			assert_eq(int(ResponsiveGrid.layout(vp)["cols"]), int(expected[i]),
				"the layout columns drifted at %s density %s" % [vp, density])
			row.append([ResponsiveGrid.columns(usable, 300.0, 3),
				ResponsiveGrid.columns(usable, ResponsiveGrid.MIN_COL_W, 2)])
		seen.append(row)
	assert_eq(seen[0], seen[1], "the column choices moved with display density")
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_market_two_pane_splits_follow_the_responsive_grid_at_both_densities() -> void:
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		for raw in [Vector2(979, 700), Vector2(980, 700), Vector2(1280, 720),
				Vector2(1600, 900)]:
			var vp: Vector2 = raw
			var tag := "at %s density %s" % [str(vp), str(density)]
			var two := _two_pane(vp)
			var split := ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W, 2,
				ResponsiveGrid.GUTTER)
			var cell_w := float(split["cell_w"])
			var gutter := float(split["gutter"])
			var usable := float(split["usable_w"])
			var route: Dictionary = {}
			var pkg: Dictionary = {}
			for raw_item in LeagueDealSheet.new().layout(vp,
					_strip_deal_view("proposed", vp.x < 500.0)):
				var item: Dictionary = raw_item
				if str(item["kind"]) == "outcome":
					route = item
				if str(item["kind"]) == "package":
					pkg = item
			var rr: Rect2 = route["rect"]
			var pr: Rect2 = pkg["rect"]
			if two:
				assert_almost_eq(rr.position.y, pr.position.y, 0.01,
					"the deal panes split %s" % tag)
				assert_almost_eq(rr.size.x, cell_w, 0.01,
					"the deal route lost its cell width %s" % tag)
				assert_almost_eq(pr.position.x, 24.0 + cell_w + gutter, 0.01,
					"the deal package lost the 12-unit gutter %s" % tag)
			else:
				assert_almost_eq(rr.size.x, usable, 0.01,
					"the stacked deal route lost full width %s" % tag)
				assert_gt(pr.position.y, rr.end.y, "the deal package did not stack %s" % tag)
			var war := _strip_war_view()
			war["touch"] = vp.x < 500.0
			var seller: Dictionary = {}
			var header: Dictionary = {}
			for raw_item in LeagueWarSheet.new().layout(vp, war):
				var item: Dictionary = raw_item
				if str(item["kind"]) == "seller":
					seller = item
				if str(item["kind"]) == "caption" \
						and str(item.get("label", "")).begins_with("LIVE BIDS"):
					header = item
			var sr: Rect2 = seller["rect"]
			var hr: Rect2 = header["rect"]
			if two:
				var want_seller := minf(LeagueWarSheet.SELLER_W, cell_w)
				assert_almost_eq(sr.size.x, want_seller, 0.01,
					"the war seller lost its column cap %s" % tag)
				assert_almost_eq(hr.position.x, 24.0 + want_seller + gutter, 0.01,
					"the war bid lane lost the 12-unit gutter %s" % tag)
				assert_almost_eq(hr.end.x, 24.0 + usable, 0.01,
					"the war bid lane ran past the margin %s" % tag)
			else:
				assert_almost_eq(sr.size.x, usable, 0.01,
					"the stacked war seller lost full width %s" % tag)
				assert_almost_eq(hr.position.x, 24.0, 0.01,
					"the stacked war header lost its margin %s" % tag)
				assert_almost_eq(hr.position.y, sr.end.y + 10.0, 0.01,
					"the stacked war lane did not drop under the seller %s" % tag)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_market_grid_rows_keep_cells_and_touch_floors() -> void:
	var loans: Array = []
	for i in range(4):
		loans.append({"id": "loan:%d" % i, "player_id": "p%d" % i,
			"player_name": "Player %d" % i, "loanee_name": "Arsenal",
			"loanee_club_id": "ENG-ARS1", "loanee_country": "ENG",
			"end_date": "2027-05-31", "exercise_deal": ""})
	var base := _strip_hub_view(loans[0], false)
	base["loans"] = loans
	base["loan_pick"] = "loan:1"
	for entry in [[Vector2(1600, 900), false], [Vector2(1280, 720), false],
			[Vector2(411, 914), true]]:
		for density in [1.0, 2.0]:
			ChromeDensity.sync(ChromeDensity.BASE, null, density)
			var vp: Vector2 = entry[0]
			var touch := bool(entry[1])
			var tag := "at %s density %s" % [str(vp), str(density)]
			var view := base.duplicate(true)
			view["touch"] = touch
			var items := LeagueTransferSheet.new().layout(vp, view)
			var grid := ResponsiveGrid.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			var club_w: float = MarketCardSplit.club_width()
			var card_w: float = cell_w - MarketCardSplit.CLUB_GAP - club_w
			var rows: Array = []
			for raw in items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) == "loan":
					rows.append(item)
			assert_eq(rows.size(), 4, "the loan grid lost a row %s" % tag)
			var clubs: Array = []
			for raw in items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) == "button" \
						and str(item.get("label", "")) == MarketCardSplit.CLUB_LABEL:
					clubs.append(item)
			assert_eq(clubs.size(), 4, "a loan grid cell lost its CLUB button %s" % tag)
			for j in range(rows.size()):
				var rect: Rect2 = (rows[j] as Dictionary)["rect"]
				var cell_x: float = ResponsiveGrid.cell_x(j % cols, cols, cell_w)
				assert_almost_eq(rect.position.x, cell_x, 0.01,
					"a loan card left its column %s" % tag)
				assert_almost_eq(rect.size.x, card_w, 0.01,
					"a loan card width drifted %s" % tag)
				var btn: Rect2 = (clubs[j] as Dictionary)["rect"]
				assert_almost_eq(btn.position.x, cell_x + card_w + MarketCardSplit.CLUB_GAP,
					0.01, "a CLUB button left its cell %s" % tag)
				assert_lte(btn.end.x, cell_x + cell_w + 0.01,
					"a CLUB button ran past its cell %s" % tag)
				assert_gte(btn.size.x, 44.0, "a CLUB button is narrower than 44 %s" % tag)
				if touch:
					assert_gte(btn.size.y, 44.0, "a touch CLUB button is under 44 %s" % tag)
					assert_gte(rect.size.y, 44.0, "a touch loan card is under 44 %s" % tag)
			var line: Dictionary = {}
			for raw in items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) == "note" \
						and str(item.get("label", "")) == "RECALL ONLY · NO OPTION TO BUY":
					line = item
			assert_false(line.is_empty(), "the selected loan lost its strip line %s" % tag)
			var lr: Rect2 = line["rect"]
			assert_almost_eq(lr.position.x, 24.0, 0.01, "the strip line lost its margin %s" % tag)
			assert_almost_eq(lr.size.x, ResponsiveGrid.usable_width(vp), 0.01,
				"the strip line is not full width %s" % tag)
			for raw in items:
				var item: Dictionary = raw
				if str(item.get("id", "")).begins_with(MarketMenu.ACT):
					var br: Rect2 = item["rect"]
					assert_gte(br.position.x, 24.0 - 0.01,
						"a strip verb lost its margin %s" % tag)
					assert_lte(br.end.x, vp.x - 24.0 + 0.01,
						"a strip verb ran past the margin %s" % tag)
					assert_gte(br.size.y, 44.0, "a strip verb is under 44 %s" % tag)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_outcome_route_names_clear_the_centre_arrow() -> void:
	for profile in PROFILES:
		_sync(profile)
		var touch := bool(profile["touch"])
		var tag := str(profile["name"])
		var pad := MarketBoardLayout.PAD_X
		var card := Rect2(24.0, 80.0, 520.0,
			MarketBoardLayout.outcome_height(true, touch, 44.0))
		var route := Rect2(card.position.x + pad, card.position.y + 12.0,
			card.size.x - pad * 2.0, MarketBoardLayout.outcome_route_h(touch))
		var metrics := Rect2(card.position.x + pad, route.end.y + 2.0,
			card.size.x - pad * 2.0, MarketBoardLayout.outcome_metrics_h(touch))
		var panel := MarketBoardOutcome.make_outcome(focus, 0)
		MarketBoardOutcome.outcome_at(panel, card, {"sold": true,
			"seller_name": "A Very Long Selling Club Name ".repeat(4),
			"buyer_name": "Another Very Long Buying Club Name ".repeat(4),
			"seller_flag": EntityLabel.flag("ENG"), "buyer_flag": EntityLabel.flag("ESP"),
			"metrics": "Asking price £123.4M · Fee £123.4M", "delta": "£600K below asking price (−3%)",
			"route_rect": route, "metrics_rect": metrics})
		var route_font: Font = UiTypography.font(MarketBoardLayout.ROUTE_SIZE)
		var seller := panel.get_node("Seller") as Label
		var buyer := panel.get_node("Buyer") as Label
		var arrow := panel.get_node("Arrow") as Label
		var seller_box := _glyph_box(seller, route_font, MarketBoardLayout.ROUTE_SIZE)
		var buyer_box := _glyph_box(buyer, route_font, MarketBoardLayout.ROUTE_SIZE)
		var arrow_box := _glyph_box(arrow, route_font, MarketBoardLayout.ROUTE_SIZE)
		assert_lte(seller_box.end.x, arrow_box.position.x - MarketBoardLayout.FLAG_GAP + 0.01,
			"the seller name crowded the centre arrow at %s" % tag)
		assert_gte(buyer_box.position.x, arrow_box.end.x + MarketBoardLayout.FLAG_GAP - 0.01,
			"the buyer name crowded the centre arrow at %s" % tag)


func test_title_text_rows_place_flags_with_the_heading_helper() -> void:
	_sync(PROFILES[0])
	var flag := EntityLabel.flag("ENG")
	assert_not_null(flag, "ENG lost its flag")
	var role := &"subhead"
	var px: float = float(UiTypography.size(role))
	var holder := Control.new()
	add_child(holder)
	var label := WikiText.label(holder, "title", role, true, UiTheme.color(&"text"))
	var rect := Rect2(14.0, 8.0, 360.0, 24.0)
	MarketBoardChrome.text_at(label, rect, "title",
		{"text": "Premier League title race", "flag": flag}, false)
	var base: float = maxf(16.0, UiTypography.font(role).get_ascent(int(px)))
	var moved := label.get_parent() as Control
	var icon := moved.get_node_or_null("Flag0") as TextureRect
	assert_not_null(icon, "the job sheet title row lost its club flag")
	assert_almost_eq(icon.size.y, EntityLabel.heading_flag_size(px).y, 0.01,
		"the title row flag ignored the heading helper sizing")
	assert_almost_eq(icon.position.x + icon.size.x + 8.0, label.position.x, 0.01,
		"the title row flag lost its 8-unit heading gap")
	assert_almost_eq(icon.position.y + icon.size.y * 0.5,
		rect.position.y + base - UiTypography.font(role).get_ascent(int(px)) * 0.5, 0.01,
		"the title row flag left the heading cap box")
	MarketBoardChrome.text_at(label, rect, "title", {"text": "No flag row"}, false)
	var stale := moved.get_node_or_null("Flag0") as TextureRect
	assert_true(stale == null or not stale.visible,
		"a title row without a club kept a stale flag")
	holder.queue_free()


func test_market_board_rows_keep_one_flag_slot_per_text_row() -> void:
	_sync(PROFILES[0])
	var view := {
		"date": "2026-07-03", "touch": false, "club_id": "ENG-MUN1",
		"club_name": "Manchester United", "query": "",
		"shortlist": [{"manager_id": "MGR-1", "name": "A. One", "fit": 0.9, "blocked": false}],
		"unemployed": [{"manager_id": "MGR-2", "name": "B. Two", "line": "REP 60"}],
		"employed": [{"manager_id": "MGR-3", "name": "C. Three", "club_id": "ENG-X",
			"club_name": "Ex FC"}],
	}
	var vp := Vector2(1600, 900)
	var sheet := LeagueJobPickSheet.new()
	var items: Array = sheet.layout(vp, view)
	var board := sheet.body_board()
	add_child(board)
	sheet.settle(items, vp)
	var title_flag := board.get_node_or_null("Flag0") as TextureRect
	assert_not_null(title_flag, "the appoint sheet title lost its club flag")
	assert_true(title_flag.visible, "a later caption row hid the appoint sheet title flag")
	var title_label := board.get_node_or_null("Text0") as Label
	assert_not_null(title_label, "the appoint sheet lost its title row")
	assert_almost_eq(title_label.position.x,
		title_flag.position.x + title_flag.size.x + 8.0, 0.01,
		"the appoint sheet title flag no longer sets the title indent")
	var visible_flags := 0
	for child in board.get_children():
		if child is TextureRect and child.has_meta("entity_flag") \
				and (child as Control).visible:
			visible_flags += 1
	assert_eq(visible_flags, 1, "a caption row kept a stray club flag")
	board.queue_free()
	var two_row := MarketBoard.new()
	add_child(two_row)
	two_row.settle([
		{"rect": Rect2(24.0, 20.0, 400.0, 24.0), "kind": "title", "label": "CLUB A",
			"flag": EntityLabel.flag("ENG")},
		{"rect": Rect2(24.0, 48.0, 400.0, 20.0), "kind": "caption", "label": "SHORTLIST"},
		{"rect": Rect2(24.0, 76.0, 400.0, 24.0), "kind": "title", "label": "CLUB B",
			"flag": EntityLabel.flag("ESP")},
	], vp)
	var first := two_row.get_node_or_null("Flag0") as TextureRect
	var second := two_row.get_node_or_null("Flag2") as TextureRect
	assert_true(first != null and first.visible,
		"the first flagged title row lost its club flag")
	assert_true(second != null and second.visible,
		"the second flagged title row lost its club flag")
	var subhead := UiTypography.font(&"subhead")
	var heading_px: int = UiTypography.size(&"subhead")
	var base: float = maxf(16.0, ChromeRhythm.ascent(subhead, &"subhead"))
	var cap: float = subhead.get_ascent(heading_px)
	assert_almost_eq(first.position.y + first.size.y * 0.5, 20.0 + base - cap * 0.5,
		0.01, "the first title flag left its cap box")
	assert_almost_eq(second.position.y + second.size.y * 0.5, 76.0 + base - cap * 0.5,
		0.01, "the second title flag left its cap box")
	two_row.queue_free()
