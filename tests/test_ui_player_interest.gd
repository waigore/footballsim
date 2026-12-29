extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var sheet := LeaguePlayerInterestSheet.new()
var brief := LeaguePlayerBrief.new()


func before_all() -> void:
	add_child(sheet.strip)


func after_all() -> void:
	if is_instance_valid(sheet.strip):
		sheet.strip.queue_free()


func _player(id: String, name: String = "Marcus Rashford", pos: String = "ST",
		ovr: int = 82) -> Dictionary:
	return {"id": id, "name": name, "pos": pos, "ovr": ovr, "club_id": "ENG-MUN1",
		"club": "Manchester United", "next": "v MCI · 12/AUG", "status": "IN DEMAND · 3 BIDS"}


func _view(extra: Dictionary = {}) -> Dictionary:
	var view := {"query": "", "players": [_player("P-1")], "results": [], "page": 0,
		"pages": 1, "total": 1, "touch": false, "focus": ""}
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
		if str((item as Dictionary).get("kind", "")) == kind:
			out.append(item)
	return out


func test_the_sheet_lays_a_search_field_a_caption_and_the_player_row() -> void:
	for vp in VIEWPORTS:
		var items := _open(vp, _view())
		assert_eq(_of_kind(items, "field").size(), 1, "the sheet has no search field")
		assert_eq(str((_of_kind(items, "field")[0] as Dictionary)["id"]),
			"player_interest:search", "the field id drifted")
		assert_eq(_of_kind(items, "player").size(), 1, "the sheet has no player row")
		assert_eq(_of_kind(items, "caption").size(), 1, "the sheet has no caption")


func test_the_row_carries_the_player_door_and_a_remove_door_inside_it() -> void:
	var items := _open(DESKTOP, _view())
	var rows := _of_kind(items, "player")
	assert_eq(str((rows[0] as Dictionary)["id"]), "player:P-1", "the row lost its player door")
	var removes := _of_kind(items, "remove")
	assert_eq(removes.size(), 1, "the row has no remove door")
	var row_rect: Rect2 = (rows[0] as Dictionary)["rect"]
	var remove_rect: Rect2 = (removes[0] as Dictionary)["rect"]
	assert_true(row_rect.encloses(remove_rect), "the remove door escaped its row")


func test_an_empty_shortlist_shows_the_empty_note() -> void:
	for vp in VIEWPORTS:
		var touch: bool = vp == PHONE
		var items := _open(vp, _view({"players": [], "total": 0, "touch": touch}))
		var notes := _of_kind(items, "note")
		assert_eq(notes.size(), 1, "an empty shortlist has no note")
		assert_eq(str((notes[0] as Dictionary)["label"]),
			LeaguePlayerInterestSheet.empty_note(touch), "the note used the wrong copy")


func test_the_empty_note_offers_long_press_on_touch() -> void:
	assert_true("long-press" in LeaguePlayerInterestSheet.empty_note(true),
		"the phone note does not mention long-press")
	assert_true("hold" in LeaguePlayerInterestSheet.empty_note(false),
		"the desktop note does not mention hold")


func test_search_results_add_a_player() -> void:
	var items := _open(DESKTOP, _view({"query": "mar", "results": [_player("P-1")]}))
	var results := _of_kind(items, "player_result")
	assert_eq(results.size(), 1, "the search result did not lay out")
	assert_eq(str((results[0] as Dictionary)["id"]), "pint:add:P-1",
		"the result lost its add door")


func test_paging_appears_above_one_page_and_points_forward() -> void:
	var items := _open(DESKTOP, _view({"pages": 3, "page": 0}))
	var doors: Array = []
	for item in items:
		var id := str((item as Dictionary).get("id", ""))
		if id.begins_with("pint:page:"):
			doors.append(id)
	assert_true(doors.has("pint:page:next"), "page one offers no NEXT")
	assert_false(doors.has("pint:page:prev"), "page one offers a PREV door")


func test_a_single_page_hides_the_pager() -> void:
	var items := _open(DESKTOP, _view({"pages": 1}))
	for item in items:
		assert_false(str((item as Dictionary).get("id", "")).begins_with("pint:page:"),
			"a single page still shows pager doors")


func test_the_last_page_offers_no_next() -> void:
	var items := _open(DESKTOP, _view({"pages": 3, "page": 2}))
	var doors: Array = []
	for item in items:
		var id := str((item as Dictionary).get("id", ""))
		if id.begins_with("pint:page:"):
			doors.append(id)
	assert_true(doors.has("pint:page:prev"), "the last page offers no PREV")
	assert_false(doors.has("pint:page:next"), "the last page still offers NEXT")


func test_the_view_clamps_a_page_past_the_end() -> void:
	assert_eq(LeaguePlayerInterestView.page_of(9, 45), 2, "a page past the end clamped wrong")
	assert_eq(LeaguePlayerInterestView.page_of(0, 0), 0, "an empty shortlist has a stray page")
	assert_eq(LeaguePlayerInterestView.pages_of(0), 1, "an empty shortlist shows no page")
	assert_eq(LeaguePlayerInterestView.pages_of(21), 2, "twenty-one players did not page")


