extends GdToolsTest


const VIEWS := [
	"res://ui/components/wiki_row_cells.gd",
	"res://ui/components/wiki_row_chart.gd",
	"res://ui/components/wiki_row_chrome.gd",
	"res://ui/components/wiki_row_grid.gd",
	"res://ui/components/wiki_row_head.gd",
	"res://ui/components/wiki_row_paint.gd",
	"res://ui/components/wiki_row_scroll.gd",
	"res://ui/components/wiki_row_table.gd",
]


func _row(row: Dictionary, hovered: bool = false) -> WikiRow:
	var node := WikiRow.new()
	add_child(node)
	node.size = Vector2(640.0, 24.0)
	node.row = row
	node.show_row(row, hovered)
	return node


func _label_in(node: Control, text: String) -> Label:
	for child in node.get_children():
		if child is Label and (child as Label).text == text:
			return child as Label
	return null


func test_the_dispatcher_routes_each_kind_to_its_view() -> void:
	for sample in [
		{"k": "section", "text": "LEAGUE TABLE"},
		{"k": "note", "text": "No results yet."},
		{"k": "kv", "items": [["POSITION", "1", true], ["POINTS", "30", false]], "cols": 2},
		{"k": "bar", "label": "PRESS", "value": 0.6},
		{"k": "chip", "text": "ARSENAL", "accent": "#ff0000",
			"target": {"page": "team", "id": "ENG-ARS1"}},
		{"k": "thead", "cols": ["#", "CLUB"], "widths": [0.2, 0.8], "text_cols": [1]},
		{"k": "trow", "cells": ["1", "Arsenal"], "widths": [0.2, 0.8], "text_cols": [1],
			"index": 0, "target": {"page": "team", "id": "ENG-ARS1"}},
		{"k": "gridrow", "groups": [{"title": "TECHNIQUE", "cells": [["PASSING", "80"]]}],
			"cols": 1, "row_h": 22.0},
		{"k": "door", "text": "FULL", "accent": "#ff0000", "on": true},
	]:
		var node := _row(sample)
		node.size = Vector2(640.0, 96.0 if str(sample["k"]) == "gridrow" else 24.0)
		node.show_row(sample, false)
		assert_gt(node.get_child_count(), 0, "a %s row built no children" % str(sample["k"]))
		node.queue_free()


func test_the_chart_rows_paint_their_axes_lines_and_notes() -> void:
	var curve := _row({
		"k": "curve", "history": [{"age": 17.0, "ovr": 60}, {"age": 18.0, "ovr": 64}],
		"projection": [{"age": 18.0, "ovr": 64}, {"age": 22.0, "ovr": 72}],
		"current": [18.0, 64], "peak": 24.0, "y_min": 50, "y_max": 80,
		"age_min": 16.0, "age_max": 30.0, "accent": "#4a90d9", "label": "RISING",
	})
	curve.size = Vector2(640.0, 120.0)
	curve.show_row(curve.row, false)
	assert_gt(curve.get_child_count(), 8, "the curve painted too few children")
	assert_null(_label_in(curve, "RISING"), "the curve painted its note over the plot")
	curve.queue_free()
	var spark := _row({
		"k": "spark", "points": [{"position": 1}, {"position": 5}, {"position": 3}],
		"clubs": 20, "best": 1, "worst": 5, "place": 3, "accent": "#4a90d9",
	})
	spark.size = Vector2(640.0, 60.0)
	spark.show_row(spark.row, false)
	assert_gt(spark.get_child_count(), 8, "the position chart painted too few children")
	assert_not_null(_label_in(spark, "1"), "the position chart lost its top label")
	assert_not_null(_label_in(spark, "POS"), "the position chart lost its POS caption")
	assert_not_null(_label_in(spark, "DAY 1"), "the position chart lost its day caption")
	assert_not_null(_label_in(spark, "FIXTURE DAYS"), "the position chart lost its axis caption")
	spark.queue_free()
	var lone := _row({"k": "spark", "points": [{"position": 1}], "clubs": 20})
	assert_eq(lone.get_child_count(), 0, "a one-point chart painted a line")
	lone.queue_free()


