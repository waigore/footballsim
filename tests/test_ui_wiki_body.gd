extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]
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


func test_the_chart_rows_and_the_promote_badge_paint_their_own_children() -> void:
	var row := WikiRow.new()
	add_child(row)
	row.size = Vector2(640.0, 120.0)
	row.show_row({
		"k": "curve", "history": [{"age": 17.0, "ovr": 60}, {"age": 18.0, "ovr": 64}],
		"projection": [{"age": 18.0, "ovr": 64}, {"age": 22.0, "ovr": 72}],
		"current": [18.0, 64], "peak": 24.0, "y_min": 50, "y_max": 80,
		"age_min": 16.0, "age_max": 30.0, "accent": "#4a90d9", "label": "RISING",
	}, false)
	assert_gt(row.get_child_count(), 8, "the curve painted too few children")
	row.size = Vector2(640.0, 60.0)
	row.show_row({
		"k": "spark", "points": [{"position": 1}, {"position": 5}, {"position": 3}],
		"clubs": 20, "best": 1, "worst": 5, "place": 3, "accent": "#4a90d9",
	}, false)
	assert_gt(row.get_child_count(), 8, "the position chart painted too few children")
	row.show_row({"k": "spark", "points": [{"position": 1}], "clubs": 20}, false)
	assert_eq(row.get_child_count(), 0, "a one-point chart painted a line")
	row.size = Vector2(640.0, 28.0)
	row.show_row({
		"k": "trow", "cells": ["Kid", "ST", "17", "62"], "widths": [0.3, 0.2, 0.2, 0.3],
		"text_cols": [0, 1], "index": 1, "accent": "#4a90d9",
		"action": {"text": "PROMOTE", "id": "promote:x", "enabled": true},
	}, true)
	var saw_badge := false
	for node in row.get_children():
		if node is Label and (node as Label).text == "PROMOTE":
			saw_badge = true
	assert_true(saw_badge, "an enabled promote badge painted no label")
	row.show_row({
		"k": "chip", "text": "ARSENAL", "accent": "", "flag": EntityLabel.flag("ENG"),
		"target": {"page": "team", "id": "ENG-ARS1"},
	}, true)
	assert_gt(row.get_child_count(), 2, "a flagged chip painted no stripe and label")
	row.show_row({"k": "door", "text": "FULL"}, true)
	assert_gt(row.get_child_count(), 0, "a hovered door painted nothing")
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
	WikiHeader.paint(wiki)
	var view: WikiChromeView = wiki.chrome
	assert_gt(view._panels.size(), 0, "the chrome drew no door panels")
	var saw_back := false
	for b in wiki.buttons:
		if str(b["id"]) == "back":
			saw_back = true
	assert_true(saw_back, "the chrome registered no back door")
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	WikiHeader.paint(wiki)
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
			"res://ui/components/wiki_row_chart.gd", "res://ui/components/wiki_row_chrome.gd",
			"res://ui/components/wiki_row_ink.gd", "res://ui/components/wiki_row_table.gd",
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