func test_the_brief_lists_retired_players_with_both_doors() -> void:
	var updates := [{"player_name": "Old Man", "age": 41, "last_club_name": "Manchester United"}]
	var items: Array = brief.layout(DESKTOP, {"updates": updates, "touch": false})
	var ids: Array = []
	for item in items:
		ids.append(str((item as Dictionary).get("id", "")))
	assert_true(ids.has("pbrief:continue"), "the brief has no CONTINUE door")
	assert_true(ids.has("pbrief:open"), "the brief has no PLAYERS OF INTEREST door")


func test_the_player_search_field_owns_its_focus_kind_and_text() -> void:
	assert_eq(LeagueFieldFocus.kind_of("player_interest:search"),
		LeagueFieldFocus.PLAYER_INTEREST, "the player search field lost its focus kind")
	var screen := _Screen.new()
	screen.state.player_interest_query = "marcus"
	assert_eq(LeagueFieldFocus.field_text(screen, LeagueFieldFocus.PLAYER_INTEREST), "marcus",
		"the player search field lost its text")


func _tap_h(base: float, touch: bool) -> float:
	return maxf(base, 44.0) if touch else base


func _next_below(items: Array, rect: Rect2) -> Rect2:
	var best := Rect2()
	for raw in items:
		var other: Rect2 = (raw as Dictionary)["rect"]
		if is_equal_approx(other.position.x, rect.position.x) \
				and is_equal_approx(other.position.y, rect.position.y) \
				and is_equal_approx(other.size.x, rect.size.x) \
				and is_equal_approx(other.size.y, rect.size.y):
			continue
		if other.position.x >= rect.end.x - 0.01 or other.end.x <= rect.position.x + 0.01:
			continue
		if other.position.y < rect.end.y - 0.01:
			continue
		if best == Rect2() or other.position.y < best.position.y:
			best = other
	return best


func _assert_bands(items: Array, tag: String) -> Vector2i:
	var counts := Vector2i.ZERO
	for raw in items:
		var item: Dictionary = raw
		var kind := str(item.get("kind", ""))
		if kind != "caption" and kind != "note":
			continue
		var rect: Rect2 = item["rect"]
		var caption := kind == "caption"
		var design := InterestBoard.CAPTION_H if caption else InterestBoard.NOTE_H
		var font: Font = UiTheme.bold() if caption else UiTheme.medium()
		var size := InterestBoard.CAPTION_SIZE if caption else InterestBoard.NOTE_SIZE
		assert_gte(rect.size.y, InterestBoard.band_h(design, font, size) - 0.01,
			"a %s band fell under its helper at %s" % [kind, tag])
		var asc: float = font.get_ascent(size)
		var desc: float = font.get_descent(size)
		var glyph_top: float = rect.position.y + (rect.size.y - asc - desc) * 0.5
		var glyph_bottom: float = glyph_top + asc + desc
		assert_gte(glyph_top - rect.position.y, 4.0 - 0.01,
			"a %s band clipped its top at %s" % [kind, tag])
		assert_lte(glyph_bottom, rect.end.y - 4.0 + 0.01,
			"a %s band clipped its bottom at %s" % [kind, tag])
		var next := _next_below(items, rect)
		if next != Rect2():
			assert_gte(next.position.y - glyph_bottom, 8.0 - 0.01,
				"a %s band crowded the next control at %s" % [kind, tag])
		if caption:
			counts.x += 1
		else:
			counts.y += 1
	return counts


func test_player_rows_use_the_two_line_stack_and_touch_floor() -> void:
	for vp in VIEWPORTS:
		var touch: bool = vp == PHONE
		var items := _open(vp, _view({"touch": touch}))
		var rows := _of_kind(items, "player")
		var want: float = _tap_h(
			InterestRows.player_height(LeaguePlayerInterestSheet.ROW_H_PLAYER), touch)
		assert_almost_eq((rows[0]["rect"] as Rect2).size.y, want, 0.01,
			"a player row left its two-line stack at %s" % vp)
		assert_gte((rows[0]["rect"] as Rect2).size.y,
			LeaguePlayerInterestSheet.ROW_H_PLAYER - 0.01,
			"a player row fell under its floor at %s" % vp)


