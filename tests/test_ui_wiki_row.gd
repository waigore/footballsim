extends GdToolsTest


const VIEWS := [
	"res://ui/components/wiki_row_chart.gd",
	"res://ui/components/wiki_row_chrome.gd",
	"res://ui/components/wiki_row_grid.gd",
	"res://ui/components/wiki_row_paint.gd",
	"res://ui/components/wiki_row_table.gd",
	"res://ui/components/wiki_row_values.gd",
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
	var line_h: float = WikiBodyLayout.KV_LABEL_H + WikiBodyLayout.KV_VALUE_LINE \
		+ WikiBodyLayout.KV_BOTTOM
	assert_almost_eq(line_h, 48.0, 0.01, "a single-line kv line lost its 48-unit height")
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
		assert_almost_eq(val.position.y + bold.get_ascent(val_px), 30.0, 0.01,
			"value %d left the shared baseline" % i)
	var big: Label = row.get_node("Val0")
	var small: Label = row.get_node("Val1")
	assert_almost_eq(big.position.y + big.size.y, 36.8, 0.01,
		"the 17px value label did not end at 36.8")
	assert_almost_eq(small.position.y + small.size.y, 35.2, 0.01,
		"the 13px value label did not end at 35.2")
	row.queue_free()


func test_the_kv_painter_measures_big_and_small_values_inside_their_line() -> void:
	var row := WikiRow.new()
	add_child(row)
	var line_h: float = WikiBodyLayout.KV_LABEL_H + WikiBodyLayout.KV_VALUE_LINE \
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
		assert_almost_eq(val.position.y + ascent, 30.0, 0.01,
			"the kv values do not share baseline 30")
		assert_lte(val.position.y + val.size.y, line_h + 0.01,
			"a kv value runs out of its 48-unit line")
	assert_almost_eq(val0.position.y + val0.size.y, 36.8, 0.01,
		"the 17px value label did not end at 36.8")
	assert_almost_eq(val1.position.y + val1.size.y, 35.2, 0.01,
		"the 13px value label did not end at 35.2")
	row.queue_free()


func test_a_wrapped_kv_line_starts_its_value_on_the_label_band() -> void:
	var row := WikiRow.new()
	add_child(row)
	var line_h: float = WikiBodyLayout.KV_LABEL_H + WikiBodyLayout.KV_VALUE_LINE \
		+ WikiBodyLayout.KV_BOTTOM
	row.size = Vector2(320.0, line_h)
	row.show_row({"k": "kv", "wrap": true, "cols": 1, "items": [
		["ASSOCIATION", "20 / 4", false]]}, false)
	var key: Label = row.get_node("Key0")
	var val: Label = row.get_node("Val0")
	assert_almost_eq(key.position.y, 0.0, 0.01, "the wrapped key left the top band")
	assert_almost_eq(val.position.y, WikiBodyLayout.KV_LABEL_H, 0.01,
		"the wrapped value did not start on the label band")
	assert_almost_eq(val.size.y, WikiBodyLayout.KV_VALUE_LINE, 0.01,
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


func _grid_row(groups: Array, width: float, cols: int, row_h: float) -> WikiRow:
	var row := WikiRow.new()
	add_child(row)
	var deepest := 0
	for raw in groups:
		deepest = maxi(deepest, ((raw as Dictionary).get("cells", []) as Array).size())
	var height: float = WikiBodyLayout.GRID_CARD_TOP + WikiBodyLayout.GRID_HEAD + 1.0 \
		+ WikiBodyLayout.GRID_CARD_HEAD_GAP + float(deepest) * row_h
	row.size = Vector2(width, height)
	row.show_row({"k": "gridrow", "groups": groups, "cols": cols, "row_h": row_h}, false)
	return row


func _card_groups() -> Array:
	return [
		{"title": "ATTACKING", "cells": [
			["CRO", "56", "CROSSING",
				{"metric": "crossing", "value": 56.0, "compared": 62.0, "cue": "P94"}],
			["FIN", "81", "FINISHING",
				{"metric": "finishing", "value": 81.0, "compared": 77.0}],
			["HEA", "82", "HEADING", {"metric": "heading_accuracy", "value": 82.0}],
		]},
		{"title": "DEFENDING", "cells": [
			["MRK", "45", "MARKING",
				{"metric": "marking_awareness", "value": 45.0, "compared": 45.0}],
			["STT", "42", "STANDING TACKLE", {"metric": "standing_tackle", "value": 42.0}],
			["SLT", "35", "SLIDING TACKLE", {"metric": "sliding_tackle", "value": 35.0}],
		]},
	]


func test_the_rating_bands_and_delta_colours_match_the_rules() -> void:
	var bands := {85: "elite", 84: "strong", 75: "strong", 74: "solid",
		60: "solid", 59: "weak", 0: "weak"}
	for value in bands:
		assert_eq(AttrView.band(int(value)), str(bands[value]),
			"band %d left the published thresholds" % int(value))
	assert_true(WikiRowPaint.band_colour(85).is_equal_approx(UiTheme.color(&"gold")),
		"85 did not read gold")
	assert_true(WikiRowPaint.band_colour(84).is_equal_approx(UiTheme.color(&"live")),
		"84 did not read live green")
	assert_true(WikiRowPaint.band_colour(74).is_equal_approx(UiTheme.color(&"text")),
		"74 did not read text white")
	assert_true(WikiRowPaint.band_colour(59).is_equal_approx(UiTheme.color(&"danger")),
		"59 did not read danger red")
	assert_eq(AttrView.delta(78.6, 72.4), 7, "delta did not round half up first")
	assert_eq(AttrView.delta(70.0, 70.4), 0, "equal half-up values made a delta")
	assert_eq(AttrView.delta(60.4, 60.6), -1, "a half-up drop did not read -1")
	assert_eq(AttrView.delta_text(4), "+4", "a positive delta lost its sign")
	assert_eq(AttrView.delta_text(-7), "-7", "a negative delta lost its sign")
	assert_eq(AttrView.delta_text(0), "0", "a zero delta did not read 0")
	assert_true(WikiRowValues.delta_colour(4).is_equal_approx(UiTheme.color(&"live")),
		"a positive delta did not read live green")
	assert_true(WikiRowValues.delta_colour(-7).is_equal_approx(UiTheme.color(&"danger")),
		"a negative delta did not read danger red")
	assert_true(WikiRowValues.delta_colour(0).is_equal_approx(UiTheme.color(&"dim")),
		"a zero delta did not read dim")


func test_a_grid_group_paints_a_framed_card_stripes_full_names_and_value_cues() -> void:
	var row := _grid_row(_card_groups(), 500.0, 1, WikiBodyLayout.GRID_ROW)
	var card := row.get_node_or_null("Card0") as Panel
	assert_not_null(card, "the grid group painted no card")
	if card != null:
		assert_almost_eq(card.position.x, 0.0, 0.01, "the card left the left edge")
		assert_almost_eq(card.size.x, 500.0, 0.01, "the card lost the cell width")
		assert_almost_eq(card.size.y, row.size.y, 0.01, "the card lost the row height")
		var box := card.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(box, "the card painted no StyleBoxFlat")
		if box != null:
			assert_true(box.bg_color.is_equal_approx(Color(1, 1, 1, 0.02)),
				"the card fill drifted")
			assert_eq(box.border_width_left, 1, "the card border lost its 1-unit width")
			assert_true(box.border_color.is_equal_approx(Color(1, 1, 1, 0.07)),
				"the card border drifted")
			assert_eq(box.corner_radius_top_left, 6, "the card corners lost their 6-unit radius")
	var title := row.get_node_or_null("Group0") as Label
	assert_not_null(title, "the card painted no group title")
	if title != null:
		assert_eq(title.text, "ATTACKING", "the group title drifted")
		assert_eq(title.get_theme_font_size("font_size"), 10, "the group title left 10 units")
		assert_true(title.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"gold")), "the neutral group title lost its gold ink")
	var rule := row.get_node_or_null("Rule0") as ColorRect
	assert_not_null(rule, "the card painted no header rule")
	if rule != null:
		assert_almost_eq(rule.size.x, 476.0, 0.01, "the rule lost its inner width")
		assert_almost_eq(rule.size.y, 1.0, 0.01, "the rule lost its 1-unit weight")
		assert_true(rule.color.is_equal_approx(Color(1, 1, 1, 0.10)), "the rule colour drifted")
	var stripe := row.get_node_or_null("Stripe0_1") as ColorRect
	assert_not_null(stripe, "the second row lost its stripe")
	if stripe != null:
		assert_true(stripe.color.is_equal_approx(Color(1, 1, 1, 0.022)),
			"the row stripe colour drifted")
		assert_almost_eq(stripe.size.x, 498.0, 0.01, "the stripe did not span the card")
		var want_y: float = WikiBodyLayout.GRID_CARD_TOP + WikiBodyLayout.GRID_HEAD + 1.0 \
			+ WikiBodyLayout.GRID_CARD_HEAD_GAP + WikiBodyLayout.GRID_ROW
		assert_almost_eq(stripe.position.y, want_y, 0.01, "the second row stripe moved")
	assert_null(row.get_node_or_null("Stripe0_0"), "the first row painted a stripe")
	assert_null(row.get_node_or_null("Stripe0_2"), "an even row painted a stripe")
	var key := row.get_node_or_null("GKey0_0") as Label
	assert_not_null(key, "the first cell painted no label")
	if key != null:
		assert_eq(key.text, "CROSSING", "a wide card did not print the full attribute name")
		assert_eq(key.get_theme_font_size("font_size"), 10, "the label left 10 units")
		assert_true(key.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"soft")), "the label lost soft ink")
	var value := row.get_node_or_null("GVal0_0") as Label
	assert_not_null(value, "the first cell painted no value")
	if value != null:
		assert_eq(value.text, "56", "the viewed value drifted")
		assert_eq(value.get_theme_font_size("font_size"), 13, "the grid value left 13 units")
		assert_true(value.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"danger")), "a 56 value did not read danger red")
		assert_gte(value.size.x, WikiText.width(UiTheme.bold(), "56", 13) - 0.01,
			"a viewed value clipped")
	var cmp := row.get_node_or_null("GCmp0_0") as Label
	assert_not_null(cmp, "the compared cell painted no compared value")
	if cmp != null:
		assert_eq(cmp.text, "vs 62", "the compared value drifted")
		assert_eq(cmp.get_theme_font_size("font_size"), 11, "the compared value left 11 units")
		assert_true(cmp.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"soft")), "the compared value lost soft ink")
	var delta := row.get_node_or_null("GDelta0_0") as Label
	assert_not_null(delta, "the compared cell painted no delta")
	if delta != null:
		assert_eq(delta.text, "-6", "the negative delta drifted")
		assert_true(delta.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"danger")), "a negative delta did not read danger red")
		assert_gte(delta.size.x, WikiText.width(UiTheme.bold(), "-6", 11) - 0.01,
			"a delta clipped")
	var cue := row.get_node_or_null("GCue0_0") as Label
	assert_not_null(cue, "the cell with a percentile painted no cue")
	if cue != null:
		assert_eq(cue.text, "· P94", "the percentile cue drifted")
		assert_eq(cue.get_theme_font_size("font_size"), 10, "the cue left 10 units")
		assert_true(cue.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"dim")), "the cue lost dim ink")
	var pos_delta := row.get_node_or_null("GDelta0_1") as Label
	assert_not_null(pos_delta, "the positive comparison painted no delta")
	if pos_delta != null:
		assert_eq(pos_delta.text, "+4", "a positive delta lost its plus sign")
		assert_true(pos_delta.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"live")), "a positive delta did not read live green")
	var zero_delta := row.get_node_or_null("GDelta1_0") as Label
	assert_not_null(zero_delta, "the equal comparison painted no delta")
	if zero_delta != null:
		assert_eq(zero_delta.text, "0", "an equal comparison did not read 0")
		assert_true(zero_delta.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"dim")), "a zero delta did not read dim")
	assert_null(row.get_node_or_null("GCmp0_2"), "an uncompared cell painted a compared value")
	assert_null(row.get_node_or_null("GDelta0_2"), "an uncompared cell painted a delta")
	assert_null(row.get_node_or_null("GCue0_1"), "a cell without a cue painted a cue")
	row.queue_free()


