extends GdToolsTest


const WIDTHS := [36.0, 148.0, 44.0, 74.0, 42.0, 46.0, 66.0, 54.0, 108.0, 180.0, 112.0]
const COLS := ["#", "PLAYER", "POS", "NAT", "AGE", "OVR", "COND", "AVG 5", "REG",
	"NOTE", "STATUS"]
const TEXT_COLS := [1, 2, 3, 6, 8, 9, 10]


func _block(rows: int = 3) -> Dictionary:
	var out: Array = []
	for i in range(rows):
		out.append({
			"cells": [str(i + 1), "P. %d" % i, "CM", "ENG", "24", "70", "FRESH", "7.1",
				"REGISTERED", "", ""],
			"target": {"page": "player", "id": "p%d" % i}, "club_cell": 1, "flag": "ENG",
		})
	return {
		"k": "table", "squad_table": true, "fixed": true, "pinned": 2, "cols": COLS,
		"min_widths": WIDTHS, "text_cols": TEXT_COLS, "flag_col": 3, "rows": out,
	}


func _page(rows: int = 3) -> Dictionary:
	return {"blocks": [{"k": "section", "text": "SQUAD"}, _block(rows)],
		"palette": WikiClubPalette.neutral()}


func _table_row(rows: Array, kind: String) -> Dictionary:
	for raw in rows:
		var row: Dictionary = raw
		if str(row.get("k", "")) == kind:
			return row
	return {}


func test_a_fitting_fixed_table_gives_the_spare_width_to_the_player_column() -> void:
	var built := WikiBodyLayout.build([_block()], 1200.0, false, false)
	var head := _table_row(built["rows"], "thead")
	var widths: Array = head["widths"]
	assert_eq(widths.size(), WIDTHS.size(), "the fixed table lost a column width")
	assert_true(bool(head.get("open_pad", false)),
		"the fixed table did not reserve the chevron space")
	var total := 0.0
	for w in widths:
		total += float(w)
	assert_almost_eq(total, 1200.0 - WikiTableLayout.OPEN_PAD, 0.01,
		"the fitting table did not fill the body beside the chevron")
	assert_almost_eq(float(widths[1]), 148.0 + (1200.0 - WikiTableLayout.OPEN_PAD - 910.0), 0.01,
		"the spare width did not go to PLAYER")
	assert_eq(float(built.get("hscroll_max", -1.0)), 0.0, "a fitting table claimed a scroll range")
	assert_true(_table_row(built["rows"], "hscroll").is_empty(),
		"a fitting table drew a horizontal scrollbar")
	var row := _table_row(built["rows"], "trow")
	assert_true(bool(row.get("open_pad", false)),
		"a fixed squad row did not reserve the chevron space")
	var node := WikiRow.new()
	node.size = Vector2(1200.0, 24.0)
	node.show_row(row, false)
	var open_seen := false
	for child in node.get_children():
		if child is Label and (child as Label).text == "›":
			open_seen = true
	assert_true(open_seen, "a fixed squad row that opens a player shows no chevron")
	node.free()


func test_an_overflowing_fixed_table_marks_its_scroll_range() -> void:
	var built := WikiBodyLayout.build([_block()], 500.0, false, false)
	var head := _table_row(built["rows"], "thead")
	assert_eq(head["widths"], WIDTHS, "the overflowing table did not keep its minimum widths")
	assert_true(bool(head.get("abs", false)), "the fixed heading is not an absolute-width row")
	assert_eq(int(head.get("pinned", -1)), 2, "the heading lost its pinned column count")
	assert_almost_eq(float(head.get("content_w", 0.0)), 910.0, 0.01,
		"the heading lost its content width")
	assert_almost_eq(float(built.get("hscroll_max", 0.0)),
		910.0 - (500.0 - WikiTableLayout.OPEN_PAD), 0.01,
		"the overflowing table reported the wrong scroll range")
	var bar := _table_row(built["rows"], "hscroll")
	assert_false(bar.is_empty(), "an overflowing table drew no horizontal scrollbar")
	assert_almost_eq(float(bar["content_w"]), 910.0, 0.01, "the scrollbar lost its content width")
	assert_almost_eq(float(bar["view_w"]), 500.0 - WikiTableLayout.OPEN_PAD, 0.01,
		"the scrollbar lost its view width")