func test_a_row_badge_and_a_chip_paint_their_own_children() -> void:
	var badge := _row({
		"k": "trow", "cells": ["Kid", "ST", "17", "62"], "widths": [0.3, 0.2, 0.2, 0.3],
		"text_cols": [0, 1], "index": 1, "accent": "#4a90d9",
		"action": {"text": "PROMOTE", "id": "promote:x", "enabled": true},
	}, true)
	badge.size = Vector2(640.0, 28.0)
	badge.show_row(badge.row, true)
	assert_not_null(_label_in(badge, "PROMOTE"), "an enabled promote badge painted no label")
	badge.queue_free()
	var chip := _row({
		"k": "chip", "text": "ARSENAL", "accent": "", "flag": EntityLabel.flag("ENG"),
		"target": {"page": "team", "id": "ENG-ARS1"},
	}, true)
	chip.show_row(chip.row, true)
	assert_gt(chip.get_child_count(), 2, "a flagged chip painted no stripe and label")
	chip.queue_free()
	var plain := _row({"k": "chip", "text": "ARSENAL", "accent": ""}, true)
	plain.show_row(plain.row, true)
	assert_gt(plain.get_child_count(), 1, "an accentless chip painted no fallback stripe")
	plain.queue_free()


func test_a_door_lights_up_and_clears_between_rows() -> void:
	var door := _row({"k": "door", "text": "FULL"}, true)
	door.show_row(door.row, true)
	assert_gt(door.get_child_count(), 0, "a hovered door painted nothing")
	assert_not_null(_label_in(door, "FULL"), "the door lost its label")
	door.show_row({"k": "section", "text": "SQUAD"}, false)
	assert_null(_label_in(door, "FULL"), "the row kept its previous door")
	assert_not_null(_label_in(door, "SQUAD"), "the row painted no section")
	door.queue_free()


func test_the_row_views_paint_nothing_by_hand() -> void:
	for path in VIEWS:
		var text := FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s did not load" % path)
		assert_eq(text.find("func _draw("), -1, "%s still owns a _draw" % path)
		assert_eq(text.find("draw_rect"), -1, "%s still draws rectangles" % path)
		assert_eq(text.find("draw_string"), -1, "%s still draws strings" % path)
		assert_eq(text.find("\nconst "), -1, "%s forked the palette" % path)


func test_the_row_views_share_the_theme_ink() -> void:
	var row := _row({"k": "bar", "label": "PRESS", "value": 0.6})
	assert_eq(WikiRowPaint.chip_accent(), UiTheme.color(&"chip_accent"),
		"the row views forked the chip accent")
	assert_eq(WikiRowPaint.fill(), UiTheme.color(&"uecl"),
		"the row views forked the chart fill")
	assert_eq(WikiRowPaint.chip(true).a, 1.0, "a hovered chip lost its alpha")
	assert_true(WikiRowPaint.accent({"accent": "#ff0000"}, Color.WHITE).is_equal_approx(
		Color("#ff0000")), "the row ignored its own accent")
	row.queue_free()


func test_a_key_value_pair_stacks_without_touching_inside_its_row() -> void:
	var row := WikiRow.new()
	add_child(row)
	var line_h: float = WikiBodyLayout.kv_label_h() + WikiBodyLayout.kv_value_line() \
		+ WikiBodyLayout.KV_BOTTOM
	assert_almost_eq(line_h, 52.0, 0.01, "a single-line kv line lost its measured height")
	row.size = Vector2(320.0, line_h)
	row.row = {"k": "kv", "items": [["POSITION", "1", true], ["CASH", "£119.2M", false]],
		"cols": 2}
	row.show_row(row.row, false)
	var bold := UiTheme.bold()
	for i in range(2):
		var key: Label = row.get_node("Key%d" % i)
		var val: Label = row.get_node("Val%d" % i)
		var key_px: int = key.get_theme_font_size("font_size")
		var val_px: int = val.get_theme_font_size("font_size")
		assert_gte(key.position.y, 0.0, "key %d starts above its row" % i)
		assert_lte(key.position.y + bold.get_height(key_px), val.position.y,
			"key %d runs into its value" % i)
		assert_lte(val.position.y + val.size.y, line_h + 0.01,
			"value %d runs out of its row" % i)
		assert_almost_eq(val.position.y + bold.get_ascent(val_px), 34.0, 0.01,
			"value %d left the shared baseline" % i)
	var big: Label = row.get_node("Val0")
	var small: Label = row.get_node("Val1")
	assert_almost_eq(big.position.y + big.size.y, 40.8, 0.01,
		"the 17px value label did not end at 40.8")
	assert_almost_eq(small.position.y + small.size.y, 39.2, 0.01,
		"the 13px value label did not end at 39.2")
	row.queue_free()