func test_a_narrow_grid_card_falls_back_to_short_codes_and_keeps_values_whole() -> void:
	var groups := [{"title": "DEFENDING", "cells": [
		["STT", "42", "STANDING TACKLE",
			{"metric": "standing_tackle", "value": 42.0, "compared": 45.0}],
	]}]
	var row := _grid_row(groups, 150.0, 1, WikiBodyLayout.GRID_ROW)
	var items := WikiRowValues.items((groups[0]["cells"] as Array)[0][3], 13)
	WikiRowValues.measure(items)
	var block_w := WikiRowValues.block_width(items)
	var room: float = 150.0 - 2.0 * WikiBodyLayout.GRID_CARD_PAD - block_w - 8.0
	var key := row.get_node_or_null("GKey0_0") as Label
	assert_not_null(key, "the narrow card painted no label")
	if key != null:
		assert_gt(WikiText.width(UiTheme.bold(), "STANDING TACKLE", 10), room,
			"the narrow card's room still fitted the full title")
		assert_eq(key.text, WikiText.fit(UiTheme.bold(), "STT", 10, room),
			"the narrow card did not fall back to the short code")
		assert_lte(key.size.x, maxf(room, 1.0) + 0.01, "the label overflowed its room")
	var cmp := row.get_node_or_null("GCmp0_0") as Label
	assert_not_null(cmp, "the narrow card lost the compared value")
	if cmp != null:
		assert_gte(cmp.size.x, WikiText.width(UiTheme.medium(), "vs 45", 11) - 0.01,
			"the compared value clipped on a narrow card")
	var delta := row.get_node_or_null("GDelta0_0") as Label
	assert_not_null(delta, "the narrow card lost the delta")
	if delta != null:
		assert_eq(delta.text, "-3", "the narrow card delta drifted")
		assert_gte(delta.size.x, WikiText.width(UiTheme.bold(), "-3", 11) - 0.01,
			"the delta clipped on a narrow card")
	row.queue_free()