func test_overflowing_right_aligned_cells_stay_out_of_their_neighbour_and_gutter() -> void:
	var width := 364.0
	var limit := width - WikiTableLayout.OPEN_PAD
	var built := WikiBodyLayout.build([_block()], width, false, false)
	var head := _table_row(built["rows"], "thead")
	var row := _table_row(built["rows"], "trow")
	var head_node := WikiRow.new()
	head_node.size = Vector2(width, (head["rect"] as Rect2).size.y)
	head_node.show_row(head, false)
	var row_node := WikiRow.new()
	row_node.size = Vector2(width, (row["rect"] as Rect2).size.y)
	row_node.show_row(row, false)
	var head_age := head_node.get_node_or_null("Col4") as Label
	var row_age := row_node.get_node_or_null("Cell4") as Label
	assert_not_null(head_age, "the AGE heading was dropped while its column still fit")
	assert_not_null(row_age, "the AGE cell was dropped while its column still fit")
	assert_almost_eq(head_age.position.x + head_age.size.x,
		row_age.position.x + row_age.size.x, 0.01,
		"the AGE heading and cell drew at different right edges")
	assert_true(head_age.position.x + head_age.size.x <= limit - 8.0 + 0.01,
		"the AGE value entered the chevron gutter")
	assert_null(head_node.get_node_or_null("Col5"),
		"the OVR heading was clamped over its neighbour instead of clipped at the gutter")
	assert_null(row_node.get_node_or_null("Cell5"),
		"the OVR cell was clamped over its neighbour instead of clipped at the gutter")
	head["scroll_x"] = 60.0
	row["scroll_x"] = 60.0
	head_node.show_row(head, false)
	row_node.show_row(row, false)
	var head_ovr := head_node.get_node_or_null("Col5") as Label
	var row_ovr := row_node.get_node_or_null("Cell5") as Label
	assert_not_null(head_ovr, "scrolling sideways did not reveal the OVR heading")
	assert_not_null(row_ovr, "scrolling sideways did not reveal the OVR cell")
	var head_age_scrolled := head_node.get_node_or_null("Col4") as Label
	var row_age_scrolled := row_node.get_node_or_null("Cell4") as Label
	assert_true(head_age_scrolled.position.x + head_age_scrolled.size.x
		<= head_ovr.position.x + 0.01,
		"the OVR heading overlapped the AGE heading after scrolling")
	assert_true(row_age_scrolled.position.x + row_age_scrolled.size.x
		<= row_ovr.position.x + 0.01,
		"the OVR cell overlapped the AGE cell after scrolling")
	head_node.free()
	row_node.free()


