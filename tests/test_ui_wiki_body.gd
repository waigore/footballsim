extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]


func _body(vp: Vector2, touch: bool = false) -> WikiBody:
	var body := WikiBody.new()
	body.size = vp
	body.touch = touch
	add_child(body)
	return body


func _league_rows(body: WikiBody, compact: bool) -> Array:
	body.set_page(WikiModel.page(WikiModel.LEAGUE, ""), compact)
	return body.rows()


func test_a_row_renders_as_controls_without_a_draw() -> void:
	var body := _body(DESKTOP)
	var rows := _league_rows(body, false)
	assert_gt(rows.size(), 0, "the league page laid out no rows")
	await get_tree().process_frame
	var painted := 0
	for node in body._pool.items:
		if (node as Control).visible:
			painted += 1
	assert_gt(painted, 4, "the body pooled no visible row controls")
	body.queue_free()


func test_every_row_kind_builds_its_own_children() -> void:
	var row := WikiRow.new()
	add_child(row)
	row.size = Vector2(600.0, 24.0)
	for sample in [
		{"k": "section", "text": "LEAGUE TABLE"},
		{"k": "note", "text": "No results yet."},
		{"k": "kv", "items": [["POSITION", "1", true], ["POINTS", "30", false]], "cols": 2},
		{"k": "bar", "label": "PRESS", "value": 0.6},
		{"k": "chip", "text": "ARSENAL", "accent": "#ff0000", "target": {"page": "team", "id": "ENG-ARS1"}},
		{"k": "thead", "cols": ["#", "CLUB"], "widths": [0.2, 0.8], "text_cols": [1]},
		{"k": "trow", "cells": ["1", "Arsenal"], "widths": [0.2, 0.8], "text_cols": [1],
			"index": 0, "target": {"page": "team", "id": "ENG-ARS1"}},
		{"k": "gridrow", "groups": [{"title": "TECHNIQUE", "cells": [["PASSING", "80"]]}],
			"cols": 1, "row_h": 22.0},
		{"k": "door", "text": "FULL", "accent": "#ff0000", "on": true},
	]:
		row.size = Vector2(600.0, 96.0 if str(sample["k"]) == "gridrow" else 24.0)
		row.show_row(sample, false)
		assert_gt(row.get_child_count(), 0, "a %s row built no children" % str(sample["k"]))
	row.queue_free()


func test_a_followed_club_renders_gold() -> void:
	var row := WikiRow.new()
	add_child(row)
	row.followed = {"ENG-ARS1": true}
	row.size = Vector2(600.0, 22.0)
	row.show_row({
		"k": "trow", "cells": ["1", "Arsenal"], "widths": [0.2, 0.8], "text_cols": [1],
		"index": 0, "club_cell": 1, "target": {"page": "team", "id": "ENG-ARS1"},
	}, false)
	var found_gold := false
	for node in row.get_children():
		if node is Label and (node as Label).text == "Arsenal":
			if (node as Label).get_theme_color("font_color").is_equal_approx(UiTheme.color(&"gold")):
				found_gold = true
	assert_true(found_gold, "the followed club did not render in gold")
	row.followed = {}
	row.show_row({
		"k": "trow", "cells": ["1", "Arsenal"], "widths": [0.2, 0.8], "text_cols": [1],
		"index": 0, "club_cell": 1, "target": {"page": "team", "id": "ENG-ARS1"},
	}, false)
	for node in row.get_children():
		if node is Label and (node as Label).text == "Arsenal":
			assert_false((node as Label).get_theme_color("font_color").is_equal_approx(
				UiTheme.color(&"gold")), "an unfollowed club kept the gold ink")
	row.queue_free()


func _row_text(node: Control) -> String:
	for child in node.get_children():
		if child is Label:
			var text := (child as Label).text
			if text.begins_with("R"):
				return text
	return ""


func _painted_row_texts(body: WikiBody) -> Array:
	var out: Array = []
	for node in body._pool.items:
		var control := node as Control
		if not control.visible:
			continue
		var text := _row_text(control)
		if text != "":
			out.append(text)
	return out


func _visible_row_texts(body: WikiBody) -> Array:
	var out: Array = []
	for row in body.rows():
		if str(row.get("k", "")) != "trow":
			continue
		var rect: Rect2 = row["rect"]
		var top: float = rect.position.y - body.scroll
		if top + rect.size.y < 0.0 or top > body.size.y:
			continue
		out.append(str((row["cells"] as Array)[0]))
	return out


