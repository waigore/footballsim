extends GdToolsTest


const LEAGUE := "league"
const TEAM := "team"
const PLAYER := "player"

var game = null

func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir("cache_test_render")
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	game = Node2D.new()
	game.set_script(load("res://scripts/main.gd"))
	add_child(game)


	game.dev.ui_scale = 4.0
	game._sync_overlay_scale()
	game._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
	TestBriefing.kick(game)
	game.paused = true

func after_all() -> void:
	if is_instance_valid(game):
		game.queue_free()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func _motion(p: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = p * game.hud_scale
	ev.relative = Vector2(0, 6)
	game._input(ev)


func _move(p: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = p * game.hud_scale
	ev.relative = Vector2(0, 0)
	game._input(ev)

func _press(p: Vector2, button: int = MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = p * game.hud_scale
	game._input(ev)

func _release(p: Vector2, button: int = MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = false
	ev.position = p * game.hud_scale
	game._input(ev)


func _click(p: Vector2, button: int = MOUSE_BUTTON_LEFT) -> void:
	_press(p, button)
	_release(p, button)

func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = code
	game._input(ev)

func _screen() -> Control:
	return game.wiki_host.screen


func _body() -> Rect2:
	var screen := _screen()
	return Rect2(screen.body.position, screen.body.size)

func test_the_phone_sheet_is_compact_and_scrolls() -> void:
	assert_true(game.touch, "the forced phone scale should count as touch")
	game.wiki_host.open_page(LEAGUE, "")
	await get_tree().process_frame
	var screen := _screen()
	assert_true(WikiHeader.compact(screen), "the sheet did not read as compact")
	assert_gt(screen.body.max_scroll(), 0.0, "the league table should scroll on a phone")
	_motion(Vector2(120, 260))
	_press(Vector2(120, 260), MOUSE_BUTTON_WHEEL_DOWN)
	assert_gt(screen.body.scroll, 0.0, "the wheel did not scroll the body")
	await get_tree().process_frame
	game.wiki_host.close()

func test_every_page_kind_draws() -> void:
	for page in [[LEAGUE, ""], [TEAM, "ENG-MUN1"], [PLAYER, TestSquad.id_of("ENG-MUN1", "B. Fernandes")], [PLAYER, TestSquad.id_of("ENG-MUN1", "S. Lammens")]]:
		game.wiki_host.open_page(str(page[0]), str(page[1]))
		await get_tree().process_frame
		var screen := _screen()
		assert_gt(screen.body.rows().size(), 5, "%s laid out no rows" % str(page[0]))
		screen.body.scroll_by(100000.0)
		await get_tree().process_frame
		screen.body.scroll_by(-100000.0)
		await get_tree().process_frame
		game.wiki_host.close()

func test_a_pointer_tap_opens_a_row() -> void:
	game.wiki_host.open_page(LEAGUE, "")
	await get_tree().process_frame
	var screen := _screen()
	var row: Dictionary = {}
	for r in screen.body.rows():
		if str(r["k"]) == "trow" and r.has("target"):
			row = r
			break
	assert_false(row.is_empty(), "the league page drew no tappable row")
	var at: Vector2 = screen.body.position + (row["rect"] as Rect2).position + Vector2(12.0, 8.0)
	_click(at)
	assert_true(game.wiki_host.is_open(), "the tap closed the sheet")
	assert_eq(game.wiki_host.screen.stack.size(), 2, "the tap did not open a page")
	_key(KEY_ESCAPE)
	assert_eq(game.wiki_host.screen.stack.size(), 1, "escape did not walk back")
	_key(KEY_ESCAPE)
	assert_false(game.wiki_host.is_open(), "escape at the root did not close the sheet")


func test_a_trackpad_pan_gesture_scrolls_the_body() -> void:
	game.wiki_host.open_page(TEAM, "ENG-MUN1")
	await get_tree().process_frame
	var screen := _screen()
	assert_gt(screen.body.max_scroll(), 0.0, "the club page should scroll on a phone")
	var pan := InputEventPanGesture.new()
	pan.delta = Vector2(0.0, 2.0)
	game._input(pan)
	assert_gt(screen.body.scroll, 0.0, "the pan gesture did not scroll the body")
	game.wiki_host.close()

func test_wheel_up_and_down_both_move_the_body() -> void:
	game.wiki_host.open_page(TEAM, "ENG-MUN1")
	await get_tree().process_frame
	var screen := _screen()
	_press(Vector2(120.0, 260.0), MOUSE_BUTTON_WHEEL_DOWN)
	var down: float = screen.body.scroll
	assert_gt(down, 0.0, "the wheel did not scroll down")
	_press(Vector2(120.0, 260.0), MOUSE_BUTTON_WHEEL_UP)
	assert_lt(screen.body.scroll, down, "the wheel did not scroll back up")
	game.wiki_host.close()


func test_a_drag_scrolls_without_opening_a_page() -> void:
	game.wiki_host.open_page(TEAM, "ENG-MUN1")
	await get_tree().process_frame
	var screen := _screen()
	var start := Vector2(120.0, 220.0)
	var depth: int = screen.stack.size()
	_press(start)
	_move(start - Vector2(0.0, 30.0))
	_move(start - Vector2(0.0, 60.0))
	assert_gt(screen.body.scroll, 0.0, "the drag did not scroll the body")
	_release(start - Vector2(0.0, 60.0))
	assert_true(game.wiki_host.is_open(), "the drag closed the sheet")
	assert_eq(screen.stack.size(), depth, "the drag opened a page")
	game.wiki_host.close()

func test_hover_and_a_stray_release_change_nothing() -> void:
	game.touch = false
	game.wiki_host.open_page(TEAM, "ENG-MUN1")
	await get_tree().process_frame
	var screen := _screen()
	_move(Vector2(120.0, 220.0))
	assert_eq(screen.body.scroll, 0.0, "hover scrolled the body")
	_release(Vector2(120.0, 220.0))
	assert_eq(screen.stack.size(), 1, "a release with no press opened a page")
	game.touch = true
	game.wiki_host.close()


func test_a_tap_after_scrolling_opens_the_row_that_is_drawn() -> void:
	game.wiki_host.open_page(TEAM, "ENG-MUN1")
	await get_tree().process_frame
	var screen := _screen()
	var picked: Dictionary = {}
	for r in screen.body.rows():
		if str(r["k"]) == "trow" and str((r.get("target", {}) as Dictionary).get("page", "")) == "player":
			picked = r
			break
	assert_false(picked.is_empty(), "the club page drew no squad rows")


	var scroll: float = maxf(0.0, (picked["rect"] as Rect2).position.y - 80.0)
	assert_gt(scroll, 0.0, "the squad starts on screen; nothing to scroll")
	screen.body.scroll_to(scroll)
	var drawn: Vector2 = screen.body.position + (picked["rect"] as Rect2).position + Vector2(12.0, 8.0) - Vector2(0.0, scroll)
	_click(drawn)
	assert_eq(screen.stack.size(), 2, "the tap did not open the row under the pointer")
	assert_eq(str(screen.current()["id"]), str((picked["target"] as Dictionary)["id"]), "the tap opened the row from the unscrolled layout")
	game.wiki_host.close()

func test_a_tap_outside_the_sheet_is_ignored() -> void:
	game.wiki_host.open_page(TEAM, "ENG-MUN1")
	await get_tree().process_frame
	var screen := _screen()
	var blank := Vector2(screen.design_vp().x * 0.5, screen.body.position.y - 22.0)
	_click(blank)
	assert_eq(screen.stack.size(), 1, "a tap in the header opened a page")
	assert_true(game.wiki_host.is_open(), "a tap in the header closed the sheet")
	game.wiki_host.close()


func test_keys_scroll_and_the_last_squad_row_is_reachable() -> void:
	game.wiki_host.open_page(TEAM, "ENG-MUN1")
	await get_tree().process_frame
	var screen := _screen()
	_key(KEY_DOWN)
	assert_gt(screen.body.scroll, 0.0, "DOWN did not scroll")
	_key(KEY_PAGEDOWN)
	assert_gt(screen.body.scroll, 120.0, "PAGE DOWN did not scroll a page")
	_key(KEY_END)
	assert_almost_eq(screen.body.scroll, screen.body.max_scroll(), 0.5, "END did not reach the end of the page")
	var squad_row := Rect2()
	for r in screen.body.rows():
		if str(r["k"]) == "trow" and str((r.get("target", {}) as Dictionary).get("page", "")) == "player":
			squad_row = r["rect"]
	assert_gt(squad_row.size.y, 0.0, "the club page drew no squad rows")
	assert_lte(squad_row.end.y - screen.body.scroll, screen.body.size.y + 0.5, "the last squad row is still below the fold")
	_key(KEY_PAGEUP)
	assert_lt(screen.body.scroll, screen.body.max_scroll(), "PAGE UP did not come back")
	_key(KEY_HOME)
	assert_eq(screen.body.scroll, 0.0, "HOME did not return to the top")
	game.wiki_host.close()

func test_a_press_and_release_on_the_back_door_closes_the_sheet() -> void:
	game.wiki_host.open_page(TEAM, "ENG-MUN1")
	await get_tree().process_frame
	var screen := _screen()
	screen.queue_redraw()
	var back := Rect2()
	for b in screen.buttons:
		if str(b["id"]) == "back":
			back = b["rect"]
	assert_gt(back.size.x, 40.0, "the sheet drew no back door")
	_click(back.position + back.size * 0.5)
	assert_false(game.wiki_host.is_open(), "a click on the back door did not close the sheet")

func test_the_picker_draws_its_league_door() -> void:
	game.open_select()
	await get_tree().process_frame
	var door := Rect2()
	for b in game.selector.buttons:
		if str(b["id"]) == "league":
			door = b["rect"]
	assert_gt(door.size.x, 40.0, "the fixture sheet has no league door")
	assert_gt(game.selector.button_at(door.position + door.size * 0.5).length(), 0, "the league door is not tappable")
	game.selector.key(KEY_L)
	assert_true(game.wiki_host.is_open(), "the picker's L key did not open the league")
	game.wiki_host.close()
	assert_true(game.select_open, "closing the sheet should return to the picker")
	game._close_select()
	game.paused = true


func test_the_player_page_opens_full_and_its_door_flips_it() -> void:
	Prefs.save_attrs("SIMPLIFIED")
	var who := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	game.wiki_host.open_page(PLAYER, who)
	await get_tree().process_frame
	var screen := _screen()
	assert_true(screen.body.max_scroll() > 0.0, "the player page did not lay out")
	screen.body.queue_redraw()
	await get_tree().process_frame
	var door: Dictionary = {}
	for row in screen.body.rows():
		if str(row.get("k", "")) == "door" and str(row.get("id", "")) == "attrs:FULL":
			door = row
			break
	assert_false(door.is_empty(), "the player page drew no attribute door")
	var door_rect: Rect2 = door["rect"]
	var travel: float = maxf(door_rect.position.y - 80.0, 0.0)
	screen.body.scroll_to(travel)
	await get_tree().process_frame
	var at: Vector2 = screen.body.position + door_rect.position \
		+ Vector2(door_rect.size.x * 0.5, door_rect.size.y * 0.5 - screen.body.scroll)
	assert_eq(screen.body.button_id(at), "attrs:FULL", "the door does not answer its own press")
	screen.click("attrs:FULL")
	assert_eq(Prefs.load_attrs(), "FULL", "the door did not flip the reading")
	await get_tree().process_frame
	var grid: Dictionary = {}
	for row in screen.body.rows():
		if str(row.get("k", "")) == "gridrow":
			grid = row
			break
	assert_false(grid.is_empty(), "the Full reading drew no grid")
	assert_eq(int(grid.get("cols", 0)), TestPanelGrid.columns(screen.body.size.x),
		"the phone grid should stay single-column")
	await get_tree().process_frame
	screen.click("attrs:SIMPLIFIED")
	assert_eq(Prefs.load_attrs(), "SIMPLIFIED", "the door did not flip back")
	Prefs.save_attrs("SIMPLIFIED")
	game.wiki_host.close()


func test_the_league_table_keeps_its_heading_while_the_rows_scroll() -> void:
	game.wiki_host.open_page(LEAGUE, "")
	await get_tree().process_frame
	var screen := _screen()
	var head: Dictionary = {}
	for row in screen.body.rows():
		if str(row.get("k", "")) == "thead":
			head = row
			break
	assert_false(head.is_empty(), "the league page laid out no table heading")
	assert_true(bool(head.get("sticky", false)), "the table heading is still a scrolling row")
	var top: float = screen.body.head_rect(head).position.y
	screen.body.scroll_to(top + 60.0)
	assert_gt(screen.body.scroll, 0.0, "the table did not scroll")
	assert_eq(screen.body.head_rect(head).position.y, 0.0,
		"the heading scrolled away from its rows")
	var deep: float = float(head["table_end"]) - screen.body.size.y
	if deep > 0.0:
		screen.body.scroll_to(deep)
		var pinned: Rect2 = screen.body.head_rect(head)
		assert_gte(pinned.end.y, 0.0, "the heading left the body at the end of its table")
		assert_lte(pinned.position.y, screen.body.size.y, "the heading fell below the body")
	screen.body.scroll_to(0.0)
	game.wiki_host.close()


func test_the_keeper_page_draws_the_glove_grid() -> void:
	Prefs.save_attrs("FULL")
	game.wiki_host.open_page(PLAYER, TestSquad.id_of("ENG-MUN1", "S. Lammens"))
	await get_tree().process_frame
	var screen := _screen()
	var grid: Dictionary = {}
	for row in screen.body.rows():
		if str(row.get("k", "")) == "gridrow":
			grid = row
			break
	assert_false(grid.is_empty(), "the keeper page drew no glove grid")
	assert_eq((grid.get("groups", []) as Array).size(), 1, "the keeper grid is not one glove band")
	assert_eq(int(grid.get("cols", 0)), TestPanelGrid.columns(screen.body.size.x),
		"the phone glove grid should stay single-column")
	screen.body.queue_redraw()
	await get_tree().process_frame
	Prefs.save_attrs("SIMPLIFIED")
	game.wiki_host.close()


func _squad_registration_blocks() -> Array:
	var data := {
		"competition_id": "PL",
		"summary": {
			"competition_id": "PL", "state": "provisional", "association": 20,
			"association_min": -1, "non_local_cap": -1, "non_eu_cap": 3,
			"non_eu": 3, "senior_non_eu": 0, "senior_non_eu_cap": -1,
			"foreign_cap": -1, "foreign": 0, "domestic_min": -1,
			"matchday_foreign_cap": -1, "matchday_non_eu_cap": -1,
			"homegrown_min": 8, "club_trained_min": -1, "roster_min": -1,
			"visa_cap": -1, "salary_cap": -1, "cap_used": 0,
		},
		"reading": {"state": "provisional", "used": 24, "slots": 25,
			"homegrown": 8, "homegrown_min": 8, "projection": {}},
		"blocking": "",
	}
	return WikiTeamRoster.summary_blocks("ENG-MUN1", data)


func _kv_glyph(label: Label) -> Rect2:
	var px: int = label.get_theme_font_size("font_size")
	var font: Font = label.get_theme_font("font")
	return Rect2(label.position.x, label.position.y, label.size.x,
		font.get_ascent(px) + font.get_descent(px))


func _assert_squad_registration(vp: Vector2, want_cols: int) -> void:
	var tag := "%s" % vp
	var width: float = ResponsiveGrid.usable_width(vp)
	var built := WikiBodyLayout.build(_squad_registration_blocks(), width,
		HudLayout.is_compact(vp), false)
	var rows: Array = []
	for raw in built["rows"]:
		var row: Dictionary = raw
		if str(row.get("k", "")) == "kv":
			rows.append(row)
	assert_eq(rows.size(), int(ceil(4.0 / float(want_cols))),
		"the SQUAD registration summary lost a line at %s" % tag)
	assert_eq(int((rows[0] as Dictionary).get("cols", 0)), want_cols,
		"the SQUAD registration summary chose the wrong columns at %s" % tag)
	var summaries: Array = []
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		var rect: Rect2 = row["rect"]
		assert_almost_eq(rect.size.y, WikiBodyLayout.kv_label_h()
			+ WikiBodyLayout.kv_value_line() + WikiBodyLayout.KV_BOTTOM, 0.01,
			"a SQUAD registration summary line lost its measured height at %s" % tag)
		var node := WikiRow.new()
		add_child(node)
		node.size = rect.size
		node.show_row(row, false)
		var items: Array = row["items"]
		var key_top := INF
		var key_glyph_top := INF
		var val_bottom := -INF
		var val_glyph_bottom := -INF
		var own_gaps: Array = []
		for k in range(items.size()):
			var key := node.get_node_or_null("Key%d" % k) as Label
			var val := node.get_node_or_null("Val%d" % k) as Label
			assert_not_null(key, "the SQUAD summary lost key %d at %s" % [k, tag])
			assert_not_null(val, "the SQUAD summary lost value %d at %s" % [k, tag])
			if key == null or val == null:
				continue
			assert_eq(key.text, str((items[k] as Array)[0]),
				"a SQUAD summary key drifted at %s" % tag)
			assert_eq(val.text, str((items[k] as Array)[1]),
				"a SQUAD summary value drifted at %s" % tag)
			for label in [key, val]:
				assert_gte(label.position.y, -0.01,
					"a SQUAD summary label starts above its row at %s" % tag)
				assert_lte(label.position.y + label.size.y, rect.size.y + 0.01,
					"a SQUAD summary label runs out of its row at %s" % tag)
			var key_glyph := _kv_glyph(key)
			var val_glyph := _kv_glyph(val)
			key_top = minf(key_top, rect.position.y + key.position.y)
			key_glyph_top = minf(key_glyph_top, rect.position.y + key_glyph.position.y)
			val_bottom = maxf(val_bottom,
				rect.position.y + val.position.y + val.size.y)
			val_glyph_bottom = maxf(val_glyph_bottom, rect.position.y + val_glyph.end.y)
			own_gaps.append(val_glyph.position.y - key_glyph.end.y)
		if i > 0:
			var prev_rect: Rect2 = (rows[i - 1] as Dictionary)["rect"]
			assert_lte(prev_rect.end.y, rect.position.y + 0.01,
				"consecutive SQUAD summary lines overlap at %s" % tag)
			var prev: Dictionary = summaries[i - 1]
			assert_gte(key_top, float(prev["val_bottom"]) + 8.0 - 0.01,
				"the SQUAD summary lost its interline 8-unit clear at %s" % tag)
			var prev_gap: float = key_glyph_top - float(prev["val_glyph_bottom"])
			assert_gte(prev_gap, 10.0 - 0.01,
				"the previous SQUAD summary value sits too close at %s" % tag)
			for gap in own_gaps:
				assert_lt(float(gap), prev_gap,
					"a SQUAD summary label sits nearer the previous value at %s" % tag)
		summaries.append({"val_bottom": val_bottom, "val_glyph_bottom": val_glyph_bottom})
		node.queue_free()


func test_the_club_squad_registration_summary_keeps_its_rows_apart() -> void:
	var blocks := _squad_registration_blocks()
	assert_eq(str((blocks[0] as Dictionary).get("k", "")), "kv",
		"the SQUAD registration summary is not a kv block")
	var labels: Array = []
	for raw in (blocks[0] as Dictionary).get("items", []):
		labels.append(str((raw as Array)[0]))
	assert_eq(labels, ["LIST STATUS", "SLOTS", "HOMEGROWN", "NON-EU"],
		"the SQUAD registration summary lost its attention lines")
	_assert_squad_registration(Vector2(1600, 900), 3)
	_assert_squad_registration(Vector2(411, 914), 1)
	_assert_squad_registration(Vector2(913, 411), 1)


func test_the_club_wiki_title_flag_uses_the_heading_helper() -> void:
	game.dev.ui_scale = 1.0
	game._sync_overlay_scale()
	game.wiki_host.open_page(TEAM, "ENG-MUN1")
	await get_tree().process_frame
	var screen := _screen()
	assert_false(WikiHeader.compact(screen), "the club wiki header stayed compact")
	var title := str(screen.page_data.get("title", ""))
	var title_px: float = float(UiTypography.size(&"display"))
	var font: Font = screen.f_bold
	var flag_node: TextureRect = null
	var title_label: Label = null
	for child in screen.chrome.get_children():
		if child is TextureRect and (child as TextureRect).visible:
			flag_node = child as TextureRect
		elif child is Label and (child as Label).text == title and title_label == null:
			title_label = child as Label
	assert_not_null(flag_node, "the club wiki title lost its flag")
	assert_not_null(title_label, "the club wiki title label went missing")
	assert_almost_eq(flag_node.size.y, EntityLabel.heading_flag_size(title_px).y, 0.01,
		"the wiki title flag ignored the shared heading flag helper")
	var baseline: float = title_label.position.y + font.get_ascent(int(title_px))
	assert_almost_eq(flag_node.position.y + flag_node.size.y * 0.5,
		baseline - font.get_ascent(int(title_px)) * 0.5, 0.01,
		"the wiki title flag left the display cap box")
	assert_gte(title_label.position.x - (flag_node.position.x + flag_node.size.x), 8.0,
		"the wiki title flag lost its heading gap before the accent bars")
	game.wiki_host.close()
	game.dev.ui_scale = 4.0
	game._sync_overlay_scale()