func test_the_kv_painter_measures_big_and_small_values_inside_their_line() -> void:
	var row := WikiRow.new()
	add_child(row)
	var line_h: float = WikiBodyLayout.kv_label_h() + WikiBodyLayout.kv_value_line() \
		+ WikiBodyLayout.KV_BOTTOM
	row.size = Vector2(640.0, line_h)
	row.show_row({"k": "kv", "cols": 2, "gutter": 12.0,
		"items": [["REGISTERED", "20 / 25", true], ["ASSOCIATION", "20 / 4", false]]}, false)
	var key0: Label = row.get_node("Key0")
	var val0: Label = row.get_node("Val0")
	var val1: Label = row.get_node("Val1")
	assert_eq(key0.get_theme_font_size("font_size"), 10, "the kv key left the 10px band")
	assert_eq(val0.get_theme_font_size("font_size"), 17, "the big kv value lost 17px")
	assert_eq(val1.get_theme_font_size("font_size"), 13, "the small kv value lost 13px")
	for val in [val0, val1]:
		var px: int = val.get_theme_font_size("font_size")
		var ascent: float = val.get_theme_font("font").get_ascent(px)
		assert_almost_eq(val.position.y + ascent, 34.0, 0.01,
			"the kv values do not share baseline 34")
		assert_lte(val.position.y + val.size.y, line_h + 0.01,
			"a kv value runs out of its 48-unit line")
	assert_almost_eq(val0.position.y + val0.size.y, 40.8, 0.01,
		"the 17px value label did not end at 40.8")
	assert_almost_eq(val1.position.y + val1.size.y, 39.2, 0.01,
		"the 13px value label did not end at 39.2")
	row.queue_free()


func test_a_wrapped_kv_line_starts_its_value_on_the_label_band() -> void:
	var row := WikiRow.new()
	add_child(row)
	var line_h: float = WikiBodyLayout.kv_label_h() + WikiBodyLayout.kv_value_line() \
		+ WikiBodyLayout.KV_BOTTOM
	row.size = Vector2(320.0, line_h)
	row.show_row({"k": "kv", "wrap": true, "cols": 1, "items": [
		["ASSOCIATION", "20 / 4", false]]}, false)
	var key: Label = row.get_node("Key0")
	var val: Label = row.get_node("Val0")
	assert_almost_eq(key.position.y, WikiBodyLayout.kv_top_pad(), 0.01,
		"the wrapped key left the top band")
	assert_almost_eq(val.position.y, WikiBodyLayout.kv_label_h(), 0.01,
		"the wrapped value did not start on the label band")
	assert_almost_eq(val.size.y, WikiBodyLayout.kv_value_line(), 0.01,
		"a one-line wrapped value lost its value line")
	assert_almost_eq(val.position.y + val.size.y + WikiBodyLayout.KV_BOTTOM, line_h, 0.01,
		"the wrapped value lost its bottom clear")
	row.queue_free()


func test_a_facts_row_keeps_the_34_unit_floor() -> void:
	var built := WikiBodyLayout.build([{"k": "facts", "items": [
		{"label": "CAPACITY", "value": "74,310"}]}], 640.0, false, false)
	var row: Dictionary = built["rows"][0]
	assert_eq(str(row.get("k", "")), "fact", "a facts block did not build a fact row")
	assert_almost_eq((row["rect"] as Rect2).size.y, WikiBodyLayout.KV_H, 0.01,
		"a one-line facts row left the 34-unit floor")
	assert_eq(WikiBodyLayout.KV_H, 34.0, "the facts floor moved")


