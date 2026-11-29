class_name PlanRowStrip
extends Control

const CHIP_W := 68.0

var _rows: Array = []
var _chips: Array = []
var _heads: Array = []


func _init() -> void:
	name = "Plan"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func settle(items: Array) -> void:
	var used := {"row": 0, "chip": 0, "head": 0}
	for item in items:
		var kind := str(item.get("kind", ""))
		var rect: Rect2 = item["rect"]
		match kind:
			"league_head":
				var head := _head(used["head"])
				used["head"] += 1
				head.position = rect.position
				head.size = rect.size
				head.visible = true
				head.text = LeagueExtra.league_head_text(str(item.get("competition", "")),
					int(item.get("matchday", 1)), str(item.get("stage", "")))
			"row":
				var row := _row(used["row"])
				used["row"] += 1
				row.position = rect.position
				row.size = rect.size
				row.visible = true
				var fx: Dictionary = item["fixture"]
				row.set_ink("home", item.get("home_ink", UiTheme.color(&"text")) as Color)
				row.set_ink("away", item.get("away_ink", UiTheme.color(&"text")) as Color)
				row.show_fixture(fx, fx.get("events", []))
			"chip":
				if not (item.get("fixture") is Dictionary):
					continue
				var chip := _chip(used["chip"])
				used["chip"] += 1
				chip.position = rect.position
				chip.size = rect.size
				chip.visible = true
				chip.setup(int((item["fixture"] as Dictionary).get("watched", 0)) == 1,
					bool(item.get("followed", false)))
	_hide_from(_rows, used["row"])
	_hide_from(_chips, used["chip"])
	_hide_from(_heads, used["head"])


func _hide_from(pool: Array, used: int) -> void:
	for i in range(used, pool.size()):
		(pool[i] as Control).visible = false


func _head(index: int) -> Label:
	while _heads.size() <= index:
		var head := Label.new()
		head.name = "Head%d" % _heads.size()
		head.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		head.clip_text = true
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_theme_font_override("font", UiTheme.bold())
		head.add_theme_font_size_override("font_size", 10)
		head.add_theme_color_override("font_color", UiTheme.color(&"gold"))
		add_child(head)
		_heads.append(head)
	return _heads[index]


func _row(index: int) -> PlanRow:
	while _rows.size() <= index:
		var row := PlanRow.new()
		row.name = "Row%d" % _rows.size()
		add_child(row)
		_rows.append(row)
	return _rows[index]


func _chip(index: int) -> PlanChip:
	while _chips.size() <= index:
		var chip := PlanChip.new()
		chip.name = "Chip%d" % _chips.size()
		add_child(chip)
		_chips.append(chip)
	return _chips[index]


func set_mouse(p: Vector2) -> void:
	for chip in _chips:
		var node := chip as PlanChip
		node.set_hover(node.visible and Rect2(node.position, node.size).has_point(p))


func name_zones() -> Array:
	var out: Array = []
	for row in _rows:
		var node := row as PlanRow
		if not node.visible:
			continue
		for zone in node.name_zones():
			var rect: Rect2 = zone["rect"]
			out.append({"club_id": zone["club_id"],
				"rect": Rect2(rect.position + node.position, rect.size)})
	return out