func test_a_legacy_grid_cell_without_metadata_keeps_its_plain_white_value() -> void:
	var row := _grid_row([{"title": "TECHNIQUE", "cells": [["PASSING", "80"]]}],
		400.0, 1, WikiBodyLayout.GRID_COMPACT_ROW)
	var key := row.get_node_or_null("GKey0_0") as Label
	assert_not_null(key, "the legacy grid painted no key")
	if key != null:
		assert_eq(key.text, "PASSING", "the legacy grid key drifted")
	var value := row.get_node_or_null("GVal0_0") as Label
	assert_not_null(value, "the legacy grid painted no value")
	if value != null:
		assert_eq(value.text, "80", "the legacy grid value drifted")
		assert_eq(value.get_theme_font_size("font_size"), 12, "the legacy value left 12 units")
		assert_true(value.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"text")), "the legacy value lost its white ink")
	assert_null(row.get_node_or_null("GCmp0_0"), "a legacy grid painted a compared value")
	assert_null(row.get_node_or_null("GDelta0_0"), "a legacy grid painted a delta")
	assert_null(row.get_node_or_null("GCue0_0"), "a legacy grid painted a cue")
	row.queue_free()


func test_a_grid_cell_with_partial_metadata_still_reads_its_title_short_code_and_cue() -> void:
	var groups := [{"title": "ATTACKING", "cells": [
		["CRO", "56", "", {"metric": "crossing", "value": 56.0, "cue": "P90"}],
		["FIN", "81", "FINISHING", {"value": 81.0}],
	]}]
	var row := _grid_row(groups, 500.0, 1, WikiBodyLayout.GRID_ROW)
	var first := row.get_node_or_null("GKey0_0") as Label
	assert_not_null(first, "the metric-only cell painted no label")
	if first != null:
		assert_eq(first.text, "CROSSING", "the cell did not derive its title from the metric")
	var cue := row.get_node_or_null("GCue0_0") as Label
	assert_not_null(cue, "a cue without a comparison did not render")
	assert_null(row.get_node_or_null("GCmp0_0"), "a cue without a comparison painted one")
	var second := row.get_node_or_null("GKey0_1") as Label
	assert_not_null(second, "the title-only cell painted no label")
	if second != null:
		assert_eq(second.text, "FINISHING", "the title-only cell lost its full title")
	var legacy_short := _grid_row([{"title": "DEFENDING", "cells": [
		["STT", "42", "STANDING TACKLE", {"value": 42.0}],
	]}], 500.0, 1, WikiBodyLayout.GRID_ROW)
	var short_key := legacy_short.get_node_or_null("GKey0_0") as Label
	assert_not_null(short_key, "the metric-less cell painted no label")
	if short_key != null:
		assert_eq(short_key.text, "STANDING TACKLE",
			"a wide metric-less cell lost its full title")
	legacy_short.queue_free()
	row.queue_free()