func _curve_row(data: Dictionary) -> WikiRow:
	var row := _row(data)
	row.size = Vector2(640.0, 156.0)
	row.show_row(row.row, false)
	return row


func test_the_curve_paints_a_legend_captions_and_connected_dashes() -> void:
	var row := _curve_row({
		"k": "curve",
		"history": [{"age": 16.0, "ovr": 60}, {"age": 17.0, "ovr": 63}, {"age": 18.0, "ovr": 66}],
		"projection": [{"age": 18.0, "ovr": 66}, {"age": 19.0, "ovr": 68}, {"age": 20.0, "ovr": 70},
			{"age": 21.0, "ovr": 71}, {"age": 22.0, "ovr": 72}],
		"current": [18.0, 66], "peak": 24.0, "y_min": 60, "y_max": 75,
		"age_min": 16.0, "age_max": 26.0, "accent": "#4a90d9",
	})
	for text in ["HISTORY", "PROJECTION", "NOW", "PEAK", "OVR", "AGE", "75", "60", "16", "26"]:
		var label := _label_in(row, text)
		assert_not_null(label, "the curve lost its %s label" % text)
		assert_gte(label.get_theme_font_size("font_size"), 10, "%s is under the reading floor" % text)
	var dashes := 0
	for child in row.get_children():
		if str(child.name).begins_with("Projection"):
			dashes += 1
	assert_gt(dashes, 2, "the projection did not paint as a dashed line")
	var history := false
	for child in row.get_children():
		if str(child.name).begins_with("History"):
			history = true
	assert_true(history, "the history solid line vanished")
	row.queue_free()


func test_a_short_curve_span_still_paints_a_dash_and_bends_stay_connected() -> void:
	var host := Control.new()
	add_child(host)
	host.size = Vector2(300.0, 200.0)
	WikiRowChart._dash(host, "Short", Color.WHITE, [Vector2(10.0, 10.0), Vector2(13.0, 10.0)])
	assert_eq(host.get_child_count(), 1, "a short span painted no visible dash")
	host.queue_free()
	var bend := Control.new()
	add_child(bend)
	bend.size = Vector2(300.0, 200.0)
	WikiRowChart._dash(bend, "Bend", Color.WHITE,
		[Vector2(0.0, 0.0), Vector2(100.0, 0.0), Vector2(100.0, 100.0)])
	var drawn := 0.0
	for child in bend.get_children():
		drawn += (child as Control).size.x
	assert_between(drawn, 100.0, 140.0, "the dash walker lost its 6-on 4-off stride")
	bend.queue_free()


func test_the_curve_anchors_history_and_projection_at_now() -> void:
	var day_one := _curve_row({
		"k": "curve", "history": [{"age": 18.0, "ovr": 64}],
		"projection": [{"age": 18.0, "ovr": 64}, {"age": 19.0, "ovr": 67}, {"age": 20.0, "ovr": 70}],
		"current": [18.0, 64], "peak": 25.0, "y_min": 55, "y_max": 78,
		"age_min": 16.0, "age_max": 28.0, "accent": "#4a90d9",
	})
	var history_nodes := 0
	var projection_nodes := 0
	for child in day_one.get_children():
		if str(child.name).begins_with("History"):
			history_nodes += 1
		if str(child.name).begins_with("Projection"):
			projection_nodes += 1
	assert_eq(history_nodes, 0, "day one drew a solid history line")
	assert_gt(projection_nodes, 1, "day one lost its dashed projection")
	day_one.queue_free()
	var later := _curve_row({
		"k": "curve", "history": [{"age": 17.0, "ovr": 60}, {"age": 18.0, "ovr": 64}],
		"projection": [{"age": 18.0, "ovr": 64}, {"age": 19.0, "ovr": 67}, {"age": 20.0, "ovr": 70}],
		"current": [18.0, 64], "peak": 25.0, "y_min": 55, "y_max": 78,
		"age_min": 16.0, "age_max": 28.0, "accent": "#4a90d9",
	})
	var solid := 0
	for child in later.get_children():
		if str(child.name).begins_with("History"):
			solid += 1
	assert_gt(solid, 0, "an older snapshot lost its solid history line")
	later.queue_free()


