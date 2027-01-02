extends GdToolsTest


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir("cache_ui_wiki_body")
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]
const KV_GEOMETRY_VIEWPORTS := [Vector2(1600, 900), Vector2(1280, 720), Vector2(1024, 600),
	Vector2(913, 411), Vector2(411, 914)]
const WIKI := "scripts/ui/wiki_text.gd"

const REUSERS := [
	"scripts/ui/cup_list.gd",
	"scripts/ui/cup_tie_list.gd",
	"scripts/ui/leaf_text.gd",
	"scripts/ui/league_panel_view.gd",
	"scripts/ui/result_event_line.gd",
	"scripts/ui/result_event_list.gd",
	"scripts/ui/result_labels.gd",
]

const LEAVES := [
	"scripts/ui/leaf_text.gd",
]

const CALLERS := [
	"scripts/ui/cup_card.gd",
	"scripts/ui/cup_tie_card.gd",
	"scripts/ui/pre_match_view.gd",
	"scripts/ui/pre_match_side.gd",
	"scripts/ui/picker_view.gd",
	"scripts/ui/table_row.gd",
	"ui/components/plan_row.gd",
]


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
	var body := _body(Vector2(913.0, 900.0), true)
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
	assert_eq(flat.count("PREFERRED"), 1, "the snapshot repeated PREFERRED after a scroll")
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


func test_wiki_body_adds_one_24_gap_only_when_overflowing() -> void:
	var body := _body(PHONE)
	body.set_page(WikiModel.page(WikiModel.LEAGUE, ""), true)
	var raw := body._raw_height
	assert_gt(body.max_scroll(), 0.0, "the phone league page did not overflow")
	assert_almost_eq(body.content_height(), raw + 24.0, 0.01,
		"an overflowing wiki body did not add one exact 24-unit gap")
	body.queue_free()
	var exact := _body(Vector2(800.0, 10.0))
	exact.set_page({"blocks": [{"k": "note", "text": "One row."}]}, true)
	var raw_exact := exact._raw_height
	exact.size = Vector2(800.0, raw_exact)
	exact._sync()
	assert_almost_eq(exact.content_height(), raw_exact, 0.01,
		"an exact-fit wiki body added trailing pad")
	assert_eq(exact.max_scroll(), 0.0, "an exact-fit wiki body started scrolling")
	exact.size = Vector2(800.0, raw_exact + 40.0)
	exact._sync()
	assert_almost_eq(exact.content_height(), raw_exact, 0.01,
		"a short wiki body added trailing pad")
	assert_eq(exact.max_scroll(), 0.0, "a short wiki body started scrolling")
	exact.queue_free()


func test_resizing_the_body_across_the_overflow_threshold_recomputes_and_clamps() -> void:
	var body := _body(PHONE)
	body.set_page(WikiModel.page(WikiModel.LEAGUE, ""), true)
	var raw := body._raw_height
	body.scroll_to(body.max_scroll())
	assert_gt(body.scroll, 0.0, "the phone page never scrolled")
	body.size = Vector2(PHONE.x, raw + 80.0)
	body._sync()
	assert_eq(body.max_scroll(), 0.0, "the grown body kept a scroll range")
	assert_eq(body.scroll, 0.0, "the grown body did not clamp the scroll offset")
	assert_almost_eq(body.content_height(), raw, 0.01,
		"the fitting body kept trailing pad after resize")
	body.size = Vector2(PHONE.x, raw * 0.5)
	body._sync()
	assert_gt(body.max_scroll(), 0.0, "the shrunk body did not overflow")
	assert_almost_eq(body.content_height(), raw + 24.0, 0.01,
		"the resized overflowing body did not recompute the padded extent")
	body.scroll_to(body.max_scroll())
	var before := body.scroll
	body.size = Vector2(PHONE.x, raw * 0.7)
	body._sync()
	assert_lt(body.scroll, before, "shrinking clamp did not reduce the scroll offset")
	assert_lte(body.scroll, body.max_scroll(), "the resized body scrolled past its end")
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
			"res://scripts/ui/wiki_header.gd", "res://scripts/ui/wiki_header_paint.gd",
			"res://scripts/ui/wiki_chrome.gd",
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
	var zones := WikiTableLayout.date_zones(row, 40.0)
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


func test_the_body_layout_builds_every_chart_block_kind() -> void:
	var built := WikiBodyLayout.build([
		{"k": "radar", "height": 200.0},
		{"k": "radarlegend", "legend": [{"label": "PRESS"}, {"label": "TEMPO"}]},
		{"k": "spark", "points": [1.0, 2.0, 3.0]},
		{"k": "curve", "history": [1.0, 2.0], "projection": [], "current": [], "peak": 4.0,
			"label": "CAREER"},
	], 300.0, false, false)
	var rows: Array = built["rows"]
	var radar: Dictionary = rows[0]
	assert_eq(str(radar["k"]), "radar", "a radar block changed kind")
	assert_almost_eq((radar["rect"] as Rect2).size.y, 200.0, 0.01,
		"a radar block ignored its height")
	assert_eq(str((rows[1] as Dictionary)["k"]), "radarlegend", "a radar legend changed kind")
	assert_eq(((rows[1] as Dictionary)["legend"] as Array).size(), 2,
		"a radar legend lost items")
	assert_eq(str((rows[2] as Dictionary)["k"]), "spark", "a spark block changed kind")
	assert_almost_eq(((rows[2] as Dictionary)["rect"] as Rect2).size.y,
		WikiBodyLayout.SPARK_H, 0.01, "a spark block left its height")
	assert_eq(str((rows[3] as Dictionary)["k"]), "curve", "a curve block changed kind")
	assert_almost_eq(((rows[3] as Dictionary)["rect"] as Rect2).size.y,
		WikiBodyLayout.CURVE_H, 0.01, "a curve block left its height")
	assert_gte(float(built["height"]), 200.0 + WikiBodyLayout.SPARK_H,
		"chart rows overlap")


func test_the_body_layout_delegates_its_block_families() -> void:
	var body := FileAccess.get_file_as_string("res://scripts/ui/wiki_body_layout.gd")
	assert_false(body.is_empty(), "the body layout did not load")
	for helper in ["static func _append_kv(", "static func _append_curve(",
			"static func _append_door("]:
		assert_eq(body.find(helper), -1, "WikiBodyLayout still owns %s" % helper)
	var kv := FileAccess.get_file_as_string("res://scripts/ui/wiki_kv_layout.gd")
	assert_true(kv.contains("static func append_kv("), "WikiKvLayout lost kv layout")
	assert_true(kv.contains("static func append_facts("), "WikiKvLayout lost facts layout")
	var chart := FileAccess.get_file_as_string("res://scripts/ui/wiki_chart_layout.gd")
	assert_true(chart.contains("static func append_curve_group("),
		"WikiChartLayout lost curve group layout")
	var block := FileAccess.get_file_as_string("res://scripts/ui/wiki_block_layout.gd")
	assert_true(block.contains("static func append_door("), "WikiBlockLayout lost door layout")


func test_wiki_text_owns_the_ascent_read() -> void:
	var text := FileAccess.get_file_as_string(WIKI)
	assert_false(text.is_empty(), "the shared text module did not load")
	assert_true(text.contains("static func ascent("),
		"the shared text module lost the ascent read")
	for path in REUSERS:
		var copy := FileAccess.get_file_as_string(path)
		assert_false(copy.is_empty(), "%s did not load" % path)
		assert_eq(copy.find("font.get_ascent("), -1,
			"%s still reads the baseline itself" % path)


func test_the_raw_label_factories_are_retired() -> void:
	for path in ["scripts/ui/cup_list.gd", "scripts/ui/cup_tie_list.gd"]:
		var copy := FileAccess.get_file_as_string(path)
		assert_eq(copy.find("func _label("), -1, "%s still copies a label factory" % path)
	var panel := FileAccess.get_file_as_string("scripts/ui/league_panel_view.gd")
	assert_true(panel.contains("WikiText.label(self,"), "the panel stopped pooling its text")
	var event := FileAccess.get_file_as_string("scripts/ui/result_event_line.gd")
	assert_true(event.contains("WikiText.new_label("), "the event line stopped pooling its text")


func test_the_ascent_reads_the_font() -> void:
	var label := WikiText.new_label(12, true, UiTheme.color(&"text"))
	add_child(label)
	var font: Font = label.get_theme_font("font")
	assert_not_null(font, "the probe label lost its font")
	assert_almost_eq(WikiText.ascent(label, 12), font.get_ascent(12), 0.01,
		"the ascent ignored the font")
	label.queue_free()