func test_a_player_bar_uses_a_measured_value_block_and_band_colours() -> void:
	var row := _row({"k": "bar", "label": "PACE", "value": 0.79,
		"meta": {"metric": "pac", "value": 79.0, "compared": 86.0}})
	row.size = Vector2(420.0, 24.0)
	row.show_row(row.row, false)
	assert_null(row.get_node_or_null("Value"), "a player bar kept the legacy Value label")
	var val := row.get_node_or_null("Val") as Label
	assert_not_null(val, "a player bar painted no viewed value")
	if val != null:
		assert_eq(val.text, "79", "the bar viewed value drifted")
		assert_eq(val.get_theme_font_size("font_size"), 12, "the bar value left 12 units")
		assert_true(val.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"live")), "a 79 bar value did not read live green")
	var cmp := row.get_node_or_null("Cmp") as Label
	assert_not_null(cmp, "a compared bar painted no compared value")
	if cmp != null:
		assert_eq(cmp.text, "vs 86", "the bar compared value drifted")
		assert_eq(cmp.get_theme_font_size("font_size"), 11, "the bar compared value left 11 units")
		assert_true(cmp.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"soft")), "the bar compared value lost soft ink")
	var delta := row.get_node_or_null("Delta") as Label
	assert_not_null(delta, "a compared bar painted no delta")
	if delta != null:
		assert_eq(delta.text, "-7", "the bar delta drifted")
		assert_true(delta.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"danger")), "a negative bar delta did not read danger red")
	var w_val: float = WikiText.width(UiTheme.bold(), "79", 12)
	var w_cmp: float = WikiText.width(UiTheme.medium(), "vs 86", 11)
	var w_delta: float = WikiText.width(UiTheme.bold(), "-7", 11)
	var block_w: float = w_val + 8.0 + w_cmp + 8.0 + w_delta
	var track := row.get_node_or_null("Track") as ColorRect
	assert_not_null(track, "the bar painted no track")
	if track != null:
		assert_almost_eq(track.position.x + track.size.x, 420.0 - block_w - 10.0, 0.01,
			"the bar track did not end 10 units before the value block")
	if val != null:
		assert_almost_eq(val.position.x, 420.0 - block_w, 0.01,
			"the value block did not start at the measured left edge")
		assert_gte(val.size.x, w_val - 0.01, "the bar viewed value clipped")
	assert_null(row.get_node_or_null("Cue"), "a bar without a cue painted one")
	row.queue_free()
	var cue_row := _row({"k": "bar", "label": "SHOOTING", "value": 0.81,
		"meta": {"metric": "sho", "value": 81.0, "compared": 77.0, "cue": "P88"}})
	cue_row.size = Vector2(420.0, 24.0)
	cue_row.show_row(cue_row.row, false)
	var cue := cue_row.get_node_or_null("Cue") as Label
	assert_not_null(cue, "a bar with a percentile painted no cue")
	if cue != null:
		assert_eq(cue.text, "· P88", "the bar percentile cue drifted")
		assert_eq(cue.get_theme_font_size("font_size"), 10, "the bar cue left 10 units")
		assert_true(cue.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"dim")), "the bar cue lost dim ink")
	var plus := cue_row.get_node_or_null("Delta") as Label
	assert_not_null(plus, "the positive bar comparison painted no delta")
	if plus != null:
		assert_eq(plus.text, "+4", "the positive bar delta lost its plus sign")
		assert_true(plus.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"live")), "a positive bar delta did not read live green")
	cue_row.queue_free()