func test_the_name_and_date_zones_follow_the_horizontal_offset() -> void:
	var block := {
		"k": "table", "fixed": true, "pinned": 2, "cols": ["A", "B", "C", "D", "E"],
		"min_widths": [40.0, 100.0, 50.0, 80.0, 60.0], "text_cols": [1, 2, 3],
		"club_cell": 3,
		"rows": [{"cells": ["1", "Two", "Three", "Club", "Date"],
			"target": {"page": "team", "id": "ENG-MUN1"}, "dates": {3: "2026-08-01"}}],
	}
	var built := WikiBodyLayout.build([block], 300.0, false, false)
	var row := _table_row(built["rows"], "trow")
	var rect: Rect2 = row["rect"]
	row["scroll_x"] = 0.0
	var zones := WikiBodyLayout.name_zones(row, rect)
	assert_eq(zones.size(), 1, "the scrolled row lost its name zone")
	assert_almost_eq((zones[0]["rect"] as Rect2).position.x, 190.0, 0.01,
		"the name zone did not start at its column")
	var dates := WikiTableLayout.date_zones(row, 0.0)
	assert_eq(dates.size(), 1, "the scrolled row lost its date zone")
	assert_almost_eq((dates[0]["rect"] as Rect2).position.x, 190.0, 0.01,
		"the date zone did not start at its column")
	row["scroll_x"] = 30.0
	zones = WikiBodyLayout.name_zones(row, rect)
	assert_almost_eq((zones[0]["rect"] as Rect2).position.x, 160.0, 0.01,
		"the name zone ignored the horizontal offset")
	dates = WikiTableLayout.date_zones(row, 0.0)
	assert_almost_eq((dates[0]["rect"] as Rect2).position.x, 160.0, 0.01,
		"the date zone ignored the horizontal offset")


func test_the_body_scrolls_horizontally_and_keeps_the_head_in_sync() -> void:
	var body := WikiBody.new()
	add_child(body)
	body.size = Vector2(500.0, 400.0)
	body.set_page(_page(), false)
	assert_almost_eq(body.scroll_x_max(), 910.0 - (500.0 - WikiTableLayout.OPEN_PAD), 0.01,
		"the body lost its horizontal range")
	body.scroll_x_by(100.0)
	assert_almost_eq(body.scroll_x, 100.0, 0.01, "the body did not scroll sideways")
	var head := _table_row(body.rows(), "thead")
	var row := _table_row(body.rows(), "trow")
	assert_almost_eq(float(head.get("scroll_x", -1.0)), 100.0, 0.01,
		"the sticky head ignored the horizontal offset")
	assert_almost_eq(float(row.get("scroll_x", -1.0)), 100.0, 0.01,
		"a data row ignored the horizontal offset")
	body.scroll_x_by(100000.0)
	assert_almost_eq(body.scroll_x, 910.0 - (500.0 - WikiTableLayout.OPEN_PAD), 0.01,
		"a horizontal scroll past the end did not clamp")
	body.scroll_x_by(-100000.0)
	assert_eq(body.scroll_x, 0.0, "a horizontal scroll past the start did not clamp")
	body.queue_free()


func test_reset_and_keep_scroll_modes_preserve_the_page_position() -> void:
	var body := WikiBody.new()
	add_child(body)
	body.size = Vector2(500.0, 90.0)
	body.set_page(_page(12), false)
	assert_gt(body.max_scroll(), 0.0, "the tall squad table did not overflow")
	body.scroll_to(60.0)
	body.scroll_x_by(120.0)
	body.set_page(_page(12), false, true)
	assert_almost_eq(body.scroll, 60.0, 0.01, "a kept-scroll refresh reset the page position")
	assert_almost_eq(body.scroll_x, 120.0, 0.01, "a kept-scroll refresh reset the horizontal offset")
	body.set_page(_page(12), false)
	assert_eq(body.scroll, 0.0, "a page change kept the old vertical scroll")
	assert_eq(body.scroll_x, 0.0, "a page change kept the old horizontal scroll")
	body.queue_free()