func test_player_captions_and_notes_use_the_band_helpers() -> void:
	for vp in VIEWPORTS:
		var touch: bool = vp == PHONE
		var items := _open(vp, _view({"touch": touch, "pages": 2}))
		var counts := _assert_bands(items, "players %s" % vp)
		assert_gte(counts.x, 2, "the players sheet lost a caption at %s" % vp)
		for raw in _of_kind(items, "caption"):
			var item: Dictionary = raw
			if str(item.get("label", "")) == "YOUR PLAYERS":
				assert_almost_eq((item["rect"] as Rect2).size.y, InterestBoard.caption_h(),
					0.01, "the YOUR PLAYERS caption left its band at %s" % vp)
			if str(item.get("label", "")).begins_with("PAGE"):
				var want: float = maxf(_tap_h(LeaguePlayerInterestSheet.PAGE_H, touch),
					InterestBoard.caption_h())
				assert_gte((item["rect"] as Rect2).size.y, want - 0.01,
					"the pager band fell under the caption floor at %s" % vp)
		var empty := _open(vp, _view({"players": [], "total": 0, "touch": touch}))
		var notes := _of_kind(empty, "note")
		assert_eq(notes.size(), 1, "an empty player list lost its note at %s" % vp)
		assert_almost_eq((notes[0]["rect"] as Rect2).size.y, InterestBoard.note_h(), 0.01,
			"the empty player note left its band at %s" % vp)
		assert_gte(_assert_bands(empty, "players empty %s" % vp).y, 1,
			"the empty player note was not checked at %s" % vp)


func test_a_long_player_list_still_scrolls_clear_of_the_bottom_band() -> void:
	var players: Array = []
	for i in range(30):
		players.append(_player("P-%d" % i, "Player Number %d" % i))
	var vp := PHONE
	var items: Array = LeaguePlayerInterestSheet.new().layout(vp, _view({
		"players": players, "total": players.size(), "touch": true, "pages": 2}))
	var body := LeagueBody.new()
	body.set_sheet(items, vp, true, 0.0)
	assert_gt(body.max_scroll(), 0.0, "a full player list did not overflow a phone sheet")
	body.scroll_to(body.max_scroll())
	var bottom := 0.0
	for raw in body.content:
		bottom = maxf(bottom, ((raw as Dictionary)["rect"] as Rect2).end.y)
	var usable: float = vp.y - 56.0
	assert_lte(bottom - body.scroll, usable - 24.0 + 0.01,
		"the last player row scrolled into the reserved bottom band")
	assert_gte(bottom - body.scroll, usable - 24.0 - 0.01,
		"the player list kept less than the scroll end pad")
	body.free()


func test_the_player_grid_uses_responsive_columns_and_clamps_name_zones() -> void:
	var players: Array = []
	var results: Array = []
	for i in range(4):
		players.append(_player("P-%d" % i, "Player %d" % i))
		results.append(_player("R-%d" % i, "Result %d" % i))
	var viewports := [Vector2(1600, 900), Vector2(1649, 900), Vector2(1280, 720),
		Vector2(1024, 600), Vector2(913, 411), Vector2(411, 914)]
	var expected := [3, 3, 2, 2, 1, 1]
	var seen: Array = []
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		var row: Array = []
		for i in range(viewports.size()):
			var vp: Vector2 = viewports[i]
			var items := _open(vp, _view({"players": players, "results": results,
				"total": players.size()}))
			var grid := ResponsiveGrid.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			assert_eq(cols, expected[i], "players chose the wrong columns at %s" % vp)
			for kind in ["player_result", "player"]:
				var cells := _of_kind(items, kind)
				assert_eq(cells.size(), 4, "the %s grid lost a row at %s" % [kind, vp])
				for j in range(cells.size()):
					var rect: Rect2 = (cells[j] as Dictionary)["rect"]
					assert_almost_eq(rect.size.x, cell_w, 0.01,
						"a %s cell width drifted at %s" % [kind, vp])
					assert_almost_eq(rect.position.x,
						ResponsiveGrid.cell_x(j % cols, cols, cell_w), 0.01,
						"a %s cell left its column at %s" % [kind, vp])
					assert_lte(rect.end.x, vp.x - ResponsiveGrid.MARGIN + 0.01,
						"a %s cell ran off the sheet at %s" % [kind, vp])
			var player_cells := _of_kind(items, "player")
			var removes := _of_kind(items, "remove")
			for j in range(player_cells.size()):
				var cell: Rect2 = (player_cells[j] as Dictionary)["rect"]
				var remove: Rect2 = (removes[j] as Dictionary)["rect"]
				assert_true(cell.encloses(remove),
					"a player REMOVE door left its cell at %s" % vp)
				var zone: Rect2 = sheet.names.zones[j]["rect"]
				assert_almost_eq(zone.position.x, cell.position.x + InterestRows.NAME_INSET,
					0.01, "a player name zone left its inset at %s" % vp)
				assert_lte(zone.end.x, cell.end.x - InterestSheet.REMOVE_INSET + 0.01,
					"a player name zone crossed its REMOVE door at %s" % vp)
			row.append([cols, cell_w,
				((player_cells[0] as Dictionary)["rect"] as Rect2).position.x])
		seen.append(row)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	assert_eq(seen[0], seen[1], "the player grid columns moved with display density")


class _Screen:
	var state := LeagueUiState.new()