func test_a_bar_without_metadata_keeps_the_legacy_reserved_value() -> void:
	var row := _row({"k": "bar", "label": "PRESS", "value": 0.7})
	row.size = Vector2(640.0, 24.0)
	row.show_row(row.row, false)
	var value := row.get_node_or_null("Value") as Label
	assert_not_null(value, "a club or manager bar lost its Value label")
	assert_null(row.get_node_or_null("Val"), "a club or manager bar gained a player value label")
	if value != null:
		assert_eq(value.text, "70", "the legacy bar value drifted")
		assert_true(value.get_theme_color("font_color").is_equal_approx(
			UiTheme.color(&"text")), "the legacy bar value lost white ink")
	var track := row.get_node_or_null("Track") as ColorRect
	assert_not_null(track, "the legacy bar painted no track")
	if track != null:
		assert_almost_eq(track.size.x, 640.0 - minf(150.0, 640.0 * 0.30) - 46.0, 0.01,
			"the legacy bar lost its 46-unit reserve")
	row.queue_free()


func test_every_door_label_fits_strictly_inside_its_button_at_both_densities() -> void:
	for density in [1.0, 2.0]:
		TestPanelGrid.sync(density)
		for width in [240.0, 120.0]:
			var built := WikiBodyLayout.build([{"k": "door", "items": [
				{"text": "SIMPLIFIED", "id": "attrs:SIMPLIFIED", "on": true},
				{"text": "FULL", "id": "attrs:FULL"},
			]}], width, false, false)
			var rows: Array = built["rows"]
			assert_eq(rows.size(), 2, "the door row lost a button")
			var last_right := -1.0
			for raw in rows:
				var row: Dictionary = raw
				var rect: Rect2 = row["rect"]
				var node := WikiRow.new()
				add_child(node)
				node.size = rect.size
				node.show_row(row, false)
				var label := node.get_node_or_null("Label") as Label
				assert_not_null(label, "a door painted no label at %s density %s" % [width, density])
				if label != null:
					assert_true(label.clip_text, "a door label lost its clip at density %s" % density)
					assert_eq(label.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS,
						"a door label lost its ellipsis trim")
					var want_text := WikiChrome.fit(UiTheme.bold(), str(row["text"]), 11,
						maxf(rect.size.x - 8.0, 1.0))
					assert_eq(label.text, want_text,
						"a door label did not fit its button at density %s" % density)
					var left: float = label.position.x
					var top: float = label.position.y
					var right: float = left + label.size.x
					var bottom: float = top + label.size.y
					assert_gte(left, 0.0, "a door label left its button's left edge")
					assert_gte(top, 0.0, "a door label left its button's top edge")
					assert_lte(right, rect.size.x + 0.01,
						"a door label crossed into the next button at density %s" % density)
					assert_lte(bottom, rect.size.y + 0.01,
						"a door label ran out of its button at density %s" % density)
					assert_lte(label.size.x, maxf(rect.size.x - 8.0, 0.0) + 0.01,
						"a door label kept a wider rect than its fitted slot")
				if last_right >= 0.0:
					assert_almost_eq(rect.position.x - last_right, 8.0, 0.01,
						"the 8-unit gap between doors drifted")
				last_right = rect.position.x + rect.size.x
				node.queue_free()
	TestPanelGrid.sync(1.0)