func test_a_pinned_row_draws_its_strip_flag_and_scrollbar_as_controls() -> void:
	var row := WikiRow.new()
	add_child(row)
	row.size = Vector2(400.0, 24.0)
	row.show_row({
		"k": "trow", "abs": true, "pinned": 2, "widths": [36.0, 148.0, 74.0, 108.0],
		"cols": ["#", "PLAYER", "NAT", "REG"], "cells": ["1", "P. Name", "BRA", "REGISTERED"],
		"text_cols": [1, 2, 3], "flag_col": 2, "flag": "BRA", "scroll_x": 50.0, "index": 0,
		"club_cell": 1, "target": {"page": "player", "id": "p1"},
	}, false, WikiClubPalette.neutral())
	assert_not_null(row.get_node_or_null("PinBg"), "the scrolled row drew no pinned strip")
	assert_not_null(row.get_node_or_null("PinRule"), "the pinned strip drew no divider")
	var cell0 := row.get_node_or_null("Cell0") as Label
	assert_not_null(cell0, "the pinned number cell is missing")
	assert_almost_eq(cell0.position.x, 6.0, 0.01, "a pinned cell scrolled with the others")
	var flag := row.get_node_or_null("Flag0") as TextureRect
	assert_not_null(flag, "the NAT column drew no country flag")
	assert_not_null(flag.texture, "the NAT flag had no texture")
	var reg := row.get_node_or_null("Cell3") as Label
	assert_not_null(reg, "the scrolled REG cell is missing")
	assert_almost_eq(reg.position.x, (36.0 + 148.0 + 74.0) - 50.0 + 6.0, 0.01,
		"the scrolled cell ignored the horizontal offset")
	row.show_row({
		"k": "hscroll", "content_w": 910.0, "view_w": 500.0, "scroll_x": 410.0,
	}, false, WikiClubPalette.neutral())
	assert_not_null(row.get_node_or_null("Track"), "the table drew no horizontal scrollbar")
	var thumb := row.get_node_or_null("Thumb") as ColorRect
	assert_not_null(thumb, "the scrollbar drew no thumb")
	assert_gt(thumb.position.x, 0.0, "the scrollbar thumb did not track the horizontal offset")
	row.queue_free()


func test_drag_and_wheel_route_horizontal_travel_to_the_table() -> void:
	var host := _ScrollScreen.new()
	add_child(host)
	var body := WikiBody.new()
	host.add_child(body)
	body.size = Vector2(500.0, 200.0)
	body.set_page(_page(12), false)
	host.body = body
	host.touch = true
	var input := WikiScreenInput.new(host)
	input.scroll_by(2.0, 80.0)
	assert_almost_eq(body.scroll_x, 80.0, 0.01, "a horizontal drag did not move the table")
	assert_eq(body.scroll, 0.0, "a horizontal drag scrolled the page vertically")
	var before_y: float = body.scroll
	input.scroll_by(80.0, 2.0)
	assert_gt(body.scroll, before_y, "a vertical drag did not scroll the page")
	assert_almost_eq(body.scroll_x, 80.0, 0.01, "a vertical drag moved the table sideways")
	var event := InputEventMouseButton.new()
	event.pressed = true
	event.button_index = MOUSE_BUTTON_WHEEL_DOWN
	event.shift_pressed = true
	var seen := body.scroll_x
	assert_true(input.wheel(event), "Shift+wheel was not claimed by the overflowing table")
	assert_gt(body.scroll_x, seen, "Shift+wheel did not scroll the table")
	var side := InputEventMouseButton.new()
	side.pressed = true
	side.button_index = MOUSE_BUTTON_WHEEL_RIGHT
	seen = body.scroll_x
	assert_true(input.wheel(side), "the horizontal wheel was not claimed by the table")
	assert_gt(body.scroll_x, seen, "the horizontal wheel did not scroll the table")
	var plain := InputEventMouseButton.new()
	plain.pressed = true
	plain.button_index = MOUSE_BUTTON_WHEEL_DOWN
	assert_false(input.wheel(plain), "a plain vertical wheel was stolen from the page")
	body.size = Vector2(1200.0, 400.0)
	body.set_page(_page(12), false)
	assert_false(input.wheel(event), "Shift+wheel was claimed without an overflow")
	host.queue_free()


class _ScrollScreen:
	extends Control
	var body: WikiBody = null
	var strip := WikiPageStrip.new()
	var drag_from := Vector2(-10000, -10000)
	var touch := false
	var holding := false
	var buttons: Array = []
	var ffp_clear = null
	var ui_scale := 1.0

	func design_vp() -> Vector2:
		return Vector2(1200.0, 800.0)