func test_the_delegated_label_keeps_its_shape() -> void:
	var result := ResultLabels.label("Score", 11, true, UiTheme.color(&"gold"))
	assert_eq(result.name, "Score", "the result label lost its name")
	assert_eq(result.vertical_alignment, VERTICAL_ALIGNMENT_TOP, "the result label lost its valign")
	assert_true(result.clip_text, "the result label stopped clipping")
	assert_eq(result.mouse_filter, Control.MOUSE_FILTER_IGNORE,
		"the result label started catching the mouse")
	assert_eq(result.get_theme_color("font_color"), UiTheme.color(&"gold"),
		"the result label lost its ink")
	result.free()
	var leaf := LeafText.label("Probe", 12, HORIZONTAL_ALIGNMENT_RIGHT, true)
	assert_eq(leaf.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "the leaf lost its align")
	assert_eq(leaf.vertical_alignment, VERTICAL_ALIGNMENT_TOP, "the leaf lost its valign")
	assert_eq(leaf.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the leaf took the mouse")
	leaf.free()


func test_the_pooled_leaf_text_is_the_only_copy() -> void:
	var text := FileAccess.get_file_as_string(LEAVES[0])
	assert_false(text.is_empty(), "the leaf text module did not load")
	for helper in ["static func label(", "static func place(", "static func place_right("]:
		assert_true(text.contains(helper), "the leaf text module lost %s" % helper)


func test_no_leaves_reach_into_the_shared_text_helpers() -> void:
	for path in CALLERS:
		var text := FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s did not load" % path)
		for helper in ["func _label(", "func _place(", "func _place_right("]:
			assert_eq(text.find(helper), -1, "%s still copies %s" % [path, helper])


func test_the_pooled_label_keeps_the_leaf_shape() -> void:
	var leaf := LeafText.label("Probe", 12, HORIZONTAL_ALIGNMENT_RIGHT, true)
	assert_eq(leaf.name, "Probe", "the label lost its name")
	assert_eq(leaf.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "the label lost its align")
	assert_eq(leaf.vertical_alignment, VERTICAL_ALIGNMENT_TOP, "the label lost its valign")
	assert_true(leaf.clip_text, "the label stopped clipping")
	assert_eq(leaf.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the label started catching the mouse")
	assert_eq(leaf.get_theme_font_size("font_size"), 12, "the label lost its size")
	assert_not_null(leaf.get_theme_font("font"), "the label lost its font")
	leaf.free()


func test_the_pooled_place_sits_the_baseline_on_the_font() -> void:
	var leaf := LeafText.label("Probe", 12, HORIZONTAL_ALIGNMENT_LEFT, false)
	add_child(leaf)
	LeafText.place(leaf, Vector2(20.0, 40.0), 12, 100.0)
	var ascent: float = leaf.get_theme_font("font").get_ascent(12)
	assert_almost_eq(leaf.position.x, 20.0, 0.01, "the leaf left its baseline column")
	assert_almost_eq(leaf.position.y, 40.0 - ascent, 0.01, "the leaf ignored the font ascent")
	assert_almost_eq(leaf.size.x, 100.0, 0.01, "the leaf ignored its width")
	LeafText.place_right(leaf, Vector2(200.0, 40.0), 12)
	var width: float = leaf.size.x
	assert_almost_eq(
		leaf.position.x + width, 200.0 + 6.0, 0.01, "the leaf ignored its right edge"
	)
	assert_almost_eq(leaf.position.y, 40.0 - ascent, 0.01, "the right leaf ignored the ascent")
	LeafText.place(leaf, Vector2(20.0, 40.0), 12, -30.0)
	assert_eq(leaf.size.x, 1.0, "the leaf grew past its column")
	var blank := Label.new()
	blank.name = "Blank"
	blank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	blank.clip_text = true
	blank.mouse_filter = Control.MOUSE_FILTER_STOP
	blank.add_theme_font_size_override("font_size", 12)
	LeafText.place(blank, Vector2(20.0, 40.0), 9, 50.0)
	assert_eq(blank.size.x, 50.0, "the defaulted leaf lost its column")
	LeafText.place_right(blank, Vector2(80.0, 40.0), 9)
	assert_almost_eq(
		blank.position.x + blank.size.x, 86.0, 0.01, "the defaulted leaf lost its right edge"
	)
	blank.free()
	leaf.queue_free()


func test_a_long_note_wraps_without_truncation() -> void:
	var text := AcademyGradeEffects.what_changes()
	var wide := WikiBodyLayout.build([{"k": "note", "text": text}], 1200.0, false)
	var narrow := WikiBodyLayout.build([{"k": "note", "text": text}], 260.0, true)
	var wide_h: float = ((wide["rows"][0] as Dictionary)["rect"] as Rect2).size.y
	var narrow_h: float = ((narrow["rows"][0] as Dictionary)["rect"] as Rect2).size.y
	assert_eq(wide_h, WikiBodyLayout.NOTE_H, "a fitting note should keep the one-line height")
	assert_gt(narrow_h, WikiBodyLayout.NOTE_H, "a long note on a phone did not grow")
	var note_row := WikiRow.new()
	add_child(note_row)
	note_row.size = Vector2(260.0, narrow_h)
	note_row.show_row(narrow["rows"][0], false)
	var label := note_row.get_node("Label") as Label
	assert_eq(label.text, text, "the note was truncated")
	assert_false(label.text.ends_with("…"), "the note kept an ellipsis")
	assert_eq(label.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART, "the note does not wrap")
	assert_false(label.clip_text, "the note clips")
	assert_gte(label.size.y, narrow_h - 3.0, "the note label is shorter than its row")
	note_row.queue_free()


func test_wrapped_grade_and_effect_blocks_build_full_labels() -> void:
	var facilities_desc := AcademyGradeEffects.description("facilities")
	var coaching_desc := AcademyGradeEffects.description("coaching")
	var mentoring_desc := AcademyGradeEffects.description("mentoring")
	var blocks := [
		{"k": "kv", "wrap": true, "stack_compact": true, "items": [
			["FACILITIES", "4 / 5 · GOOD", true, facilities_desc],
			["COACHING", "3 / 5 · AVERAGE", true, coaching_desc],
			["MENTORING", "2 / 5 · BASIC", true, mentoring_desc],
		]},
		{"k": "facts", "items": [
			{"label": "GROWTH SPEED", "value": "7.5% faster than average"},
			{"label": "NEW YOUTH POTENTIAL",
				"value": "Usually +11 to +15 above start (~2.7% chance of a rare elite prospect, cap 99)"},
		]},
	]
	var desktop := WikiBodyLayout.build(blocks, 1552.0, false)
	var compact := WikiBodyLayout.build(blocks, 360.0, true)
	var desktop_kv := {}
	for raw in desktop["rows"]:
		if str((raw as Dictionary).get("k", "")) == "kv":
			desktop_kv = raw
	assert_eq(int(desktop_kv.get("cols", 0)), 3, "desktop grades should be three columns")
	var grade_row := WikiRow.new()
	add_child(grade_row)
	grade_row.size = (desktop_kv["rect"] as Rect2).size
	grade_row.show_row(desktop_kv, false)
	var desc_label := grade_row.get_node("Desc0") as Label
	assert_eq(desc_label.text, facilities_desc, "a desktop grade description was cut")
	assert_eq(desc_label.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART,
		"a desktop grade description does not wrap")
	assert_false(desc_label.clip_text, "a desktop grade description clips")
	grade_row.queue_free()
	var stacked: Array = []
	for raw in compact["rows"]:
		if str((raw as Dictionary).get("k", "")) == "kv":
			stacked.append(raw)
	assert_eq(stacked.size(), 3, "compact grades should stack one per row")
	var stacked_row := WikiRow.new()
	add_child(stacked_row)
	stacked_row.size = (stacked[0] as Dictionary)["rect"].size
	stacked_row.show_row(stacked[0], false)
	var title := stacked_row.get_node("Key0") as Label
	assert_eq(title.text, "FACILITIES · 4 / 5 · GOOD", "the stacked grade title drifted")
	var stacked_desc := stacked_row.get_node("Desc0") as Label
	assert_eq(stacked_desc.text, facilities_desc, "the stacked description was cut")
	assert_gte(stacked_desc.position.y, title.size.y - 0.5,
		"the stacked description overlaps its title")
	stacked_row.queue_free()
	var youth_fact := {}
	for raw in desktop["rows"]:
		var row: Dictionary = raw
		if str(row.get("k", "")) == "fact" and str(row.get("label", "")) == "NEW YOUTH POTENTIAL":
			youth_fact = row
	assert_false(youth_fact.is_empty(), "the facts block lost a row")
	var fact_row := WikiRow.new()
	add_child(fact_row)
	fact_row.size = (youth_fact["rect"] as Rect2).size
	fact_row.show_row(youth_fact, false)
	var value := fact_row.get_node("Value") as Label
	assert_eq(value.text,
		"Usually +11 to +15 above start (~2.7% chance of a rare elite prospect, cap 99)",
		"the effect value was cut")
	assert_eq(value.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART, "the effect value does not wrap")
	assert_false(value.clip_text, "the effect value clips")
	fact_row.queue_free()
	var compact_fact := {}
	for raw in compact["rows"]:
		var row: Dictionary = raw
		if str(row.get("k", "")) == "fact" and str(row.get("label", "")) == "NEW YOUTH POTENTIAL":
			compact_fact = row
	assert_false(compact_fact.is_empty(), "the compact facts block lost a row")
	var compact_fact_row := WikiRow.new()
	add_child(compact_fact_row)
	compact_fact_row.size = (compact_fact["rect"] as Rect2).size
	compact_fact_row.show_row(compact_fact, false)
	var compact_label := compact_fact_row.get_node("Label") as Label
	var compact_value := compact_fact_row.get_node("Value") as Label
	assert_eq(compact_label.text, "NEW YOUTH POTENTIAL", "the compact effect label drifted")
	assert_eq(compact_value.text,
		"Usually +11 to +15 above start (~2.7% chance of a rare elite prospect, cap 99)",
		"the compact effect value was cut")
	assert_gte(compact_value.position.y, compact_label.size.y - 0.5,
		"the compact effect value overlaps its label")
	assert_almost_eq(compact_value.size.x, compact_fact_row.size.x, 0.5,
		"the compact effect value is not full width")
	compact_fact_row.queue_free()


func test_the_kv_grid_and_curves_follow_the_responsive_grid() -> void:
	var items: Array = []
	for i in range(7):
		items.append(["KEY %d" % i, "VALUE %d" % i, false])
	var groups: Array = []
	for i in range(7):
		groups.append({"title": "GROUP %d" % i, "cells": [["A", "1"], ["B", "2"]]})
	var blocks: Array = [
		{"k": "kv", "items": items},
		{"k": "grid", "cols": 3, "groups": groups},
	]
	for i in range(4):
		blocks.append({"k": "curve", "mini": true, "title": "CURVE %d" % i,
			"history": [], "projection": [], "current": [], "label": "", "accent": ""})
	var viewports := [Vector2(1600, 900), Vector2(1649, 900), Vector2(1280, 720),
		Vector2(1024, 600), Vector2(913, 411), Vector2(411, 914)]
	var expected := [3, 3, 2, 2, 1, 1]
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestPanelGrid.sync(density)
		var row: Array = []
		for vi in range(viewports.size()):
			var vp: Vector2 = viewports[vi]
			var grid := TestPanelGrid.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			var width := float(grid["usable_w"])
			assert_eq(cols, int(expected[vi]), "wiki columns drifted at %s" % vp)
			var built := WikiBodyLayout.build(blocks, width, false, false)
			var kv_rows: Array = []
			var grid_rows: Array = []
			var curves: Array = []
			for raw in built["rows"]:
				var entry: Dictionary = raw
				var kind := str(entry.get("k", ""))
				if kind == "kv":
					kv_rows.append(entry)
				elif kind == "gridrow":
					grid_rows.append(entry)
				elif kind == "curve" and bool(entry.get("mini", false)):
					curves.append(entry)
			var want_rows := int(ceil(7.0 / float(cols)))
			assert_eq(kv_rows.size(), want_rows, "the kv grid lost a row at %s" % vp)
			for entry in kv_rows:
				assert_eq(int((entry as Dictionary).get("cols", 0)), cols,
					"a kv row chose the wrong columns at %s" % vp)
				assert_eq(int((entry as Dictionary).get("gutter", 0)), 12,
					"a kv row lost its gutter at %s" % vp)
			assert_eq(grid_rows.size(), want_rows,
				"the attribute grid lost a row at %s" % vp)
			for entry in grid_rows:
				assert_eq(int((entry as Dictionary).get("cols", 0)), cols,
					"an attribute row chose the wrong columns at %s" % vp)
			assert_eq(curves.size(), 4, "the curve group lost a curve at %s" % vp)
			for i in range(curves.size()):
				var rect: Rect2 = (curves[i] as Dictionary)["rect"]
				assert_almost_eq(rect.position.x, float(i % cols) * (cell_w + 12.0), 0.01,
					"a mini curve left its column at %s" % vp)
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"a mini curve width drifted at %s" % vp)
			row.append([cols, cell_w, (curves[0] as Dictionary)["rect"].position.x])
		seen.append(row)
	TestPanelGrid.sync(1.0)
	assert_eq(seen[0], seen[1], "the wiki blocks moved with display density")
	var stacked := WikiBodyLayout.build([{"k": "kv", "wrap": true, "stack_compact": true,
		"items": [["A", "1", false, "desc"], ["B", "2", false, "desc"]]}],
		363.0, true, false)
	for raw in stacked["rows"]:
		assert_eq(int((raw as Dictionary).get("cols", 0)), 1,
			"a stacked grade block did not stay one column")


func test_the_kv_painter_places_columns_on_the_grid() -> void:
	var row := WikiRow.new()
	add_child(row)
	row.size = Vector2(600.0, 34.0)
	row.show_row({"k": "kv", "cols": 3, "gutter": 12.0,
		"items": [["A", "1", true], ["B", "2", true], ["C", "3", true]]}, false)
	var cell_w: float = (600.0 - 24.0) / 3.0
	for i in range(3):
		var key := row.get_node_or_null("Key%d" % i) as Label
		assert_not_null(key, "the kv painter lost column %d" % i)
		if key != null:
			var lead: float = 4.0 if i == 0 else 0.0
			assert_almost_eq(key.position.x, float(i) * (cell_w + 12.0) + lead, 0.01,
				"a kv column left its grid edge")
			assert_almost_eq(key.size.x, cell_w - 4.0 - lead, 0.01,
				"a kv column lost its cell width")
	row.queue_free()
	var build := WikiBodyLayout.build([{"k": "kv", "wrap": true, "items": [
		["A", "Long value one", true, "A description that wraps across lines in its cell"],
		["B", "Long value two", true, "Another description that wraps across its cell"],
		["C", "Long value three", true, "A third description that wraps in its cell"]]}],
		1552.0, false, false)
	var kv_row: Dictionary = build["rows"][0]
	var wrap := WikiRow.new()
	add_child(wrap)
	wrap.size = (kv_row["rect"] as Rect2).size
	wrap.show_row(kv_row, false)
	var wrap_cell: float = (wrap.size.x - 24.0) / 3.0
	for i in range(3):
		var label := wrap.get_node_or_null("Key%d" % i) as Label
		assert_not_null(label, "the wrapped kv painter lost column %d" % i)
		if label != null:
			var lead: float = 4.0 if i == 0 else 0.0
			assert_almost_eq(label.position.x,
				float(i) * (wrap_cell + 12.0) + lead, 0.01,
				"a wrapped kv column left its grid edge")
	wrap.queue_free()


func _kv_geometry_items() -> Array:
	return [
		["STATE", "REGISTERED", true],
		["SLOTS", "20 / 25", false],
		["HOMEGROWN", "20 / 8", false],
		["ASSOCIATION", "20 / 4", false],
		["NON-EU", "5 / 6", false],
		["FOREIGN", "12 / 14", false],
		["DOMESTIC", "10 / 8", false],
	]


func _kv_glyph(label: Label) -> Rect2:
	var px: int = label.get_theme_font_size("font_size")
	var font: Font = label.get_theme_font("font")
	return Rect2(label.position.x, label.position.y, label.size.x,
		font.get_ascent(px) + font.get_descent(px))


func _paint_kv_row(row: Dictionary) -> WikiRow:
	var node := WikiRow.new()
	add_child(node)
	node.size = (row["rect"] as Rect2).size
	node.show_row(row, false)
	return node


func _kv_rows(built: Dictionary) -> Array:
	var rows: Array = []
	for raw in built["rows"]:
		var row: Dictionary = raw
		if str(row.get("k", "")) == "kv":
			rows.append(row)
	return rows


func _assert_kv_lines(vp: Vector2, wrap: bool) -> void:
	var tag := "%s wrap=%s" % [vp, str(wrap)]
	var width: float = ResponsiveGrid.usable_width(vp)
	var cols: int = ResponsiveGrid.columns(width)
	var block := {"k": "kv", "items": _kv_geometry_items()}
	if wrap:
		block["wrap"] = true
	var built := WikiBodyLayout.build([block], width, HudLayout.is_compact(vp), false)
	var rows := _kv_rows(built)
	assert_eq(rows.size(), int(ceil(7.0 / float(cols))), "the kv block lost a line at %s" % tag)
	var painted: Array = []
	for raw in rows:
		var row: Dictionary = raw
		var rect: Rect2 = row["rect"]
		assert_almost_eq(rect.size.y, WikiBodyLayout.kv_label_h()
			+ WikiBodyLayout.kv_value_line() + WikiBodyLayout.KV_BOTTOM, 0.01,
			"a single-line kv line lost its measured height at %s" % tag)
		painted.append(_paint_kv_row(row))
	var summaries: Array = []
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		var rect: Rect2 = row["rect"]
		var node: WikiRow = painted[i]
		var items: Array = row["items"]
		var key_top := INF
		var val_bottom := -INF
		var key_glyph_top := INF
		var val_glyph_bottom := -INF
		var label_bottom := -INF
		var own_gaps: Array = []
		for k in range(items.size()):
			var key := node.get_node_or_null("Key%d" % k) as Label
			var val := node.get_node_or_null("Val%d" % k) as Label
			assert_not_null(key, "kv line %d lost key %d at %s" % [i, k, tag])
			assert_not_null(val, "kv line %d lost value %d at %s" % [i, k, tag])
			if key == null or val == null:
				continue
			for label in [key, val]:
				assert_gte(label.position.y, -0.01,
					"a kv label starts above its row at %s" % tag)
				assert_lte(label.position.y + label.size.y, rect.size.y + 0.01,
					"a kv label runs out of its row at %s" % tag)
				label_bottom = maxf(label_bottom,
					rect.position.y + label.position.y + label.size.y)
			var key_glyph := _kv_glyph(key)
			var val_glyph := _kv_glyph(val)
			key_top = minf(key_top, rect.position.y + key.position.y)
			val_bottom = maxf(val_bottom,
				rect.position.y + val.position.y + val.size.y)
			key_glyph_top = minf(key_glyph_top, rect.position.y + key_glyph.position.y)
			val_glyph_bottom = maxf(val_glyph_bottom, rect.position.y + val_glyph.end.y)
			var own_gap := val_glyph.position.y - key_glyph.end.y
			own_gaps.append(own_gap)
			var big: bool = (items[k] as Array).size() > 2 and bool((items[k] as Array)[2])
			var want_gap: float = 4.0 if wrap else (1.0 if big else 5.0)
			assert_almost_eq(own_gap, want_gap, 0.01,
				"the own label-to-value gap drifted at %s" % tag)
		assert_lte(val_bottom + 8.0, rect.end.y + 0.01,
			"a kv line lost its 8-unit bottom clear at %s" % tag)
		if i > 0:
			var prev_rect: Rect2 = (rows[i - 1] as Dictionary)["rect"]
			assert_lte(prev_rect.end.y, rect.position.y + 0.01,
				"consecutive kv lines overlap at %s" % tag)
			var prev_summary: Dictionary = summaries[i - 1]
			assert_gte(key_top, float(prev_summary["label_bottom"]) - 0.01,
				"consecutive kv labels overlap at %s" % tag)
			assert_gte(key_top, float(prev_summary["val_bottom"]) + 8.0 - 0.01,
				"a kv line lost its interline 8-unit clear at %s" % tag)
			var prev_gap: float = key_glyph_top - float(prev_summary["val_glyph_bottom"])
			assert_gte(prev_gap, 10.0 - 0.01,
				"the previous kv value sits too close at %s" % tag)
			for gap in own_gaps:
				assert_lt(float(gap), prev_gap,
					"a kv label sits nearer the previous value at %s" % tag)
		summaries.append({"val_bottom": val_bottom, "val_glyph_bottom": val_glyph_bottom,
			"label_bottom": label_bottom})
	for raw in painted:
		(raw as WikiRow).queue_free()


func test_kv_lines_measure_content_without_overlap_at_every_viewport() -> void:
	for vp in KV_GEOMETRY_VIEWPORTS:
		for wrap in [false, true]:
			_assert_kv_lines(vp, wrap)


func test_kv_item_heights_follow_the_measured_bands() -> void:
	assert_eq(WikiBodyLayout.KV_H, 34.0, "the kv floor moved")
	assert_eq(WikiBodyLayout.KV_LABEL_H, 16.0, "the kv label band moved")
	assert_eq(WikiBodyLayout.KV_VALUE_LINE, 24.0, "the kv value line moved")
	assert_eq(WikiBodyLayout.KV_DESC_LINE, 14.0, "the kv description line moved")
	assert_eq(WikiBodyLayout.KV_BOTTOM, 8.0, "the kv bottom clear moved")
	var plain := WikiBodyLayout.build([{"k": "kv",
		"items": [["STATE", "REGISTERED", true], ["ASSOCIATION", "20 / 4", false]]}],
		300.0, false, false)
	var plain_rows := _kv_rows(plain)
	assert_eq(plain_rows.size(), 2, "the non-wrapping kv probe lost a line")
	for raw in plain_rows:
		assert_almost_eq(((raw as Dictionary)["rect"] as Rect2).size.y,
			WikiBodyLayout.kv_label_h() + WikiBodyLayout.kv_value_line()
			+ WikiBodyLayout.KV_BOTTOM, 0.01,
			"a single-line non-wrapping kv item left its measured height")
	var long_value := "20 / 25 · REGISTERED · FULL LIST · AN EXTRA LONG VALUE THAT WRAPS"
	var cell := 260.0
	var value_lines := WikiWrap.lines(UiTheme.bold(), long_value, 17, cell)
	assert_gt(value_lines, 1, "the wrapped kv probe value did not wrap")
	var wrapped := WikiBodyLayout.build([{"k": "kv", "wrap": true,
		"items": [["STATE", long_value, true]]}], cell, false, false)
	var wrapped_row: Dictionary = wrapped["rows"][0]
	assert_almost_eq((wrapped_row["rect"] as Rect2).size.y,
		WikiBodyLayout.kv_label_h() + float(value_lines) * WikiBodyLayout.kv_value_line()
		+ WikiBodyLayout.KV_BOTTOM, 0.01,
		"a wrapped kv value did not grow by its measured lines")
	var desc := "A description that wraps across more than one line inside its cell"
	var desc_lines := WikiWrap.lines(UiTheme.medium(), desc, 10, cell)
	var described := WikiBodyLayout.build([{"k": "kv", "wrap": true,
		"items": [["STATE", long_value, true, desc]]}], cell, false, false)
	var described_row: Dictionary = described["rows"][0]
	assert_almost_eq((described_row["rect"] as Rect2).size.y,
		(wrapped_row["rect"] as Rect2).size.y
		+ float(desc_lines) * WikiBodyLayout.kv_desc_line(), 0.01,
		"a kv description did not grow by its measured lines")
	var stack_cell := 200.0
	var stack_desc := "A description that wraps across more than one line on a compact phone"
	var stacked := WikiBodyLayout.build([{"k": "kv", "wrap": true, "stack_compact": true,
		"items": [["FACILITIES", "4 / 5 · GOOD", true, stack_desc]]}],
		stack_cell, true, false)
	var stacked_row: Dictionary = stacked["rows"][0]
	var title := "FACILITIES · 4 / 5 · GOOD"
	var title_lines := WikiWrap.lines(UiTheme.bold(), title, 10, stack_cell)
	var stack_desc_lines := WikiWrap.lines(UiTheme.medium(), stack_desc, 10, stack_cell)
	assert_almost_eq((stacked_row["rect"] as Rect2).size.y,
		maxf(WikiBodyLayout.KV_H, float(title_lines) * WikiBodyLayout.kv_label_h()
			+ float(stack_desc_lines) * WikiBodyLayout.kv_desc_line()
			+ WikiBodyLayout.KV_BOTTOM), 0.01,
		"a stacked compact kv item lost its measured title or description height")
	var facts := WikiBodyLayout.build([{"k": "facts", "items": [
		{"label": "CAPACITY", "value": "74,310"}]}], 640.0, false, false)
	var fact_row: Dictionary = facts["rows"][0]
	assert_eq(str(fact_row.get("k", "")), "fact", "a facts block did not build a fact row")
	assert_almost_eq((fact_row["rect"] as Rect2).size.y, WikiBodyLayout.KV_H, 0.01,
		"a one-line facts row left its 34-unit floor")


func _bars(page: Dictionary) -> Array:
	for raw in page.get("blocks", []):
		var block: Dictionary = raw
		if str(block.get("k", "")) == "bars":
			return block.get("items", []) as Array
	return []


func _sample_bar() -> Dictionary:
	var ends := StyleProfileCopy.slider_ends("style_press")
	return {
		"label": "PRESS", "value": 0.74, "tag": "HIGH",
		"low": str(ends[0]), "high": str(ends[1]),
		"slot_key": "club:style_press",
		"detail": StyleProfileCopy.club_note("style_press", {"press": 0.74}),
		"header": "PRESS · HIGH · 74",
	}


func _tagged_item(label: String, value: float, tag: String, cue: String,
		slot: String) -> Dictionary:
	var item := {
		"label": label, "value": value, "tag": tag, "low": "Low", "high": "High " + label,
		"slot_key": slot, "header": label, "detail": label,
	}
	if cue != "":
		item["meta"] = {"cue": cue}
	return item


func _label_in(node: Control, node_name: String) -> Label:
	return node.get_node_or_null(node_name) as Label


func _paint_row(row: Dictionary, row_size: Vector2,
		palette: Dictionary = {}) -> WikiRow:
	var node := WikiRow.new()
	add_child(node)
	node.size = row_size
	node.show_row(row, false, palette)
	return node


func test_club_note_explains_every_style_with_live_figures() -> void:
	var style := {"possession": 0.46, "tempo": 0.64, "press": 0.74, "line": 0.70,
		"width": 0.4, "directness": 0.3, "crossing": 0.5, "aggression": 0.6}
	for pair in [["possession", "POSSESSION"], ["tempo", "TEMPO"], ["press", "PRESS"],
			["line", "LINE"], ["width", "WIDTH"], ["directness", "DIRECTNESS"],
			["crossing", "CROSSING"], ["aggression", "AGGRESSION"]]:
		var key := str(pair[0])
		var full := "style_" + key
		var note := StyleProfileCopy.club_note(full, style)
		assert_true(note.begins_with(str(StyleProfileCopy.CLUB_EXPLAIN[full])),
			"club note %s lost its explanation" % key)
		assert_eq(StyleProfileCopy.club_note(key, style), note,
			"club note %s ignored the bare key" % key)
		assert_false(note.contains("your side"), "club note %s leaked editor wording" % key)
		assert_false(note.contains("The Manager step"),
			"club note %s leaked editor wording" % key)
	var line_note := StyleProfileCopy.club_note("style_line", style)
	var line_want := "Held line height: now %d m (%d m at 0, %d m at 100)." % [
		roundi(MatchMovementParams.LINE_BASE + MatchMovementParams.LINE_PER * 0.70),
		roundi(MatchMovementParams.LINE_BASE),
		roundi(MatchMovementParams.LINE_BASE + MatchMovementParams.LINE_PER)]
	assert_true(line_note.contains(line_want), "line note lost its live metres")
	var press_note := StyleProfileCopy.club_note("style_press", style)
	assert_true(press_note.contains(
		"Press reach: now 19 m (5 m at 0, 18 m at 100; +4 m with high press trigger)."),
		"press note lost its live reach")
	assert_true(press_note.contains(
		"Pressers: 1 below 35; 1–2 from 35 to 65 (2 on a press trigger); 2 outside their own third above 65."),
		"press note lost its presser bands")
	assert_true(press_note.contains(
		"At 72 or above, matches start on the high press trigger (+4 m reach)."),
		"press note lost its high-press floor")
	var low_press := StyleProfileCopy.club_note("style_press", {"press": 0.4})
	assert_true(low_press.contains("Press reach: now 10 m"), "low press reach drifted")
	assert_true(low_press.contains(
		"Matches start on the standard press trigger (high press activates automatically at 72 or above)."),
		"low press note lost its fallback")
	var explicit := StyleProfileCopy.club_note("style_press", {"press": 0.4},
		{"name": "Pep", "press_trigger": "high"})
	assert_true(explicit.contains("Press reach: now 14 m"),
		"an explicit high trigger lost its bonus")
	assert_true(explicit.contains("Manager (Pep) starts matches on high press trigger."),
		"the explicit high trigger note drifted")
	var unnamed := StyleProfileCopy.club_note("style_press", {"press": 0.8},
		{"press_trigger": "standard"})
	assert_true(unnamed.contains("Press reach: now 15 m"),
		"an explicit standard trigger kept the high bonus")
	assert_true(unnamed.contains("Manager starts matches on standard press trigger."),
		"the unnamed manager trigger note drifted")
	var aggro := StyleProfileCopy.club_note("style_aggression", {"aggression": 0.7})
	assert_true(aggro.contains(
		"League neutral point for tackle wins and foul risk is 53.5."),
		"aggression note lost its neutral point")
	assert_true(aggro.contains("At 62 or above, matches start on man marking."),
		"aggression note lost its man-marking floor")
	var calm := StyleProfileCopy.club_note("style_aggression", {"aggression": 0.5})
	assert_true(calm.contains(
		"Matches start on zonal marking (man marking activates automatically at 62 or above)."),
		"calm aggression note lost its fallback")
	var marked := StyleProfileCopy.club_note("style_aggression", {"aggression": 0.4},
		{"name": "Anon", "marking": "man"})
	assert_true(marked.contains("Manager (Anon) starts matches on man marking."),
		"the explicit man marking note drifted")
	var zonal := StyleProfileCopy.club_note("style_aggression", {"aggression": 0.8},
		{"marking": "zonal"})
	assert_true(zonal.contains("Manager starts matches on zonal marking."),
		"the explicit zonal marking note drifted")


func test_manager_encyclopedia_note_explains_temperament_and_patience() -> void:
	var profile := {"reactive": 0.72, "stubborn": 0.68, "risk": 0.58, "patience": 0.7,
		"sub_style": 0.64}
	for key in ["reactive", "stubborn", "risk", "sub_style"]:
		assert_eq(ManagerProfileCopy.encyclopedia_note(key, profile),
			ManagerProfileCopy.explain(key), "manager note %s drifted" % key)
	var patience := ManagerProfileCopy.encyclopedia_note("patience", profile)
	assert_eq(patience,
		"Shortest wait between tactical changes: %d min at %d or below, rising to %d min at 100 (now %d min)." % [
			ManagerProfileCopy.low_minutes(),
			roundi(MatchCadence.NEUTRAL_PATIENCE * 100.0),
			ManagerProfileCopy.high_minutes(), ManagerProfileCopy.patience_minutes(profile)],
		"the patience note drifted")
	var fallback := ManagerProfileCopy.encyclopedia_note("patience")
	assert_true(fallback.ends_with("(now %d min)." % ManagerProfileCopy.low_minutes()),
		"an empty manager profile lost the neutral patience")


func test_scale_bars_use_wide_and_stacked_heights() -> void:
	var block := {"k": "bars", "items": [_sample_bar()]}
	var desktop := WikiBodyLayout.build([block], 800.0, false, false)
	assert_eq(desktop["rows"].size(), 1, "a closed bar laid out extra rows")
	var bar: Dictionary = desktop["rows"][0]
	assert_eq(str(bar["k"]), "bar", "the scale bar changed kind")
	assert_almost_eq((bar["rect"] as Rect2).size.y, WikiBarLayout.SCALE_H, 0.01,
		"the desktop bar height drifted")
	assert_false(bool(bar["stack"]), "a wide desktop bar stacked")
	assert_false(bool(bar["open"]), "a closed bar claimed to be open")
	var touch := WikiBodyLayout.build([block], 800.0, false, true)
	assert_almost_eq(((touch["rows"][0] as Dictionary)["rect"] as Rect2).size.y,
		WikiBarLayout.SCALE_TOUCH_H, 0.01, "the touch bar height drifted")
	var narrow := WikiBodyLayout.build([block], 400.0, false, false)
	var narrow_bar: Dictionary = narrow["rows"][0]
	assert_almost_eq((narrow_bar["rect"] as Rect2).size.y, WikiBarLayout.STACK_H, 0.01,
		"the narrow bar height drifted")
	assert_true(bool(narrow_bar["stack"]), "a narrow bar stayed wide")
	var compact := WikiBodyLayout.build([block], 800.0, true, false)
	var compact_bar: Dictionary = compact["rows"][0]
	assert_almost_eq((compact_bar["rect"] as Rect2).size.y, WikiBarLayout.STACK_H, 0.01,
		"the compact bar height drifted")
	assert_true(bool(compact_bar["stack"]), "a compact bar stayed wide")


func test_opening_a_bar_slot_inserts_one_drawer_beneath_it() -> void:
	var line := _sample_bar()
	line["label"] = "LINE"
	line["value"] = 0.7
	line["tag"] = "HIGH"
	line["slot_key"] = "club:style_line"
	line["header"] = "LINE · HIGH · 70"
	var block := {"k": "bars", "items": [_sample_bar(), line]}
	var built := WikiBodyLayout.build([block], 800.0, false, false, "club:style_press")
	assert_eq(built["rows"].size(), 3, "an open bar should add exactly one drawer row")
	var bar: Dictionary = built["rows"][0]
	var drawer: Dictionary = built["rows"][1]
	assert_true(bool(bar["open"]), "the requested bar did not open")
	assert_eq(str(drawer["k"]), "drawer", "the drawer row went missing")
	assert_almost_eq((drawer["rect"] as Rect2).position.y,
		(bar["rect"] as Rect2).end.y, 0.01, "the drawer did not sit beneath its bar")
	assert_eq(str(drawer["slot_key"]), "club:style_press", "the drawer lost its slot")
	assert_eq(str(drawer["header"]), "PRESS · HIGH · 74", "the drawer lost its header")
	assert_eq(str(drawer["detail"]), str((block["items"][0] as Dictionary)["detail"]),
		"the drawer lost its detail")
	var close: Rect2 = drawer["close"]
	assert_almost_eq(close.size.x, WikiBarLayout.CLOSE_DESK, 0.01,
		"the desktop close control drifted")
	assert_true(close.position.x >= 0.0 and close.end.x <= 800.0,
		"the close control left the drawer")
	var second: Dictionary = built["rows"][2]
	assert_eq(str(second["k"]), "bar", "the second bar left the block")
	assert_false(bool(second["open"]), "an unrelated bar opened with the first")
	var touch := WikiBodyLayout.build([block], 800.0, false, true, "club:style_press")
	var touch_close: Rect2 = (touch["rows"][1] as Dictionary)["close"]
	assert_almost_eq(touch_close.size.y, WikiBarLayout.CLOSE_TOUCH, 0.01,
		"the touch close control lost its finger size")
	var none := WikiBodyLayout.build([block], 800.0, false, false, "club:style_line")
	assert_eq(none["rows"].size(), 3, "the requested second bar lost its drawer")
	assert_false(bool((none["rows"][0] as Dictionary)["open"]),
		"the first bar opened with another slot")
	assert_true(bool((none["rows"][1] as Dictionary)["open"]),
		"the requested second bar did not open")
	assert_eq(str((none["rows"][2] as Dictionary)["k"]), "drawer",
		"the second bar's drawer went missing")


func test_plain_player_bars_keep_their_compact_rows() -> void:
	var bars: Array = [["PACE", 0.9], ["SHOOTING", 0.84, {"value": 84, "cue": "P94"}]]
	var built := WikiBodyLayout.build([{"k": "bars", "items": bars}], 800.0, false, false)
	var rows: Array = built["rows"]
	assert_eq(rows.size(), bars.size(), "the plain player bars added a row")
	for raw in rows:
		var row: Dictionary = raw
		assert_eq(str(row["k"]), "bar", "a plain player bar changed kind")
		assert_false(row.has("tag"), "a plain player bar gained a tag")
		assert_false(row.has("slot_key"), "a plain player bar became interactive")
		assert_almost_eq((row["rect"] as Rect2).size.y, WikiBodyLayout.BAR_H, 0.01,
			"a plain player bar changed height")
	assert_true((rows[1] as Dictionary).has("meta"),
		"a plain player bar lost its metadata")


func test_scale_bar_and_drawer_paint_tags_ends_and_controls() -> void:
	var block := {"k": "bars", "items": [_sample_bar()]}
	var built := WikiBodyLayout.build([block], 640.0, false, false, "club:style_press")
	var bar: Dictionary = built["rows"][0]
	var open_row := _paint_row(bar, Vector2(640.0, WikiBarLayout.SCALE_H))
	assert_eq(_label_in(open_row, "Label").text, "PRESS", "the bar axis text drifted")
	assert_eq(_label_in(open_row, "Tag").text, "HIGH · 74", "the bar readout drifted")
	assert_eq(_label_in(open_row, "Glyph").text, "▴",
		"an open bar lost its upward disclosure mark")
	assert_eq(_label_in(open_row, "Low").text, "Stand off",
		"the wide bar lost its low end label")
	assert_eq(_label_in(open_row, "High").text, "High press",
		"the wide bar lost its high end label")
	var track := open_row.get_node_or_null("Track") as ColorRect
	var low := _label_in(open_row, "Low")
	var high := _label_in(open_row, "High")
	assert_gt(track.size.x, 0.0, "the wide bar drew no track")
	assert_true(low.position.y > track.position.y + track.size.y - 0.5,
		"the low end label overlapped the track")
	assert_true(high.position.y > track.position.y + track.size.y - 0.5,
		"the high end label overlapped the track")
	assert_lt(low.position.x, high.position.x, "the end labels swapped sides")
	open_row.queue_free()
	var closed_row := {"k": "bar", "label": "PRESS", "value": 0.74, "tag": "HIGH",
		"low": "Stand off", "high": "High press", "slot_key": "club:style_press",
		"stack": false, "open": false}
	var closed := _paint_row(closed_row, Vector2(640.0, WikiBarLayout.SCALE_H))
	assert_eq(_label_in(closed, "Glyph").text, "▾",
		"a closed bar lost its downward disclosure mark")
	assert_true(_label_in(closed, "Glyph").get_theme_color("font_color").is_equal_approx(
		UiTheme.color(&"dim")), "a closed bar painted a loud disclosure mark")
	closed.queue_free()
	var stack_row := {"k": "bar", "label": "AGGRESSION", "value": 0.6,
		"tag": "BALANCED", "low": "Cautious", "high": "Fierce",
		"slot_key": "club:style_aggression", "stack": true, "open": false}
	var stacked := _paint_row(stack_row, Vector2(400.0, WikiBarLayout.STACK_H))
	assert_eq(_label_in(stacked, "Tag").text, "BALANCED · 60",
		"the stacked bar readout drifted")
	assert_eq(_label_in(stacked, "Tag").get_theme_font_size("font_size"), 11,
		"the stacked readout size drifted")
	var stack_track := stacked.get_node("Track") as ColorRect
	assert_almost_eq(stack_track.size.x, 400.0 - WikiBarLayout.inner_inset() * 2.0, 0.01,
		"the stacked track did not span its row")
	var stack_low := _label_in(stacked, "Low")
	var stack_high := _label_in(stacked, "High")
	assert_true(stack_low.position.y > stack_track.position.y + stack_track.size.y,
		"the stacked end labels overlapped their track")
	assert_almost_eq(stack_high.position.x + stack_high.size.x,
		400.0 - WikiBarLayout.inner_inset(), 0.6,
		"the stacked high end label lost its right edge")
	stacked.queue_free()
	var cue_item := _sample_bar()
	cue_item["meta"] = {"cue": "P94"}
	var cue_built := WikiBodyLayout.build([{"k": "bars", "items": [cue_item]}],
		640.0, false, false)
	var cue_row := _paint_row(cue_built["rows"][0], Vector2(640.0, WikiBarLayout.SCALE_H))
	assert_not_null(_label_in(cue_row, "Cue"),
		"a percentile cue was not painted beside the readout")
	assert_eq(_label_in(cue_row, "Cue").text, "· P94",
		"the percentile cue text drifted")
	assert_eq(_label_in(cue_row, "Cue").get_theme_font_size("font_size"), 10,
		"the percentile cue size drifted")
	cue_row.queue_free()
	var drawer_node := _paint_row(built["rows"][1],
		Vector2(640.0, (built["rows"][1]["rect"] as Rect2).size.y))
	assert_eq(_label_in(drawer_node, "Header").text, "PRESS · HIGH · 74",
		"the drawer header text drifted")
	assert_eq(_label_in(drawer_node, "Detail").text,
		str((block["items"][0] as Dictionary)["detail"]),
		"the drawer detail text drifted")
	assert_true(_label_in(drawer_node, "Detail").autowrap_mode
		== TextServer.AUTOWRAP_WORD_SMART, "the drawer detail did not wrap")
	assert_false(_label_in(drawer_node, "Detail").clip_text,
		"the drawer detail clipped its text")
	var close := _label_in(drawer_node, "Close")
	assert_eq(close.text, "✕", "the drawer close glyph drifted")
	assert_almost_eq(close.size.x, WikiBarLayout.CLOSE_DESK, 0.01,
		"the desktop close control lost its size")
	var accent := drawer_node.get_node_or_null("Accent") as ColorRect
	assert_not_null(accent, "the drawer lost its accent bar")
	assert_almost_eq(accent.size.x, WikiBarLayout.DRAWER_ACCENT, 0.01,
		"the drawer accent width drifted")
	drawer_node.queue_free()


func test_scale_bar_blocks_share_tracks_readout_columns_and_cue_slot() -> void:
	var items: Array = [
		_tagged_item("POSSESSION", 0.46, "BALANCED", "", "club:poss"),
		_tagged_item("TEMPO", 0.58, "BALANCED", "P65", "club:tempo"),
		_tagged_item("DIRECTNESS", 0.62, "DIRECT", "P100", "club:direct"),
		_tagged_item("AGGRESSION", 0.60, "HARD", "P5", "club:aggro"),
	]
	var built := WikiBodyLayout.build([{"k": "bars", "items": items}], 640.0, false, false)
	var rows: Array = built["rows"]
	assert_eq(rows.size(), items.size(), "the bar block lost a row")
	var nodes: Array = []
	var track_xs: Array = []
	var track_ws: Array = []
	var track_ends: Array = []
	var high_edges: Array = []
	var tag_edges: Array = []
	var tag_lefts: Array = []
	var cue_lefts: Array = []
	for raw in rows:
		var row: Dictionary = raw
		var painted := _paint_row(row, Vector2(640.0, WikiBarLayout.SCALE_H))
		nodes.append(painted)
		var track := painted.get_node_or_null("Track") as ColorRect
		var low := _label_in(painted, "Low")
		var high := _label_in(painted, "High")
		var tag := _label_in(painted, "Tag")
		var glyph := _label_in(painted, "Glyph")
		var cue := _label_in(painted, "Cue")
		assert_not_null(track, "a scale bar lost its track")
		assert_not_null(low, "a scale bar lost its low pole")
		assert_not_null(high, "a scale bar lost its high pole")
		assert_not_null(tag, "a scale bar lost its tag")
		assert_not_null(glyph, "a scale bar lost its glyph")
		var end := track.position.x + track.size.x
		track_xs.append(track.position.x)
		track_ws.append(track.size.x)
		track_ends.append(end)
		high_edges.append(high.position.x + high.size.x)
		tag_edges.append(tag.position.x + tag.size.x)
		tag_lefts.append(tag.position.x)
		assert_almost_eq(low.position.x, track.position.x, 0.01,
			"a low pole did not start at its track")
		assert_almost_eq(high.position.x + high.size.x, end, 0.6,
			"a high pole did not end at its track")
		assert_almost_eq(glyph.position.x + glyph.size.x,
			640.0 - WikiBarLayout.inner_inset(), 0.6,
			"a glyph did not sit flush right")
		var meta: Variant = row.get("meta", null)
		if meta is Dictionary and str((meta as Dictionary).get("cue", "")) != "":
			assert_not_null(cue, "a cued row lost its cue")
			cue_lefts.append(cue.position.x)
		else:
			assert_null(cue, "an uncued row painted a cue")
	assert_eq(cue_lefts.size(), 3, "the block lost a cue column")
	for i in range(1, rows.size()):
		assert_almost_eq(track_xs[i], track_xs[0], 0.01, "track starts drifted")
		assert_almost_eq(track_ws[i], track_ws[0], 0.01, "track widths drifted")
		assert_almost_eq(track_ends[i], track_ends[0], 0.01, "track ends drifted")
		assert_almost_eq(high_edges[i], high_edges[0], 0.01, "high labels drifted")
		assert_almost_eq(tag_edges[i], tag_edges[0], 0.01, "tag columns drifted")
	for i in range(1, cue_lefts.size()):
		assert_almost_eq(cue_lefts[i], cue_lefts[0], 0.01, "cue columns drifted")
	assert_almost_eq(tag_edges[0], float(cue_lefts[0]) - 6.0, 0.6,
		"the tag column did not sit beside the cue slot")
	var widest_tag_left := float(tag_lefts[0])
	for raw_left in tag_lefts:
		widest_tag_left = minf(widest_tag_left, float(raw_left))
	assert_almost_eq(widest_tag_left, track_ends[0] + 12.0, 0.6,
		"the track did not leave a symmetric gap before the readout")
	for node in nodes:
		node.queue_free()


func test_opening_a_stat_cue_keeps_wide_bar_geometry_fixed() -> void:
	var closed_items: Array = [
		_tagged_item("POSSESSION", 0.46, "BALANCED", "P33", "club:poss"),
		_tagged_item("TEMPO", 0.58, "BALANCED", "P65", "club:tempo"),
	]
	var open_items: Array = closed_items.duplicate(true)
	(open_items[1]["meta"] as Dictionary)["cue"] = "P65 ▲"
	(open_items[1]["meta"] as Dictionary)["cue_open"] = true
	var closed_built := WikiBodyLayout.build([{"k": "bars", "items": closed_items}],
		640.0, false, false)
	var open_built := WikiBodyLayout.build([{"k": "bars", "items": open_items}],
		640.0, false, false)
	var closed_row := _paint_row(closed_built["rows"][1],
		Vector2(640.0, WikiBarLayout.SCALE_H))
	var open_row := _paint_row(open_built["rows"][1],
		Vector2(640.0, WikiBarLayout.SCALE_H))
	var closed_track := closed_row.get_node("Track") as ColorRect
	var open_track := open_row.get_node("Track") as ColorRect
	assert_almost_eq(open_track.position.x, closed_track.position.x, 0.01,
		"opening a cue shifted the track start")
	assert_almost_eq(open_track.size.x, closed_track.size.x, 0.01,
		"opening a cue changed the track width")
	for name in ["High", "Tag", "Cue", "Glyph"]:
		var closed_label := _label_in(closed_row, name)
		var open_label := _label_in(open_row, name)
		assert_not_null(closed_label, "the closed row lost its %s" % name)
		assert_not_null(open_label, "the open row lost its %s" % name)
		assert_almost_eq(open_label.position.x, closed_label.position.x, 0.6,
			"opening a cue shifted the %s" % name)
		assert_almost_eq(open_label.position.x + open_label.size.x,
			closed_label.position.x + closed_label.size.x, 0.6,
			"opening a cue resized the %s" % name)
	assert_eq(_label_in(closed_row, "Cue").text, "· P65", "the closed cue drifted")
	assert_eq(_label_in(open_row, "Cue").text, "· P65 ▲", "the open cue drifted")
	assert_eq(_label_in(open_row, "Cue").get_theme_font_size("font_size"), 10,
		"the cue size drifted")
	closed_row.queue_free()
	open_row.queue_free()


func test_opening_a_bar_drawer_keeps_wide_bar_geometry_fixed() -> void:
	var items: Array = [
		_tagged_item("POSSESSION", 0.46, "BALANCED", "P33", "club:poss"),
		_tagged_item("TEMPO", 0.58, "BALANCED", "P65", "club:tempo"),
	]
	var closed_built := WikiBodyLayout.build([{"k": "bars", "items": items}],
		640.0, false, false)
	var open_built := WikiBodyLayout.build([{"k": "bars", "items": items}],
		640.0, false, false, "club:tempo")
	var closed_row := _paint_row(closed_built["rows"][1],
		Vector2(640.0, WikiBarLayout.SCALE_H))
	var open_row := _paint_row(open_built["rows"][1],
		Vector2(640.0, WikiBarLayout.SCALE_H))
	var closed_track := closed_row.get_node("Track") as ColorRect
	var open_track := open_row.get_node("Track") as ColorRect
	assert_almost_eq(open_track.position.x, closed_track.position.x, 0.01,
		"opening a drawer shifted the track start")
	assert_almost_eq(open_track.size.x, closed_track.size.x, 0.01,
		"opening a drawer changed the track width")
	for name in ["High", "Tag", "Cue"]:
		var closed_label := _label_in(closed_row, name)
		var open_label := _label_in(open_row, name)
		assert_not_null(closed_label, "the closed row lost its %s" % name)
		assert_not_null(open_label, "the open row lost its %s" % name)
		assert_almost_eq(open_label.position.x, closed_label.position.x, 0.6,
			"opening a drawer shifted the %s" % name)
		assert_almost_eq(open_label.position.x + open_label.size.x,
			closed_label.position.x + closed_label.size.x, 0.6,
			"opening a drawer resized the %s" % name)
	var closed_glyph := _label_in(closed_row, "Glyph")
	var open_glyph := _label_in(open_row, "Glyph")
	assert_eq(closed_glyph.text, "▾", "the closed drawer glyph drifted")
	assert_eq(open_glyph.text, "▴", "the open drawer glyph drifted")
	assert_almost_eq(open_glyph.position.x + open_glyph.size.x,
		640.0 - WikiBarLayout.inner_inset(), 0.6,
		"the open glyph lost its right edge")
	closed_row.queue_free()
	open_row.queue_free()


func test_manager_temperament_block_reserves_no_cue_slot() -> void:
	var items: Array = [
		_tagged_item("REACTIVE", 0.72, "CALM", "", "manager:reactive"),
		_tagged_item("STUBBORN", 0.68, "STUBBORN", "", "manager:stubborn"),
		_tagged_item("RISK", 0.58, "BALANCED", "", "manager:risk"),
	]
	var built := WikiBodyLayout.build([{"k": "bars", "items": items}], 640.0, false, false)
	var rows: Array = built["rows"]
	var glyph_w := WikiBarLayout.glyph_width()
	var nodes: Array = []
	for raw in rows:
		var row: Dictionary = raw
		var cols: Dictionary = row.get("bar_cols", {})
		assert_almost_eq(float(cols.get("cue_w", -1.0)), 0.0, 0.01,
			"an uncued block reserved a cue slot")
		var painted := _paint_row(row, Vector2(640.0, WikiBarLayout.SCALE_H))
		nodes.append(painted)
		assert_null(_label_in(painted, "Cue"), "an uncued block painted a cue")
		var tag := _label_in(painted, "Tag")
		var track := painted.get_node("Track") as ColorRect
		assert_almost_eq(tag.position.x + tag.size.x,
			640.0 - WikiBarLayout.inner_inset() - glyph_w - 6.0, 0.6,
			"the tag did not sit beside the glyph slot")
		assert_almost_eq(track.position.x + track.size.x + 12.0,
			640.0 - WikiBarLayout.inner_inset() - float(cols["readout_w"]), 0.6,
			"the uncued block did not keep symmetric track gaps")
	for node in nodes:
		node.queue_free()


func test_stacked_scale_bar_drawer_toggle_keeps_the_top_line_fixed() -> void:
	var first := _tagged_item("POSSESSION", 0.46, "BALANCED", "P33", "club:first")
	var second := _tagged_item("AGGRESSION", 0.46, "BALANCED", "P33", "club:second")
	var blocks: Array = [{"k": "bars", "items": [first, second]}]
	var closed_built := WikiBodyLayout.build(blocks, 400.0, false, false)
	var open_built := WikiBodyLayout.build(blocks, 400.0, false, false, "club:first")
	var closed_row := _paint_row(closed_built["rows"][0],
		Vector2(400.0, WikiBarLayout.STACK_H))
	var open_row := _paint_row(open_built["rows"][0],
		Vector2(400.0, WikiBarLayout.STACK_H))
	var closed_track := closed_row.get_node("Track") as ColorRect
	var open_track := open_row.get_node("Track") as ColorRect
	var inset: float = WikiBarLayout.inner_inset()
	assert_almost_eq(open_track.position.x, inset, 0.01,
		"the stacked track left its row")
	assert_almost_eq(open_track.size.x, 400.0 - inset * 2.0, 0.01,
		"the stacked track lost its width")
	assert_almost_eq(closed_track.position.x, inset, 0.01,
		"the closed stacked track left its row")
	assert_almost_eq(closed_track.size.x, 400.0 - inset * 2.0, 0.01,
		"the closed stacked track lost its width")
	var open_tag := _label_in(open_row, "Tag")
	var closed_tag := _label_in(closed_row, "Tag")
	assert_almost_eq(open_tag.position.x, closed_tag.position.x, 0.6,
		"opening a drawer shifted the stacked tag")
	var open_cue := _label_in(open_row, "Cue")
	var closed_cue := _label_in(closed_row, "Cue")
	assert_almost_eq(open_cue.position.x, closed_cue.position.x, 0.6,
		"opening a drawer shifted the stacked cue")
	var open_glyph := _label_in(open_row, "Glyph")
	var closed_glyph := _label_in(closed_row, "Glyph")
	assert_eq(open_glyph.text, "▴", "the stacked open glyph drifted")
	assert_eq(closed_glyph.text, "▾", "the stacked closed glyph drifted")
	assert_almost_eq(open_glyph.position.x + open_glyph.size.x, 400.0 - inset, 0.6,
		"the stacked glyph lost its right edge")
	assert_almost_eq(closed_glyph.position.x + closed_glyph.size.x, 400.0 - inset, 0.6,
		"the closed stacked glyph lost its right edge")
	var open_high := _label_in(open_row, "High")
	var closed_high := _label_in(closed_row, "High")
	assert_almost_eq(open_high.position.x + open_high.size.x, 400.0 - inset, 0.6,
		"the stacked high pole lost its right edge")
	assert_almost_eq(closed_high.position.x + closed_high.size.x, 400.0 - inset, 0.6,
		"the closed stacked high pole lost its right edge")
	open_row.queue_free()
	closed_row.queue_free()


func _hit_rows() -> Array:
	return [
		{"k": "door", "id": "attrs:FULL", "rect": Rect2(10, 40, 100, 30)},
		{"k": "bar", "slot_key": "club:style_press", "rect": Rect2(10, 80, 100, 30)},
		{"k": "drawer", "slot_key": "club:style_press", "rect": Rect2(10, 114, 100, 20),
			"close": Rect2(80, 0, 20, 20)},
		{"k": "trow", "rect": Rect2(10, 140, 200, 26), "widths": [0.5, 0.5],
			"cols": ["A", "B"], "target": {"page": "team", "id": "ENG-MUN1"},
			"action": {"enabled": true, "id": "squadcols:open"}},
		{"k": "thead", "sticky": true, "table_id": "tbl", "cols": ["A", "B"],
			"col_ids": ["a", "b"], "widths": [0.5, 0.5],
			"rect": Rect2(0, 200, 200, 20), "table_end": 500},
	]


func test_wiki_body_hits_owner_resolves_every_row_target() -> void:
	var rows := _hit_rows()
	var origin := Vector2(0, 10)
	var area := Vector2(300, 400)
	var scroll := 30.0
	assert_eq(WikiBodyHits.button_id(rows, Vector2(50, 25), origin, area, scroll), "attrs:FULL",
		"the hits owner missed a door row")
	assert_eq(WikiBodyHits.button_id(rows, Vector2(50, 65), origin, area, scroll),
		"bar:toggle:club:style_press", "the hits owner missed a bar toggle")
	assert_eq(WikiBodyHits.button_id(rows, Vector2(90, 98), origin, area, scroll),
		"bar:close:club:style_press", "the hits owner missed a drawer close")
	assert_eq(WikiBodyHits.button_id(rows, Vector2(190, 130), origin, area, scroll),
		"squadcols:open", "the hits owner missed a trailing action cell")
	assert_eq(WikiBodyHits.button_id(rows, Vector2(10, 185), origin, area, scroll),
		"wikisort:tbl:a", "the hits owner missed a sticky sort header")
	assert_eq(WikiBodyHits.button_id(rows, Vector2(-5, -5), origin, area, scroll), "",
		"a press outside the body named a door")
	assert_eq(WikiBodyHits.hit(rows, Vector2(50, 130), origin, area, scroll),
		{"page": "team", "id": "ENG-MUN1"}, "the row target drifted")
	assert_eq(WikiBodyHits.row_at(rows, Vector2(50, 130), origin, area, scroll), 3,
		"the hits owner named the wrong row index")


func test_wiki_body_hits_owner_sticks_heads_and_stats() -> void:
	var rows := _hit_rows()
	var head := WikiBodyHits.head_rect(rows[4], 100.0)
	assert_almost_eq(head.position.y, 100.0, 0.01, "an unpinned head left its content row")
	var pinned := WikiBodyHits.head_rect(rows[4], 250.0)
	assert_almost_eq(pinned.position.y, 0.0, 0.01, "a pinned head left the body top")
	var stat_rows := [{"k": "statcard", "rect": Rect2(0, 20, 100, 40),
		"stat_cells": [{"rect": Rect2(5, 5, 30, 20), "stat": {"metric": "club.capacity",
			"kind": "club", "id": "ENG-MUN1", "scope": ""}}]}]
	var found := WikiBodyHits.stat_at(stat_rows, Vector2(15, 35), Vector2.ZERO,
		Vector2(300, 400), 0.0)
	assert_eq(str(found.get("metric", "")), "club.capacity",
		"the hits owner missed a stat cell")
	var names := InterestNames.new()
	names.add_entity(Rect2(20, 20, 40, 20), "ENG-MUN1", InterestNames.CLUB)
	assert_eq(WikiBodyHits.club_at(names, Vector2(30, 30), Vector2.ZERO, Vector2(300, 400)),
		"ENG-MUN1", "the hits owner missed a club zone")
	assert_eq(WikiBodyHits.entity_at(names, Vector2(30, 30), Vector2.ZERO,
		Vector2(300, 400)).get("id", ""), "ENG-MUN1", "the hits owner missed an entity zone")
	assert_eq(WikiBodyHits.club_at(names, Vector2(-5, -5), Vector2.ZERO,
		Vector2(300, 400)), "", "a press outside the body named a club")


func test_wiki_body_delegates_its_hit_testing() -> void:
	var text := FileAccess.get_file_as_string("res://scripts/ui/wiki_body.gd")
	assert_false(text.is_empty(), "the wiki body did not load")
	for helper in ["func _head_door(", "func _action_hit(", "func _content_point("]:
		assert_eq(text.find(helper), -1, "WikiBody still owns %s" % helper)
	assert_true(text.contains("WikiBodyHits.button_id("), "WikiBody lost its hit-test owner")
	assert_eq(text.find("const SECTION_H := WikiBodyLayout"), -1,
		"WikiBody still forwards a layout constant")
	var owner := FileAccess.get_file_as_string("res://scripts/ui/wiki_body_hits.gd")
	assert_true(owner.contains("static func button_id("), "WikiBodyHits lost the door lookup")
	assert_true(owner.contains("static func head_rect("), "WikiBodyHits lost the sticky head")


func _section_block(text: String, action: bool = true) -> Dictionary:
	var block := {"k": "section", "text": text}
	if action:
		block["action"] = {"text": "? EXAMPLES", "short": "?", "id": "dev_examples:open"}
	return block


func test_section_header_action_fits_desktop_and_collapses_on_a_phone() -> void:
	var wide: Array = WikiBodyLayout.build([_section_block("DEVELOPMENT")], 1000.0, false,
		false)["rows"]
	var row: Dictionary = wide[0]
	var wide_h: float = ChromeRhythm.pitch(WikiBodyLayout.SECTION_H, UiTheme.bold(),
		&"section")
	assert_almost_eq((row["rect"] as Rect2).size.y, wide_h, 0.01,
		"a desktop action header left its section band")
	var action: Dictionary = row["action"]
	assert_eq(str(action.get("text", "")), "? EXAMPLES",
		"the wide header dropped the full trigger label")
	var rect: Rect2 = action["rect"]
	assert_almost_eq(rect.size.y, WikiBlockLayout.SECTION_ACTION_H, 0.01,
		"the desktop action height drifted")
	assert_almost_eq(rect.end.x, 1000.0 - WikiBlockLayout.SECTION_LABEL_INSET, 0.01,
		"the section action lost its right inset")
	assert_true(rect.position.y >= 0.0 and rect.end.y <= (row["rect"] as Rect2).size.y,
		"the desktop action left its header band")
	assert_gte(float(row["label_room"]),
		WikiText.width(UiTheme.bold(), "DEVELOPMENT", &"section"),
		"the desktop heading lost its room")
	var narrow_w := 140.0
	var phone: Array = WikiBodyLayout.build([_section_block("ACADEMY  ·  12 YOUTH")],
		narrow_w, true, true)["rows"]
	var narrow: Dictionary = phone[0]
	assert_almost_eq((narrow["rect"] as Rect2).size.y, 44.0, 0.01,
		"a touch action header did not grow for a finger")
	var small: Dictionary = narrow["action"]
	assert_eq(str(small.get("text", "")), "?", "a narrow header kept the long trigger label")
	var small_rect: Rect2 = small["rect"]
	assert_gte(small_rect.size.x, 44.0, "the phone trigger is under a finger")
	assert_gte(small_rect.size.y, 44.0, "the phone trigger is under a finger")
	assert_true(small_rect.position.y >= 0.0 and small_rect.end.y <= 44.0,
		"the phone trigger left its header band")
	assert_lte(small_rect.end.x, narrow_w, "the phone trigger ran past the header")
	assert_gt(float(narrow["label_room"]), 0.0, "the phone heading lost all its room")
	var plain: Dictionary = WikiBodyLayout.build([_section_block("SQUAD", false)], 280.0,
		true, true)["rows"][0]
	var compact_h: float = ChromeRhythm.pitch(WikiBodyLayout.SECTION_COMPACT_H,
		UiTheme.bold(), &"label")
	assert_almost_eq((plain["rect"] as Rect2).size.y, compact_h, 0.01,
		"a touch header without an action bloated")
	assert_true((plain.get("action", {}) as Dictionary).is_empty(),
		"a plain header claimed an action")
	var wide_plain: Dictionary = WikiBodyLayout.build([_section_block("SQUAD", false)], 1000.0,
		false, false)["rows"][0]
	assert_almost_eq((wide_plain["rect"] as Rect2).size.y, wide_h, 0.01,
		"a plain desktop header changed height")


func test_section_header_action_hit_testing_only_answers_the_button() -> void:
	var rows: Array = WikiBodyLayout.build([_section_block("SQUAD", false),
		_section_block("DEVELOPMENT")], 800.0, false, false)["rows"]
	var row: Dictionary = rows[1]
	var origin := Vector2(0.0, 20.0)
	var area := Vector2(800.0, 200.0)
	var rect: Rect2 = (row["action"] as Dictionary)["rect"]
	var hit: Vector2 = origin + (row["rect"] as Rect2).position + rect.get_center()
	assert_eq(WikiBodyHits.button_id(rows, hit, origin, area, 0.0), "dev_examples:open",
		"the header action did not answer a press")
	var heading: Vector2 = origin + (row["rect"] as Rect2).position + Vector2(40.0, 10.0)
	assert_eq(WikiBodyHits.button_id(rows, heading, origin, area, 0.0), "",
		"the heading text answered a press")
	assert_eq(WikiBodyHits.button_id(rows, hit - Vector2(0.0, 20.0), origin, area, 20.0),
		"dev_examples:open", "the header action ignored the scroll offset")
	assert_eq(WikiBodyHits.row_at(rows, hit, origin, area, 0.0), 1,
		"the action named the wrong row index")


func test_sync_sticky_hides_scrolled_rows_under_the_header() -> void:
	var body := WikiBody.new()
	add_child(body)
	body.size = Vector2(640.0, 220.0)
	var rows: Array = []
	for i in range(18):
		rows.append({
			"cells": ["%d" % (i + 1), "Player %d" % i, "CM", "50", "60"],
			"target": {"page": "player", "id": "p%d" % i}, "club_cell": 1,
			"sort_keys": [i + 1, "Player %d" % i, 50, 60, 70],
		})
	body.set_page({"blocks": [{
		"k": "table", "table_id": "test.sticky", "fixed": true, "pinned": 1,
		"cols": ["#", "PLAYER", "POS", "AGE", "OVR"],
		"col_ids": ["num", "player", "pos", "age", "ovr"],
		"sortable": [true, true, true, true, true],
		"min_widths": [40.0, 150.0, 80.0, 80.0, 80.0],
		"text_cols": [1, 2], "rows": rows,
	}], "palette": WikiClubPalette.neutral()}, false)
	assert_gt(body.max_scroll(), 80.0, "the sticky table does not scroll")
	body.sync_sticky(96.0, 0.0)
	assert_almost_eq(body.scroll, 96.0, 0.01, "sync_sticky did not move the body")
	assert_true(body.has_method("sync_sticky"), "the wiki body hid its sticky board")
	var heads := body.get_node_or_null("Heads") as Control
	assert_true(heads != null, "the sticky head layer is missing")
	var overlapped := false
	for head_label in heads.find_children("Col*", "Label", true, false):
		var head := head_label as Label
		if head == null or not head.is_visible_in_tree():
			continue
		var head_ink: Dictionary = UiRobotAuditGeom.label_ink_rect(head)
		if not bool(head_ink.get("ok", false)):
			continue
		for cell_label in body.find_children("Cell*", "Label", true, false):
			var cell := cell_label as Label
			if cell == null or not cell.is_visible_in_tree():
				continue
			if heads.is_ancestor_of(cell):
				continue
			var cell_ink: Dictionary = UiRobotAuditGeom.label_ink_rect(cell)
			if not bool(cell_ink.get("ok", false)):
				continue
			var hit: Rect2 = (head_ink["rect"] as Rect2).intersection(cell_ink["rect"] as Rect2)
			if hit.size.x > 1.5 and hit.size.y > 1.5:
				overlapped = true
				break
		if overlapped:
			break
	assert_true(overlapped, "the scrolled fixture never put a row under the sticky header")
	assert_eq(UiRobotAudit.check_global_overlaps("encyclopedia", body, []).size(), 0,
		"a sticky encyclopedia header overlapping a scrolled row raised a finding")
	body.queue_free()