func test_a_scrolled_body_reassigns_pooled_rows_without_stale_content() -> void:
	var body := _body(PHONE, true)
	var rows: Array = []
	for i in range(24):
		rows.append({"cells": ["R%d" % i], "target": {"page": WikiModel.TEAM, "id": "C%d" % i}})
	body.set_page({"blocks": [{"k": "table", "cols": ["CLUB"], "widths": [1.0],
		"text_cols": [0], "rows": rows}]}, true)
	await get_tree().process_frame
	assert_gt(body.max_scroll(), 0.0, "the phone table did not scroll")
	var before := _painted_row_texts(body)
	body.scroll_to(body.max_scroll())
	await get_tree().process_frame
	var expected := _visible_row_texts(body)
	var painted := _painted_row_texts(body)
	assert_ne(before, painted, "scrolling did not move the pooled rows")
	assert_eq(painted, expected, "a scrolled body kept a stale row in its pool")
	body.queue_free()


func _visible_node_text(body: WikiBody) -> Array:
	var out: Array = []
	for node in body._pool.items:
		var control := node as Control
		if not control.visible:
			continue
		var texts: Array = []
		for child in control.get_children():
			if child is Label:
				texts.append((child as Label).text)
		out.append(texts)
	return out


func test_a_scrolled_club_page_keeps_its_snapshot_and_chart() -> void:
	var body := _body(PHONE, true)
	body.set_page(WikiModel.page(WikiModel.TEAM, "ENG-MUN1"), true)
	await get_tree().process_frame
	var before := _visible_node_text(body)
	assert_gt(before.size(), 0, "the club page painted no rows")
	var travel := body.max_scroll()
	assert_gt(travel, 0.0, "the club page has nowhere to scroll")
	for step in [0.25, 0.5, 0.75, 1.0]:
		body.scroll_to(travel * float(step))
		await get_tree().process_frame
	for step in [0.75, 0.5, 0.25, 0.0]:
		body.scroll_to(travel * float(step))
		await get_tree().process_frame
	var after := _visible_node_text(body)
	assert_eq(after, before, "a scrolled club page kept stale snapshot text")
	var flat := str(after)
	assert_eq(flat.count("CAPACITY"), 1, "the snapshot repeated CAPACITY after a scroll")
	assert_eq(flat.count("FORMATION"), 1, "the snapshot repeated FORMATION after a scroll")
	assert_true(flat.contains("19th"), "the position chart went blank after a scroll")
	body.queue_free()


func test_a_sticky_head_stays_pinned_while_the_table_scrolls() -> void:
	var body := _body(PHONE)
	body.set_page(WikiModel.page(WikiModel.LEAGUE, ""), true)
	assert_gt(body.max_scroll(), 0.0, "the phone league page should scroll")
	await get_tree().process_frame
	var head := {}
	for row in body.rows():
		if str(row.get("k", "")) == "thead":
			head = row
			break
	assert_false(head.is_empty(), "the league page laid out no heading")
	body.scroll_to(float(head["table_end"]) - 40.0)
	var pinned := body.head_rect(head)
	assert_gte(pinned.position.y, -0.01, "the pinned heading left the top of the body")
	assert_lte(pinned.position.y, body.size.y, "the heading fell below the window")
	body.queue_free()


func test_the_strip_renders_its_chips_as_controls() -> void:
	var strip := WikiStripRow.new()
	add_child(strip)
	var chips := WikiPageStrip.items(WikiModel.page(WikiModel.LEAGUE, ""))
	var built := WikiPageStrip.layout(UiTheme.bold(), 600.0, chips)
	strip.settle(built["rects"], chips, bool(built["short"]), 0.0, 600.0, {}, Vector2(-1000, -1000))
	var visible := 0
	for node in strip._pool.items:
		if (node as Control).visible:
			visible += 1
	assert_gt(visible, 2, "the strip pooled no visible chips")
	strip.queue_free()


func test_the_chrome_view_clears_between_frames() -> void:
	var view := WikiChromeView.new()
	add_child(view)
	view.begin()
	view.fill(Rect2(0, 0, 100, 100), Color.BLACK)
	view.label(Vector2(10, 20), "TITLE", 12, true, Color.WHITE)
	view.end()
	assert_true((view._fills.items[0] as Control).visible, "a frame's fill was hidden")
	view.begin()
	view.end()
	assert_false((view._fills.items[0] as Control).visible, "the next frame kept a stale fill")
	assert_false((view._labels.items[0] as Control).visible, "the next frame kept a stale label")
	view.queue_free()


func test_a_table_without_widths_splits_evenly() -> void:
	var built := WikiBodyLayout.build([{
		"k": "table", "cols": ["A", "B", "C", "D"],
		"rows": [{"cells": ["1", "2", "3", "4"]}],
	}], 400.0, false, false)
	var head := {}
	for row in built["rows"]:
		if str(row.get("k", "")) == "thead":
			head = row
	assert_false(head.is_empty(), "the table laid out no heading")
	assert_eq((head["widths"] as Array).size(), 4, "the widths did not match the columns")
	assert_almost_eq(float((head["widths"] as Array)[0]), 0.25, 0.001, "columns did not split evenly")