func test_the_now_label_flips_left_and_the_legend_wraps_on_a_phone() -> void:
	var row := _curve_row({
		"k": "curve", "history": [{"age": 16.0, "ovr": 60}, {"age": 29.6, "ovr": 80}],
		"projection": [{"age": 29.6, "ovr": 80}, {"age": 30.0, "ovr": 80}],
		"current": [29.6, 80], "peak": 30.0, "y_min": 60, "y_max": 85,
		"age_min": 16.0, "age_max": 30.0, "accent": "#4a90d9",
	})
	var label := _label_in(row, "80")
	assert_not_null(label, "the NOW value vanished")
	var dot := row.get_node_or_null("Now") as Control
	assert_not_null(dot, "the NOW dot vanished")
	assert_lte(label.position.x + label.size.x, dot.position.x + dot.size.x + 2.0,
		"the NOW value stayed right of its dot near the edge")
	row.queue_free()
	var phone := WikiRow.new()
	add_child(phone)
	phone.size = Vector2(180.0, 136.0)
	phone.show_row({"k": "curve", "history": [], "projection": [], "current": [],
		"y_min": 60, "y_max": 80, "age_min": 16.0, "age_max": 30.0}, false)
	var peak := _label_in(phone, "PEAK")
	var now := _label_in(phone, "NOW")
	var history := _label_in(phone, "HISTORY")
	assert_not_null(peak, "the wrapped legend lost PEAK")
	assert_not_null(now, "the wrapped legend lost NOW")
	assert_not_null(history, "the wrapped legend lost HISTORY")
	assert_almost_eq(now.position.y, peak.position.y, 0.01,
		"the narrow legend wrapped NOW away from PEAK")
	assert_gt(now.position.y, history.position.y, "the narrow legend did not wrap to two rows")
	phone.size = Vector2(640.0, 156.0)
	phone.show_row({"k": "curve", "history": [], "projection": [], "current": [],
		"y_min": 60, "y_max": 80, "age_min": 16.0, "age_max": 30.0}, false)
	peak = _label_in(phone, "PEAK")
	now = _label_in(phone, "NOW")
	assert_almost_eq(peak.position.y, now.position.y, 0.01,
		"the wide legend did not stay on one row")
	phone.queue_free()


func test_a_curve_with_potential_paints_the_ceiling_line_legend_and_label() -> void:
	var row := _curve_row({
		"k": "curve",
		"history": [{"age": 17.0, "ovr": 60}, {"age": 18.0, "ovr": 64}],
		"projection": [{"age": 18.0, "ovr": 64}, {"age": 22.0, "ovr": 72}],
		"current": [18.0, 64], "peak": 24.0, "potential": 83, "y_min": 50, "y_max": 90,
		"age_min": 16.0, "age_max": 30.0, "accent": "#4a90d9",
	})
	var lines := 0
	for child in row.get_children():
		if str(child.name).begins_with("PotentialLine"):
			lines += 1
	assert_gt(lines, 2, "the main curve lost its potential ceiling hairline")
	var potential := _label_in(row, "POTENTIAL")
	assert_not_null(potential, "the main curve lost its POTENTIAL legend entry")
	for text in ["HISTORY", "PROJECTION", "NOW", "PEAK"]:
		var other := _label_in(row, text)
		assert_almost_eq(potential.position.y, other.position.y, 0.01,
			"the wide legend wrapped %s off the single row" % text)
	var marker := row.get_node_or_null("PotentialLabel") as Label
	assert_not_null(marker, "the main curve lost its POT label")
	assert_eq(marker.text, "POT 83", "the ceiling label drifted")
	assert_almost_eq(marker.position.x + marker.size.x, 624.0, 0.01,
		"a clear right slot should anchor the POT label to the plot edge")
	row.queue_free()
	var plain := _curve_row({
		"k": "curve", "history": [], "projection": [], "current": [18.0, 64],
		"peak": 24.0, "y_min": 50, "y_max": 90, "age_min": 16.0, "age_max": 30.0,
	})
	for child in plain.get_children():
		assert_false(str(child.name).begins_with("PotentialLine"),
			"a curve without potential painted a ceiling line")
	assert_null(_label_in(plain, "POTENTIAL"), "a curve without potential gained a legend entry")
	assert_null(plain.get_node_or_null("PotentialLabel"),
		"a curve without potential painted a ceiling label")
	plain.queue_free()
	var mini := _row({
		"k": "curve", "mini": true, "title": "WONDERKID", "history": [], "projection": [],
		"current": [], "peak": 24.0, "potential": 83, "y_min": 50, "y_max": 90,
		"age_min": 16.0, "age_max": 30.0,
	})
	mini.size = Vector2(360.0, 120.0)
	mini.show_row(mini.row, false)
	for child in mini.get_children():
		assert_false(str(child.name).begins_with("PotentialLine"),
			"a mini curve painted a ceiling hairline")
	assert_null(_label_in(mini, "POTENTIAL"), "a mini curve painted a POTENTIAL legend entry")
	assert_null(mini.get_node_or_null("PotentialLabel"), "a mini curve painted a POT label")
	mini.queue_free()


