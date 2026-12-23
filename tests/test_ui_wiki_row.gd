extends GdToolsTest


const VIEWS := [
	"res://ui/components/wiki_row_chart.gd",
	"res://ui/components/wiki_row_chrome.gd",
	"res://ui/components/wiki_row_paint.gd",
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
	assert_not_null(_label_in(curve, "RISING"), "the curve lost its note")
	curve.queue_free()
	var spark := _row({
		"k": "spark", "points": [{"position": 1}, {"position": 5}, {"position": 3}],
		"clubs": 20, "best": 1, "worst": 5, "place": 3, "accent": "#4a90d9",
	})
	spark.size = Vector2(640.0, 60.0)
	spark.show_row(spark.row, false)
	assert_gt(spark.get_child_count(), 8, "the position chart painted too few children")
	assert_not_null(_label_in(spark, "1"), "the position chart lost its top label")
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
	row.size = Vector2(320.0, WikiBodyLayout.KV_H)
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
		assert_lte(val.position.y + bold.get_height(val_px), WikiBodyLayout.KV_H + 0.01,
			"value %d runs out of its row" % i)
	row.queue_free()