func test_the_screen_chrome_renders_buttons_and_lines_as_controls() -> void:
	var wiki = load("res://scripts/ui/wiki_screen.gd").new()
	wiki.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(wiki)
	await get_tree().process_frame
	wiki.touch = false
	wiki.open(WikiModel.LEAGUE, "")
	await get_tree().process_frame
	wiki.refresh_chrome()
	var view: WikiChromeView = wiki.chrome
	assert_gt(view._panels.size(), 0, "the chrome drew no door panels")
	var saw_back := false
	for b in wiki.buttons:
		if str(b["id"]) == "back":
			saw_back = true
	assert_true(saw_back, "the chrome registered no back door")
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	wiki.refresh_chrome()
	assert_gt(view._labels.size(), 0, "the club header drew no labels")
	wiki.queue_free()


func test_the_compile_bar_renders_as_a_control() -> void:
	var view := WikiChromeView.new()
	add_child(view)
	view.begin()
	view.line(Vector2(10, 20), Vector2(100, 20), Color.WHITE, 1.0)
	view.end()
	assert_true((view._fills.items[0] as Control).visible, "the line fill was hidden")
	view.queue_free()


func test_the_body_and_rows_paint_nothing_by_hand() -> void:
	for path in ["res://scripts/ui/wiki_body.gd", "res://scripts/ui/wiki_body_layout.gd",
			"res://scripts/ui/wiki_header.gd", "res://scripts/ui/wiki_chrome.gd",
			"res://scripts/ui/wiki_chrome_view.gd", "res://scripts/ui/wiki_strip_row.gd",
			"res://scripts/ui/wiki_text.gd", "res://ui/components/wiki_row.gd",
			"res://ui/components/wiki_strip_chip.gd"]:
		var text := FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s did not load" % path)
		assert_eq(text.find("func _draw("), -1, "%s still owns a _draw" % path)
		assert_eq(text.find("draw_rect"), -1, "%s still draws rectangles" % path)
		assert_eq(text.find("draw_string"), -1, "%s still draws strings" % path)


func test_a_node_pool_grows_reuses_and_hides() -> void:
	var host := Control.new()
	add_child(host)
	var pool := WikiNodePool.new(host, "Row", WikiNodePool.Kind.ROW)
	var first := pool.take(0)
	assert_true(first == pool.take(0), "the pool built a second node for the same slot")
	assert_eq(host.get_child_count(), 1, "the pool added more than one child")
	pool.take(2)
	assert_eq(pool.size(), 3, "the pool did not grow to the asked slot")
	assert_eq((pool.items[2] as Control).name, "Row2", "the pool lost its name prefix")
	(pool.items[2] as Control).visible = true
	pool.hide_from(1)
	assert_false((pool.items[2] as Control).visible, "the pool kept a stripped node visible")
	host.queue_free()


func test_a_front_pool_stacks_new_nodes_below_the_rest() -> void:
	var host := Control.new()
	add_child(host)
	var pool := WikiNodePool.new(host, "Bg", WikiNodePool.Kind.RECT, true)
	pool.take(0)
	var second := pool.take(1)
	assert_eq(host.get_child(0), second, "a front pool did not push the newest first")
	assert_true((second as ColorRect).mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"a pooled fill catches the pointer")
	host.queue_free()


func test_the_layout_maps_a_table_row_to_its_date_cells() -> void:
	var built := WikiBodyLayout.build([{
		"k": "table", "cols": ["DATE", "CLUB"], "text_cols": [1],
		"rows": [{
			"cells": ["1 AUG", "Arsenal"], "dates": {0: "2026-08-01"},
			"target": {"page": WikiModel.TEAM, "id": "ENG-ARS1"},
		}],
	}], 400.0, false, false)
	var row := {}
	for r in built["rows"]:
		if str(r.get("k", "")) == "trow":
			row = r
	assert_false(row.is_empty(), "the table laid out no body row")
	var zones := WikiBodyLayout.date_zones(row, 40.0)
	assert_eq(zones.size(), 1, "the dated cell did not map to one zone")
	assert_eq(str(zones[0]["date"]), "2026-08-01", "the zone lost its date")
	assert_almost_eq((zones[0]["rect"] as Rect2).position.y, 42.0, 0.001,
		"the zone did not ride the scroll")
	var chips := WikiBodyLayout.build([{
		"k": "chips",
		"items": [{"text": "ARSENAL", "target": {"page": WikiModel.TEAM, "id": "ENG-ARS1"}}],
	}], 400.0, false, false)
	var chip: Dictionary = chips["rows"][0]
	var named := WikiBodyLayout.name_zones(chip, chip["rect"])
	assert_eq(named.size(), 1, "a club chip did not map to a name zone")
	assert_eq(str(named[0]["id"]), "ENG-ARS1", "the zone lost its club")