func test_the_potential_legend_wraps_inside_two_rows_on_a_phone() -> void:
	var phone := WikiRow.new()
	add_child(phone)
	phone.size = Vector2(360.0, 136.0)
	phone.show_row({"k": "curve", "history": [], "projection": [], "current": [],
		"potential": 83, "y_min": 60, "y_max": 90, "age_min": 16.0, "age_max": 30.0}, false)
	var history := _label_in(phone, "HISTORY")
	var projection := _label_in(phone, "PROJECTION")
	var now := _label_in(phone, "NOW")
	var peak := _label_in(phone, "PEAK")
	var potential := _label_in(phone, "POTENTIAL")
	for label in [history, projection, now, peak, potential]:
		assert_not_null(label, "the phone legend lost an item")
	assert_almost_eq(history.position.y, projection.position.y, 0.01,
		"the phone legend split HISTORY and PROJECTION")
	assert_gt(now.position.y, history.position.y, "the phone legend did not wrap")
	assert_almost_eq(now.position.y, peak.position.y, 0.01,
		"the phone legend split NOW and PEAK")
	assert_almost_eq(peak.position.y, potential.position.y, 0.01,
		"the phone legend split PEAK and POTENTIAL")
	phone.queue_free()


func test_the_potential_label_flips_left_when_now_and_peak_hold_the_edge() -> void:
	var row := _curve_row({
		"k": "curve", "history": [{"age": 16.0, "ovr": 70}, {"age": 29.6, "ovr": 90}],
		"projection": [{"age": 29.6, "ovr": 90}, {"age": 30.0, "ovr": 90}],
		"current": [29.6, 90], "peak": 30.0, "potential": 90, "y_min": 70, "y_max": 93,
		"age_min": 16.0, "age_max": 30.0, "accent": "#4a90d9",
	})
	var marker := row.get_node_or_null("PotentialLabel") as Label
	assert_not_null(marker, "the edge-collision curve dropped its POT label")
	var plot := Rect2(30.0, 36.0, 596.0, 98.0)
	var peak := row.get_node("Peak") as Control
	var now := row.get_node("NowLabel") as Control
	var rect := marker.get_rect()
	assert_true(plot.encloses(rect), "the flipped POT label left the plot")
	assert_false(rect.intersects(peak.get_rect()), "the POT label overlapped the PEAK label")
	assert_false(rect.intersects(now.get_rect()), "the POT label overlapped the NOW label")
	assert_almost_eq(marker.position.x, plot.position.x + 4.0, 0.01,
		"the POT label did not flip to the left slot")
	row.queue_free()
	var host := Control.new()
	add_child(host)
	host.size = Vector2(200.0, 120.0)
	var covered := Rect2(0.0, 0.0, 400.0, 400.0)
	WikiRowChart._place_potential_label(host, Rect2(30.0, 30.0, 120.0, 60.0), 90, 60.0,
		Color(1.0, 0.8, 0.2), covered, covered)
	assert_eq(host.get_child_count(), 0,
		"a fully obstructed plot still forced the POT label over traffic")
	host.queue_free()
